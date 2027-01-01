# Cloud-init for the host (no Chef, no Ansible): Debian's docker.io and
# awscli packages, the data volume at /data, and the operator's SSH key
# for the admin user. Card C adds the backup timer here.
#
# Changes to user_data are ignored on the instance (see main.tf); they take
# effect when Rod replaces the host.

locals {
  user_data = "#cloud-config\n${yamlencode({
    package_update = true
    packages       = ["docker.io", "awscli"]

    # Debian's default user on its AMIs is admin.
    ssh_authorized_keys = [trimspace(var.ssh_public_key)]

    write_files = [{
      path        = "/usr/local/sbin/mount-data"
      permissions = "0755"
      owner       = "root:root"
      content     = file("${path.module}/mount-data.sh")
    }]

    runcmd = [
      ["systemctl", "enable", "--now", "docker"],
      ["usermod", "-aG", "docker", "admin"],
      ["/usr/local/sbin/mount-data", aws_ebs_volume.data.id],
    ]
  })}"
}
