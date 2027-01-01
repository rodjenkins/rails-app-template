data "aws_caller_identity" "current" {}

locals {
  name              = "${var.app_name}-${var.env}"
  availability_zone = var.availability_zone != "" ? var.availability_zone : "${var.aws_region}a"
  account_id        = data.aws_caller_identity.current.account_id
}

# The default VPC and its default subnet in the chosen zone.
data "aws_vpc" "default" {
  default = true
}

data "aws_subnet" "default" {
  vpc_id            = data.aws_vpc.default.id
  availability_zone = local.availability_zone
  default_for_az    = true
}

# Latest official Debian 13 (trixie) arm64 AMI, from the public SSM
# parameter the Debian cloud team publishes.
data "aws_ssm_parameter" "debian_ami" {
  name = "/aws/service/debian/release/13/latest/arm64"
}

resource "aws_instance" "app" {
  ami                    = data.aws_ssm_parameter.debian_ami.insecure_value
  instance_type          = var.instance_type
  subnet_id              = data.aws_subnet.default.id
  vpc_security_group_ids = [aws_security_group.app.id]
  iam_instance_profile   = aws_iam_instance_profile.app.name

  user_data = local.user_data

  # IMDSv2 only. Hop limit 1 keeps the instance role away from containers.
  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  # Docker images, old releases and build layers live here; Postgres data
  # is on the separate /data volume. Kamal prunes old images on each deploy.
  root_block_device {
    volume_size = var.root_volume_size_gb
    volume_type = "gp3"
    encrypted   = true
  }

  tags = {
    Name = local.name
  }

  # A new Debian AMI or a changed user_data doesn't replace the host on a
  # normal plan. Rod picks them up with
  # terraform apply -replace=module.app.aws_instance.app (see README).
  lifecycle {
    ignore_changes = [ami, user_data]
  }
}

resource "aws_eip" "app" {
  domain   = "vpc"
  instance = aws_instance.app.id

  tags = {
    Name = local.name
  }
}

# Data volume for /data (Postgres under /data/postgres). Separate from the
# instance, so it survives replacing the host.
resource "aws_ebs_volume" "data" {
  availability_zone = local.availability_zone
  size              = var.data_volume_gb
  type              = "gp3"
  encrypted         = true

  tags = {
    Name = "${local.name}-data"
  }

  # Holds the database. Removing it takes a deliberate code change.
  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_volume_attachment" "data" {
  device_name = "/dev/sdf"
  volume_id   = aws_ebs_volume.data.id
  instance_id = aws_instance.app.id

  # Stop the old host before detaching on a replace, so Postgres isn't
  # writing when the volume goes away.
  stop_instance_before_detaching = true
}
