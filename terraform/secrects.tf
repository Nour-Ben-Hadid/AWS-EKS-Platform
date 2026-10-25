resource "aws_secretsmanager_secret" "app" {
  name        = "aws-eks-platform/app"
  description = "Application secrets for the FastAPI platform on EKS"

  recovery_window_in_days = 7

  tags = {
    Name = "aws-eks-platform-app-secrets"
  }
}