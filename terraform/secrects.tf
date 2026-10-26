resource "aws_secretsmanager_secret" "app" {
  name        = "aws-eks-platform/app"
  description = "Application secrets for the FastAPI platform on EKS"

  # Development only: allow immediate deletion during teardown
  recovery_window_in_days = 0

  tags = {
    Name = "aws-eks-platform-app-secrets"
  }
}