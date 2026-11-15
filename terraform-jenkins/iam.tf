data "aws_caller_identity" "current" {}

resource "aws_iam_role" "jenkins" {
  name = "jenkins-ec2-role"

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
}

resource "aws_iam_role_policy_attachment" "ecr" {
  role = aws_iam_role.jenkins.name

  policy_arn = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:policy/JenkinsECRPushPolicy"
}

resource "aws_iam_instance_profile" "jenkins" {
  name = "jenkins-instance-profile"
  role = aws_iam_role.jenkins.name
}

data "aws_secretsmanager_secret" "jenkins" {
  name = "aws-eks-platform/jenkins"
}

resource "aws_iam_role_policy" "jenkins_secrets" {
  name = "jenkins-secrets-access"
  role = aws_iam_role.jenkins.name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["secretsmanager:GetSecretValue"]
      Resource = data.aws_secretsmanager_secret.jenkins.arn
    }]
  })
}