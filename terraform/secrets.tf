
resource "aws_secretsmanager_secret" "redis" {
  name        = "project-bedrock/cart-redis"
  description = "Redis connection string for Project Bedrock"

  tags = var.common_tags
}

resource "aws_secretsmanager_secret_version" "redis" {
  secret_id = aws_secretsmanager_secret.redis.id

  secret_string = "${aws_elasticache_cluster.redis.cache_nodes[0].address}:6379"
}


resource "aws_secretsmanager_secret" "github_runner" {
  name        = "project-bedrock/github-runner"
  description = "GitHub App credentials for Project Bedrock self-hosted runner"

  tags = var.common_tags
}