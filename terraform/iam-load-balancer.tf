# IAM permissions for managing AWS Application Load Balancers
resource "aws_iam_policy" "load_balancer_controller" {
  name = "aws-eks-platform-load-balancer-policy"

  policy = file("${path.module}/policies/aws-load-balancer-controller.json")
}

# IAM role assumed by the controller through EKS Pod Identity
resource "aws_iam_role" "load_balancer_controller" {
  name = "aws-eks-platform-load-balancer-controller"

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

# Attach the policy to the role
resource "aws_iam_role_policy_attachment" "load_balancer_controller" {
  role       = aws_iam_role.load_balancer_controller.name
  policy_arn = aws_iam_policy.load_balancer_controller.arn
}

# Associate the IAM role with the controller's ServiceAccount
resource "aws_eks_pod_identity_association" "load_balancer_controller" {
  cluster_name    = module.eks.cluster_name
  namespace       = "kube-system"
  service_account = "aws-load-balancer-controller"
  role_arn        = aws_iam_role.load_balancer_controller.arn
}
