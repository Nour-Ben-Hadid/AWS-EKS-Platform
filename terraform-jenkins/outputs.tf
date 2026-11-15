output "jenkins_public_ip" {
  value = aws_instance.jenkins.public_ip
}

output "jenkins_instance_id" {
  value = aws_instance.jenkins.id
}

output "ssh_command" {
  value = "ssh -i ~/.ssh/jenkins-ec2 ubuntu@${aws_instance.jenkins.public_ip}"
}