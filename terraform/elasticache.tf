resource "aws_elasticache_subnet_group" "redis" {
  name        = "bedrock-cache-subnets"
  description = "Private subnet group for Project Bedrock Redis"

  subnet_ids = aws_subnet.private[*].id

  tags = merge(var.common_tags, {
    Name = "${var.project_name}-redis-subnet-group"
  })
}


resource "aws_security_group" "redis" {
  name        = "bedrock-cache-sg"
  description = "Security group for Project Bedrock Redis"
  vpc_id      = aws_vpc.main.id

  tags = merge(var.common_tags, {
    Name = "bedrock-cache-sg"
  })
}


resource "aws_vpc_security_group_ingress_rule" "redis" {
  security_group_id = aws_security_group.redis.id

  description = "Allow Redis traffic from within the project VPC"
  ip_protocol = "tcp"
  from_port   = 6379
  to_port     = 6379
  cidr_ipv4   = var.vpc_cidr
}


resource "aws_elasticache_cluster" "redis" {
  cluster_id      = "bedrock-cart-redis"
  engine          = "redis"
  node_type       = "cache.t4g.micro"
  num_cache_nodes = 1

  subnet_group_name  = aws_elasticache_subnet_group.redis.name
  security_group_ids = [aws_security_group.redis.id]

  transit_encryption_enabled = false

  tags = merge(var.common_tags, {
    Name = "bedrock-cart-redis"
  })
}