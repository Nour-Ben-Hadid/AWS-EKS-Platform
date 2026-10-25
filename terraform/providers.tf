provider "aws" {
  region = "eu-west-1"

  default_tags {
    tags = {
      Project     = "AWS-EKS-Platform"
      ManagedBy   = "Terraform"
      Environment = "dev"
    }
  }
}