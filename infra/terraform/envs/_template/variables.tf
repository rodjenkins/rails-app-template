# Values come from env.tfvars in this folder (copied from
# env.tfvars.example and gitignored), except env, which make passes as
# -var env=$(ENV). The module validates them.

variable "app_name" {
  description = "Short app name (lowercase letters, digits, hyphens)."
  type        = string
}

variable "env" {
  description = "Environment name, the name of this folder. Set by make (-var env=$(ENV)), not in env.tfvars."
  type        = string
}

variable "aws_region" {
  description = "AWS region of this environment and of the state bucket."
  type        = string
}

variable "availability_zone" {
  description = "Availability zone for the instance and the data volume. Empty means <aws_region>a."
  type        = string
  default     = ""
}

variable "domain" {
  description = "Domain the app is served on (for example example.com)."
  type        = string
}

variable "instance_type" {
  description = "EC2 instance type (arm64)."
  type        = string
  default     = "t4g.small"
}

variable "root_volume_size_gb" {
  description = "Size of the root volume (OS and Docker)."
  type        = number
  default     = 20
}

variable "data_volume_gb" {
  description = "Size of the data volume mounted at /data."
  type        = number
  default     = 20
}

variable "backup_retention_days" {
  description = "Days to keep database dumps in the backup bucket."
  type        = number
  default     = 30
}

variable "state_bucket_prefix" {
  description = "State bucket name prefix. make init uses it to find the backend bucket; Terraform doesn't."
  type        = string
  default     = "rails-app-tfstate"
}

variable "ssh_public_key" {
  description = "Operator's SSH public key for the Debian admin user."
  type        = string
}

variable "dns_profile" {
  description = "AWS profile of the account that holds DNS. Used by make dns, not by Terraform."
  type        = string
  default     = ""
}
