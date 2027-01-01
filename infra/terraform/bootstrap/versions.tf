terraform {
  # Matches the dev container. 1.11+ is needed for S3-native state
  # locking (use_lockfile) in the environment roots.
  required_version = "~> 1.16"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  # Bootstrap keeps its own state locally on purpose: it creates the
  # bucket the environments store their state in. The state file is
  # gitignored. If it's lost, re-import the bucket (see README).
}

provider "aws" {
  # Credentials and the account come from AWS_PROFILE. There is no
  # allowed_account_ids pin: this template is copied into one AWS account
  # per app, so the profile picks the account.
  region = var.aws_region

  default_tags {
    tags = {
      Project   = "rails-app"
      ManagedBy = "terraform"
      Component = "tfstate-bootstrap"
    }
  }
}
