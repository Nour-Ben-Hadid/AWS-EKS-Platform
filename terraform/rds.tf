resource "aws_db_subnet_group" "postgres" {
  name       = "aws-eks-platform-db-subnets"
  subnet_ids = module.vpc.database_subnets

  tags = {
    Name = "aws-eks-platform-db-subnets"
  }
}

resource "aws_security_group" "rds" {
  name        = "aws-eks-platform-rds-sg"
  description = "Allow PostgreSQL connections from EKS worker nodes"
  vpc_id      = module.vpc.vpc_id

  tags = {
    Name = "aws-eks-platform-rds-sg"
  }
}

resource "aws_vpc_security_group_ingress_rule" "rds_from_eks" {
  security_group_id            = aws_security_group.rds.id
  referenced_security_group_id = module.eks.node_security_group_id

  description = "PostgreSQL access from EKS nodes"
  from_port   = 5432
  to_port     = 5432
  ip_protocol = "tcp"
}

resource "aws_vpc_security_group_egress_rule" "rds_outbound" {
  security_group_id = aws_security_group.rds.id

  description = "Allow outbound IPv4 traffic"
  cidr_ipv4   = "0.0.0.0/0"
  ip_protocol = "-1"
}

resource "aws_db_instance" "postgres" {
  identifier = "aws-eks-platform-postgres"

  engine         = "postgres"
  instance_class = "db.t4g.micro"

  db_name  = "app"
  username = "appadmin"

  # AWS generates and stores the password in Secrets Manager
  manage_master_user_password = true

  allocated_storage = 20
  storage_type      = "gp3"
  storage_encrypted = true

  db_subnet_group_name   = aws_db_subnet_group.postgres.name
  vpc_security_group_ids = [aws_security_group.rds.id]
  publicly_accessible    = false

  # Single-AZ for development costs
  multi_az = false

  # Development-only deletion settings
  deletion_protection = false
  skip_final_snapshot = true

  backup_retention_period = 1

  tags = {
    Name = "aws-eks-platform-postgres"
  }
}