module "app" {
  source = "../../modules/app"

  app_name              = var.app_name
  env                   = var.env
  aws_region            = var.aws_region
  availability_zone     = var.availability_zone
  domain                = var.domain
  instance_type         = var.instance_type
  data_volume_gb        = var.data_volume_gb
  backup_retention_days = var.backup_retention_days
  ssh_public_key        = var.ssh_public_key
}
