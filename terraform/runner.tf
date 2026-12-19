
data "aws_ssm_parameter" "amazon_linux_2023" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}

# GitHub Actions self-hosted runner security group
resource "aws_security_group" "github_runner" {
  name        = "${var.project_name}-github-runner-sg"
  description = "Security group for Project Bedrock GitHub Actions runner"
  vpc_id      = aws_vpc.main.id

  tags = merge(var.common_tags, {
    Name = "${var.project_name}-github-runner-sg"
  })
}

# Allow outbound traffic
resource "aws_vpc_security_group_egress_rule" "github_runner_outbound" {
  security_group_id = aws_security_group.github_runner.id
  description       = "Allow runner outbound connectivity"
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}

# Allow runner to reach the EKS API
resource "aws_vpc_security_group_ingress_rule" "eks_from_github_runner" {
  security_group_id            = aws_eks_cluster.main.vpc_config[0].cluster_security_group_id
  referenced_security_group_id = aws_security_group.github_runner.id

  description = "Allow GitHub runner to access EKS API"
  ip_protocol = "tcp"
  from_port   = 443
  to_port     = 443
}

# IAM role for SSM management
resource "aws_iam_role" "github_runner" {
  name = "${var.project_name}-github-runner-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Service = "ec2.amazonaws.com"
      }
      Action = "sts:AssumeRole"
    }]
  })

  tags = var.common_tags
}

resource "aws_iam_role_policy_attachment" "github_runner_ssm" {
  role       = aws_iam_role.github_runner.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "github_runner" {
  name = "${var.project_name}-github-runner-profile"
  role = aws_iam_role.github_runner.name
}

# Dedicated runner instance
resource "aws_instance" "github_runner" {
  ami                    = data.aws_ssm_parameter.amazon_linux_2023.value
  instance_type          = "t3.small"
  subnet_id              = aws_subnet.private[1].id
  vpc_security_group_ids = [aws_security_group.github_runner.id]
  iam_instance_profile   = aws_iam_instance_profile.github_runner.name

  associate_public_ip_address = false

  root_block_device {
    volume_size = 20
    volume_type = "gp3"
    encrypted   = true
  }
  metadata_options {
    http_endpoint = "enabled"
    http_tokens   = "required"
  }

  tags = merge(var.common_tags, {
    Name = "${var.project_name}-github-runner"
  })
}
