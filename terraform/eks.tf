module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "~> 21.0"

  name               = "aws-eks-platform"
  kubernetes_version = "1.34"

  # Allow kubectl access from WSL.
  endpoint_public_access  = true
  endpoint_private_access = true

  # Restrict public Kubernetes API access to my IP
  endpoint_public_access_cidrs = [var.allowed_public_ip]

  # Give the Terraform creator Kubernetes administrator access.
  enable_cluster_creator_admin_permissions = true

  # VPC and private subnets created by our VPC module
  vpc_id     = module.vpc.vpc_id
  subnet_ids = module.vpc.private_subnets

  # Core Kubernetes components managed by AWS
  addons = {
    coredns = {}

    kube-proxy = {}

    vpc-cni = {
      before_compute = true
    }

    eks-pod-identity-agent = {
      before_compute = true
    }
  }

  # EC2 worker nodes managed by EKS
  eks_managed_node_groups = {
    general = {
      name = "aws-eks-platform-nodes"

      instance_types = ["m7i-flex.large"]
      ami_type       = "AL2023_x86_64_STANDARD"

      min_size     = 1
      max_size     = 3
      desired_size = 2

      disk_size = 30

      subnet_ids = module.vpc.private_subnets
    }
  }
}