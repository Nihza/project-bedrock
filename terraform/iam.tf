
# -----------------------------------------
# EKS CLUSTER IAM ROLE
# -----------------------------------------

data "aws_iam_policy_document" "eks_cluster_assume_role" {
  statement {
    effect = "Allow"

    principals {
      type        = "Service"
      identifiers = ["eks.amazonaws.com"]
    }

    actions = ["sts:AssumeRole"]
  }
}

resource "aws_iam_role" "eks_cluster" {
  name               = "${var.project_name}-eks-cluster-role"
  assume_role_policy = data.aws_iam_policy_document.eks_cluster_assume_role.json

  tags = var.common_tags
}

# Attach EKS Cluster Policy

resource "aws_iam_role_policy_attachment" "eks_cluster_policy" {
  role       = aws_iam_role.eks_cluster.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSClusterPolicy"
}

# -----------------------------------------
# EKS WORKER NODE IAM ROLE
# -----------------------------------------


data "aws_iam_policy_document" "eks_node_assume_role" {
  statement {
    effect = "Allow"

    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }

    actions = ["sts:AssumeRole"]
  }
}

resource "aws_iam_role" "eks_node" {
  name               = "${var.project_name}-eks-node-role"
  assume_role_policy = data.aws_iam_policy_document.eks_node_assume_role.json

  tags = var.common_tags
}

# Worker Node Policy

resource "aws_iam_role_policy_attachment" "eks_worker_node" {
  role       = aws_iam_role.eks_node.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSWorkerNodePolicy"
}

# Container Registry Access

resource "aws_iam_role_policy_attachment" "eks_worker_ecr" {
  role       = aws_iam_role.eks_node.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryReadOnly"
}

# VPC CNI Networking Policy

resource "aws_iam_role_policy_attachment" "eks_worker_cni" {
  role       = aws_iam_role.eks_node.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKS_CNI_Policy"
}


# AWS Load Balancer Controller IAM Role

data "aws_iam_policy_document" "lbc_assume_role" {
  statement {
    effect = "Allow"

    principals {
      type        = "Service"
      identifiers = ["pods.eks.amazonaws.com"]
    }

    actions = [
      "sts:AssumeRole",
      "sts:TagSession"
    ]
  }
}

resource "aws_iam_role" "lbc" {
  name               = "bedrock-lbc"
  assume_role_policy = data.aws_iam_policy_document.lbc_assume_role.json

  tags = var.common_tags
}

# -----------------------------------------
# AWS LOAD BALANCER CONTROLLER IAM POLICY
# -----------------------------------------
resource "aws_iam_policy" "lbc" {
  name        = "bedrock-lbc-policy"
  description = "Permissions for the AWS Load Balancer Controller"

  policy = file("${path.module}/iam-policy.json")

  tags = var.common_tags
}

# Attach Load Balancer Controller Policy

resource "aws_iam_role_policy_attachment" "lbc" {
  role       = aws_iam_role.lbc.name
  policy_arn = aws_iam_policy.lbc.arn
}

# -----------------------------------------
# AWS LOAD BALANCER CONTROLLER POD IDENTITY
# -----------------------------------------

resource "aws_eks_pod_identity_association" "lbc" {
  cluster_name    = aws_eks_cluster.main.name
  namespace       = "kube-system"
  service_account = "aws-load-balancer-controller"
  role_arn        = aws_iam_role.lbc.arn

  depends_on = [
    aws_eks_addon.main["eks-pod-identity-agent"],
    aws_iam_role_policy_attachment.lbc
  ]

  tags = var.common_tags
}


# Developer Read-Only IAM User

resource "aws_iam_user" "developer" {
  name = "bedrock-dev-view"

  tags = var.common_tags
}

resource "aws_iam_user_policy_attachment" "developer_readonly" {
  user       = aws_iam_user.developer.name
  policy_arn = "arn:aws:iam::aws:policy/ReadOnlyAccess"

}


# -----------------------------------------
# EKS DEVELOPER ACCESS
# -----------------------------------------

resource "aws_eks_access_entry" "developer" {
  cluster_name  = aws_eks_cluster.main.name
  principal_arn = aws_iam_user.developer.arn
  type          = "STANDARD"

  tags = var.common_tags
}

resource "aws_eks_access_policy_association" "developer_readonly" {

  count         = var.use_emulator ? 0 : 1
  cluster_name  = aws_eks_cluster.main.name
  principal_arn = aws_iam_user.developer.arn
  policy_arn    = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSViewPolicy"

  access_scope {
    type = "cluster"
  }
}


resource "aws_iam_openid_connect_provider" "github" {
  url = "https://token.actions.githubusercontent.com"

  client_id_list = [
    "sts.amazonaws.com"
  ]

  thumbprint_list = [
    "6938fd4d98bab03faadb97b34396831e3780aea1"
  ]

  tags = var.common_tags
}


data "aws_iam_policy_document" "github_actions_assume_role" {
  statement {
    effect = "Allow"

    principals {
      type = "Federated"

      identifiers = [
        aws_iam_openid_connect_provider.github.arn
      ]
    }

    actions = [
      "sts:AssumeRoleWithWebIdentity"
    ]

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"

      values = [
        "sts.amazonaws.com"
      ]
    }

    condition {
      test     = "StringLike"
      variable = "token.actions.githubusercontent.com:sub"

      values = [
        "repo:Nihza@98711696/project-bedrock@1497615635:*"
      ]
    }
  }
}

# --------------------------------------------------
# GITHUB ACTIONS IAM ROLE
# --------------------------------------------------

resource "aws_iam_role" "github_actions" {
  name               = "bedrock-github-actions"
  assume_role_policy = data.aws_iam_policy_document.github_actions_assume_role.json

  tags = var.common_tags
}

# --------------------------------------------------
# ATTACH POLICY TO GITHUB ACTIONS ROLE
# --------------------------------------------------

resource "aws_iam_role_policy_attachment" "github_actions_admin" {
  role       = aws_iam_role.github_actions.name
  policy_arn = "arn:aws:iam::aws:policy/AdministratorAccess"
}


# --------------------------------------------------
# GITHUB ACTIONS EKS ACCESS ENTRY
# --------------------------------------------------

resource "aws_eks_access_entry" "github_actions" {
  cluster_name  = aws_eks_cluster.main.name
  principal_arn = aws_iam_role.github_actions.arn
  type          = "STANDARD"

  tags = var.common_tags
}

# --------------------------------------------------
# GITHUB ACTIONS EKS ACCESS POLICY
# --------------------------------------------------

resource "aws_eks_access_policy_association" "github_actions_admin" {

  count         = var.use_emulator ? 0 : 1
  cluster_name  = aws_eks_cluster.main.name
  principal_arn = aws_iam_role.github_actions.arn
  policy_arn    = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy"

  access_scope {
    type = "cluster"
  }
}