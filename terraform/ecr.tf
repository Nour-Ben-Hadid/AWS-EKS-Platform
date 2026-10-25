resource "aws_ecr_repository" "app" {
  name                 = "aws-eks-platform-app"
  image_tag_mutability = "IMMUTABLE"
  # demo project: lets terraform destroy remove the repo even with images
  force_delete = true

  image_scanning_configuration {
    scan_on_push = true
  }

  encryption_configuration {
    encryption_type = "AES256"
  }

  tags = {
    Name = "aws-eks-platform-app"
  }
}