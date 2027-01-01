output "ec2_public_ip" {
  description = "Elastic IP of the host. The domain's A record points here (make dns)."
  value       = module.app.ec2_public_ip
}

output "instance_id" {
  description = "EC2 instance id."
  value       = module.app.instance_id
}

output "security_group_id" {
  description = "Security group id. The deploy targets (infra/scripts/with-ssh.sh) add and remove the temporary SSH rule here."
  value       = module.app.security_group_id
}

output "ecr_repository_url" {
  description = "ECR repository URL for the app image."
  value       = module.app.ecr_repository_url
}

output "backup_bucket" {
  description = "Backup bucket for database dumps."
  value       = module.app.backup_bucket
}

output "secret_names" {
  description = "Secrets Manager entries for this environment, by key. Values are set by hand."
  value       = module.app.secret_names
}

output "url" {
  description = "App URL (make url prints it)."
  value       = module.app.url
}
