data "aws_availability_zones" "available" {
  state = "available"
}

module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "~> 6.0"

  name = "aws-eks-platform-vpc"
  cidr = "10.0.0.0/16"

  azs = slice(data.aws_availability_zones.available.names, 0, 2)

  public_subnets  = ["10.0.1.0/24", "10.0.2.0/24"]
  private_subnets = ["10.0.11.0/24", "10.0.12.0/24"]

  database_subnets = ["10.0.21.0/24", "10.0.22.0/24"]

  create_database_subnet_route_table = true

  enable_dns_hostnames = true
  enable_dns_support   = true

  # One NAT Gateway is cheaper than one per AZ.
  enable_nat_gateway = true
  single_nat_gateway = true

  # Required for public ALB subnet discovery
  public_subnet_tags = {
    "kubernetes.io/role/elb" = "1"
  }

  # For internal load balancer discovery
  private_subnet_tags = {
    "kubernetes.io/role/internal-elb" = "1"
  }
}