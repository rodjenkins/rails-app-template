# Cloud-init for the host (no Chef, no Ansible): Debian's docker.io, awscli
# and amazon-ecr-credential-helper packages, the data volume at /data, the
# operator's SSH key for the admin user, and the nightly database backup
# timer (infra/scripts/pg-backup.sh, infra/systemd/).
#
# Docker for admin (the user Kamal connects as) pulls from this
# environment's ECR registry with the instance role through the credential
# helper. Kamal still runs docker login before each pull;
# AWS_ECR_IGNORE_CREDS_STORAGE makes the helper skip storing that login
# instead of failing it.
#
# Changes to user_data are ignored on the instance (see main.tf); they take
# effect when Rod replaces the host.

locals {
  ecr_registry = split("/", aws_ecr_repository.app.repository_url)[0]
  scripts_dir  = "${path.module}/../../../scripts"
  systemd_dir  = "${path.module}/../../../systemd"

  user_data = "#cloud-config\n${yamlencode({
    package_update = true
    packages       = ["docker.io", "awscli", "amazon-ecr-credential-helper"]

    # Debian's default user on its AMIs is admin.
    ssh_authorized_keys = [trimspace(var.ssh_public_key)]

    write_files = [
      {
        path        = "/usr/local/sbin/mount-data"
        permissions = "0755"
        owner       = "root:root"
        content     = file("${path.module}/mount-data.sh")
      },
      {
        path        = "/usr/local/sbin/pg-backup"
        permissions = "0755"
        owner       = "root:root"
        content     = file("${local.scripts_dir}/pg-backup.sh")
      },
      {
        path        = "/etc/default/rails-app-pg-backup"
        permissions = "0644"
        owner       = "root:root"
        content     = <<-EOT
          BACKUP_BUCKET=${aws_s3_bucket.backups.id}
          DB_CONTAINER=${var.app_name}-db
          AWS_REGION=${var.aws_region}
        EOT
      },
      {
        path        = "/etc/systemd/system/rails-app-pg-backup.service"
        permissions = "0644"
        owner       = "root:root"
        content     = file("${local.systemd_dir}/rails-app-pg-backup.service")
      },
      {
        path        = "/etc/systemd/system/rails-app-pg-backup.timer"
        permissions = "0644"
        owner       = "root:root"
        content     = file("${local.systemd_dir}/rails-app-pg-backup.timer")
      },
      {
        path    = "/etc/environment"
        append  = true
        content = "AWS_ECR_IGNORE_CREDS_STORAGE=true\n"
      },
      {
        # Deferred to the final stage, after the admin user exists.
        path        = "/home/admin/.docker/config.json"
        permissions = "0600"
        owner       = "admin:admin"
        defer       = true
        content     = jsonencode({ credHelpers = { (local.ecr_registry) = "ecr-login" } })
      },
    ]

    runcmd = [
      ["chown", "admin:admin", "/home/admin/.docker"],
      ["systemctl", "enable", "--now", "docker"],
      ["usermod", "-aG", "docker", "admin"],
      ["/usr/local/sbin/mount-data", aws_ebs_volume.data.id],
      ["systemctl", "daemon-reload"],
      ["systemctl", "enable", "--now", "rails-app-pg-backup.timer"],
    ]
  })}"
}
