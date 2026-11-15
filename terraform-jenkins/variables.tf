variable "allowed_ssh_cidr" {
  description = "Public IP allowed to access Jenkins via SSH"
  type        = string
}

variable "instance_type" {
  type    = string
  default = "c7i-flex.large"
}

variable "public_key_path" {
  type    = string
  default = "~/.ssh/jenkins-ec2.pub"
}