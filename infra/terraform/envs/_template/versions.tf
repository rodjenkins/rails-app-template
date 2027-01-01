terraform {
  # Matches the dev container. 1.11+ is needed for S3-native state
  # locking (use_lockfile in backend.tf).
  required_version = "~> 1.16"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  # Credentials and the account come from AWS_PROFILE. There is no
  # allowed_account_ids pin: each app has its own account, and the
  # profile picks it.
  region = var.aws_region

  default_tags {
    tags = {
      Project     = var.app_name
      Environment = var.env
      ManagedBy   = "terraform"
    }
  }
}
