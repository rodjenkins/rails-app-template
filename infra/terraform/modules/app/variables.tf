variable "app_name" {
  description = "Short app name. Prefixes the ECR repository, the backup bucket, the secrets and the IAM role."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{0,29}[a-z0-9]$", var.app_name))
    error_message = "app_name must be 2-31 lowercase letters, digits or hyphens, starting with a letter and ending with a letter or digit."
  }

  validation {
    # Keeps <app_name>-<env>-backups-<account id> within S3's 63 characters.
    condition     = length(var.app_name) + length(var.env) <= 41
    error_message = "app_name and env together must be at most 41 characters, so <app_name>-<env>-backups-<account id> fits S3's 63."
  }
}

variable "env" {
  description = "Environment name, the folder name under infra/terraform/envs/ (make passes -var env=$(ENV))."
  type        = string

  validation {
    # No underscore, so the _template folder can't be an environment.
    condition     = can(regex("^[a-z0-9][a-z0-9-]{0,14}[a-z0-9]$", var.env))
    error_message = "env must be 2-16 lowercase letters, digits or hyphens, starting and ending with a letter or digit."
  }
}

variable "aws_region" {
  description = "AWS region of the environment."
  type        = string
}

variable "availability_zone" {
  description = "Availability zone for the instance and the data volume. Empty means <aws_region>a."
  type        = string
  default     = ""
}

variable "domain" {
  description = "Domain the app is served on (for example example.com). Used for the url output."
  type        = string

  validation {
    condition     = can(regex("^([a-z0-9]([a-z0-9-]*[a-z0-9])?\\.)+[a-z]{2,}$", var.domain))
    error_message = "domain must be a lowercase domain name such as example.com."
  }
}

variable "instance_type" {
  description = "EC2 instance type. Must be arm64 (Graviton), because the AMI is Debian arm64."
  type        = string
  default     = "t4g.small"
}

variable "root_volume_size_gb" {
  description = "Size of the encrypted gp3 root volume (OS, Docker images and containers). Growing it on an existing host resizes it in place."
  type        = number
  default     = 20

  validation {
    condition     = var.root_volume_size_gb >= 8 && floor(var.root_volume_size_gb) == var.root_volume_size_gb
    error_message = "root_volume_size_gb must be a whole number of at least 8 (the Debian AMI's size)."
  }
}

variable "data_volume_gb" {
  description = "Size of the encrypted data volume mounted at /data (Postgres data lives under /data/postgres)."
  type        = number
  default     = 20

  validation {
    condition     = var.data_volume_gb >= 1 && floor(var.data_volume_gb) == var.data_volume_gb
    error_message = "data_volume_gb must be a whole number of at least 1."
  }
}

variable "backup_retention_days" {
  description = "Days to keep database dumps (and their old versions) in the backup bucket."
  type        = number
  default     = 30

  validation {
    condition     = var.backup_retention_days >= 1 && floor(var.backup_retention_days) == var.backup_retention_days
    error_message = "backup_retention_days must be a whole number of at least 1."
  }
}

variable "ssh_public_key" {
  description = "Operator's SSH public key, installed for the Debian admin user by cloud-init."
  type        = string

  validation {
    condition     = can(regex("^(ssh-ed25519|ssh-rsa|ecdsa-sha2-nistp(256|384|521)|sk-ssh-ed25519@openssh\\.com|sk-ecdsa-sha2-nistp256@openssh\\.com) [A-Za-z0-9+/=]+( .*)?$", trimspace(var.ssh_public_key)))
    error_message = "ssh_public_key must be one OpenSSH public key line, such as \"ssh-ed25519 AAAA... you@host\"."
  }
}
