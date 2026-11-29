resource "aws_eks_addon" "metrics_server" {
  cluster_name = "aws-eks-platform"
  addon_name   = "metrics-server"
}
