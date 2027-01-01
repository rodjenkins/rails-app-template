output "ec2_public_ip" {
  description = "Elastic IP of the host. The domain's A record points here (make dns)."
  value       = aws_eip.app.public_ip
}

output "instance_id" {
  description = "EC2 instance id."
  value       = aws_instance.app.id
}

output "security_group_id" {
  description = "Security group id. The deploy targets (infra/scripts/with-ssh.sh) add and remove the temporary SSH rule here."
  value       = aws_security_group.app.id
}

output "ecr_repository_url" {
  description = "ECR repository URL the app image is pushed to and pulled from."
  value       = aws_ecr_repository.app.repository_url
}

output "backup_bucket" {
  description = "Name of the backup bucket for database dumps."
  value       = aws_s3_bucket.backups.id
}

output "secret_names" {
  description = "Secrets Manager entries for this environment, by key. Values are set by hand."
  value       = { for k, s in aws_secretsmanager_secret.app : k => s.name }
}

output "url" {
  description = "App URL."
  value       = "https://${var.domain}"
}
