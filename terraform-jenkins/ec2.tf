data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"]

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

resource "aws_key_pair" "jenkins" {
  key_name   = "jenkins-ec2"
  public_key = file(pathexpand(var.public_key_path))
}

resource "aws_instance" "jenkins" {
  ami                         = data.aws_ami.ubuntu.id
  instance_type               = var.instance_type
  subnet_id                   = aws_subnet.public.id
  vpc_security_group_ids      = [aws_security_group.jenkins.id]
  key_name                    = aws_key_pair.jenkins.key_name
  iam_instance_profile        = aws_iam_instance_profile.jenkins.name
  associate_public_ip_address = true

  user_data = join("\n", [
    file("${path.module}/user-data.sh"),
    "mkdir -p /opt/jenkins-config",

    "echo '${filebase64("${path.module}/jenkins-config/plugins.txt")}' | base64 -d > /opt/jenkins-config/plugins.txt",

    "echo '${filebase64("${path.module}/jenkins-config/jenkins.yaml")}' | base64 -d > /opt/jenkins-config/jenkins.yaml",

    "echo '${filebase64("${path.module}/jenkins-config/configure-jenkins.sh")}' | base64 -d > /opt/jenkins-config/configure-jenkins.sh",

    "bash /opt/jenkins-config/configure-jenkins.sh"
  ])
  root_block_device {
    volume_size           = 30
    volume_type           = "gp3"
    encrypted             = true
    delete_on_termination = true
  }

  metadata_options {
    http_endpoint = "enabled"
    http_tokens   = "required"
  }

  depends_on = [
    aws_route_table_association.public,
    aws_iam_role_policy_attachment.ecr
  ]

  tags = {
    Name = "jenkins-ci-server"
  }
}