
variable "aws_region" {
  description = "AWS region where Project Bedrock resources will be deployed"
  type        = string
  default     = "us-east-1"
}

variable "use_emulator" {
  description = "Whether to use the local AWS emulator instead of real AWS"
  type        = bool
  default     = false
}

variable "project_name" {
  description = "Name of the project"
  type        = string
  default     = "project-bedrock"
}

variable "environment" {
  description = "Deployment environment"
  type        = string
  default     = "dev"
}

variable "student_id" {
  description = "Normalized student ID"
  type        = string
  default     = "altsoebar0260077"
}

variable "vpc_cidr" {
  description = "CIDR block for the VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "public_subnets" {
  description = "CIDR blocks for public subnets"
  type        = list(string)
  default     = ["10.0.1.0/24", "10.0.2.0/24"]

  validation {
    condition     = length(var.public_subnets) == 2
    error_message = "Exactly two public subnets are required."
  }
}

variable "private_subnets" {
  description = "CIDR blocks for private subnets"
  type        = list(string)
  default     = ["10.0.11.0/24", "10.0.12.0/24"]

  validation {
    condition     = length(var.private_subnets) == 2
    error_message = "Exactly two private subnets are required."
  }
}

variable "common_tags" {
  description = "Common tags applied to project resources"
  type        = map(string)
  default = {
    Project     = "barakat-2026-capstone"
    Environment = "dev"
  }
}

variable "cluster_endpoint_public_access_cidrs" {
  description = "Public IPv4 CIDR ranges allowed to access the EKS API endpoint"
  type        = list(string)
}


variable "kubernetes_version" {
  description = "Kubernetes version for the EKS cluster"
  type        = string
  default     = "1.37"
}


variable "node_instance_types" {
  description = "EC2 instance types for EKS worker nodes"
  type        = list(string)
  default     = ["t3.medium"]
}

variable "node_desired_size" {
  description = "Desired number of worker nodes"
  type        = number
  default     = 3
}

variable "node_min_size" {
  description = "Minimum number of worker nodes"
  type        = number
  default     = 2
}

variable "node_max_size" {
  description = "Maximum number of worker nodes"
  type        = number
  default     = 3
}


variable "budget_notification_email" {
  description = "Email address for AWS budget notifications"
  type        = string
}