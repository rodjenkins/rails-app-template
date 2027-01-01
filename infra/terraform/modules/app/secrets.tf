# Empty entries only. Terraform creates no secret version, so no value is
# generated here or stored in state. Rod sets each value (see README).

locals {
  secret_keys = ["rails-master-key", "postgres-password", "setup-token"]
}

resource "aws_secretsmanager_secret" "app" {
  for_each = toset(local.secret_keys)

  name        = "${var.app_name}/${var.env}/${each.key}"
  description = "${local.name}: ${each.key}. Value set by hand, not by Terraform."
}
