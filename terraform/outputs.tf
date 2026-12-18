# -----------------------------------------
# REQUIRED TERRAFORM OUTPUTS
# -----------------------------------------

output "region" {
  description = "AWS deployment region"
  value       = var.aws_region
}

output "cluster_name" {
  description = "EKS cluster name"
  value       = aws_eks_cluster.main.name
}

output "cluster_endpoint" {
  description = "EKS cluster API endpoint"
  value       = aws_eks_cluster.main.endpoint
}

output "vpc_id" {
  description = "Project VPC ID"
  value       = aws_vpc.main.id
}

output "ecr_repository_prefix" {
  description = "ECR repository prefix"
  value = format(
    "%s/%s",
    split("/", aws_ecr_repository.services["adservice"].repository_url)[0],
    var.project_name
  )
}

output "redis_endpoint" {
  description = "ElastiCache Redis endpoint"
  value       = aws_elasticache_cluster.redis.cache_nodes[0].address
}

output "redis_secret_name" {
  description = "Redis Secrets Manager secret name"
  value       = aws_secretsmanager_secret.redis.name
}

output "github_actions_role_arn" {
  description = "GitHub Actions IAM role ARN"
  value       = aws_iam_role.github_actions.arn
}
