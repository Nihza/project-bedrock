resource "aws_security_group" "eks_nodes" {
  name        = "${var.project_name}-eks-nodes-sg"
  description = "Security group for Project Bedrock EKS worker nodes"
  vpc_id      = aws_vpc.main.id

  tags = merge(var.common_tags, {
    Name = "${var.project_name}-eks-nodes-sg"
  })
}

# eks_nodes ingress rules


resource "aws_vpc_security_group_ingress_rule" "eks_nodes_from_cluster" {
  security_group_id            = aws_security_group.eks_nodes.id
  referenced_security_group_id = aws_eks_cluster.main.vpc_config[0].cluster_security_group_id

  description = "Allow EKS control plane communication to worker nodes"
  ip_protocol = "tcp"
  from_port   = 10250
  to_port     = 10250
}

resource "aws_vpc_security_group_ingress_rule" "eks_nodes_from_self" {
  security_group_id            = aws_security_group.eks_nodes.id
  referenced_security_group_id = aws_security_group.eks_nodes.id

  description = "Allow communication between worker nodes"
  ip_protocol = "-1"
}

# eks_nodes egress rules
resource "aws_vpc_security_group_egress_rule" "eks_nodes_all_outbound" {
  security_group_id = aws_security_group.eks_nodes.id

  description = "Allow outbound traffic from worker nodes"
  ip_protocol = "-1"
  cidr_ipv4   = "0.0.0.0/0"
}