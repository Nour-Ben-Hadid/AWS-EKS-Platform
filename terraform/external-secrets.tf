data "aws_secretsmanager_secret" "argocd_github" {
  name = "aws-eks-platform/argocd-github"
}

# IAM role assumed by External Secrets Operator through EKS Pod Identity
resource "aws_iam_role" "external_secrets" {
  name = "aws-eks-platform-external-secrets"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Service = "pods.eks.amazonaws.com"
      }
      Action = [
        "sts:AssumeRole",
        "sts:TagSession"
      ]
    }]
  })
}

# Allow ESO to read only our application and RDS secrets
resource "aws_iam_role_policy" "external_secrets" {
  name = "read-platform-secrets"
  role = aws_iam_role.external_secrets.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = [
        "secretsmanager:GetSecretValue",
        "secretsmanager:DescribeSecret"
      ]
      Resource = [
        aws_secretsmanager_secret.app.arn,
        aws_db_instance.postgres.master_user_secret[0].secret_arn,
        data.aws_secretsmanager_secret.argocd_github.arn
      ]
    }]
  })
}

# Associate the IAM role with ESO's Kubernetes ServiceAccount
resource "aws_eks_pod_identity_association" "external_secrets" {
  cluster_name    = module.eks.cluster_name
  namespace       = "external-secrets"
  service_account = "external-secrets"
  role_arn        = aws_iam_role.external_secrets.arn
}