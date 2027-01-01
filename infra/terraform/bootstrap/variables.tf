# Values come from bootstrap.tfvars in this folder (copied from
# bootstrap.tfvars.example and gitignored).

variable "aws_region" {
  description = "AWS region for the state bucket. Use the same region as the environments."
  type        = string
}

variable "state_bucket_prefix" {
  description = "State bucket name prefix. The AWS account ID is appended, so each app account gets its own bucket. Use the same prefix in every envs/<env>/env.tfvars."
  type        = string
  default     = "rails-app-tfstate"

  validation {
    # The bucket name is <prefix>-<12-digit account id>, at most 63 characters.
    condition     = can(regex("^[a-z0-9][a-z0-9-]{1,48}[a-z0-9]$", var.state_bucket_prefix))
    error_message = "state_bucket_prefix must be 3-50 lowercase letters, digits or hyphens, starting and ending with a letter or digit."
  }
}

variable "noncurrent_version_days" {
  description = "Days to keep old versions of state files before they expire."
  type        = number
  default     = 90
}
