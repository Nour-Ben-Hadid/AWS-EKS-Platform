# EKS cluster name for kubectl configuration
output "eks_cluster_name" {
  description = "Name of the EKS cluster"
  value       = module.eks.cluster_name
}

# ECR registry URL used by Jenkins to push Docker images
output "ecr_repository_url" {
  description = "ECR repository URL"
  value       = aws_ecr_repository.app.repository_url
}

# RDS hostname used by FastAPI to connect to PostgreSQL
output "rds_endpoint" {
  description = "RDS PostgreSQL hostname"
  value       = aws_db_instance.postgres.address
}

# ARN identifying the AWS-managed RDS credentials
output "rds_secret_arn" {
  description = "ARN of the RDS-managed secret in Secrets Manager"
  value       = aws_db_instance.postgres.master_user_secret[0].secret_arn
}

# Networking outputs for verification and troubleshooting
output "vpc_id" {
  description = "VPC ID"
  value       = module.vpc.vpc_id
}

output "private_subnet_ids" {
  description = "Private subnets used by EKS"
  value       = module.vpc.private_subnets
}