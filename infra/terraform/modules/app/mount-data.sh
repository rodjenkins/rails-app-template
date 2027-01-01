#!/usr/bin/env bash
# Mount the data EBS volume at /data. Installed by cloud-init as
# /usr/local/sbin/mount-data and run once at first boot:
#
#   mount-data <volume id>
#
# Formats the volume only if it has no filesystem (or partition table), so
# a volume moved to a new host keeps its data. Adds /data to /etc/fstab by
# UUID, so it mounts again on every boot. Safe to run again.

set -euo pipefail

vol_id="${1:?usage: mount-data <volume id>}"
mount_point=/data

# Nitro instances expose EBS as NVMe; udev names the device after the
# volume id without its hyphen. The attachment can land after boot, so
# wait for it (up to 10 minutes).
link="/dev/disk/by-id/nvme-Amazon_Elastic_Block_Store_${vol_id//-/}"
for _ in $(seq 1 120); do
  [ -e "$link" ] && break
  sleep 5
done
if [ ! -e "$link" ]; then
  echo "mount-data: $vol_id is not attached after 10 minutes" >&2
  exit 1
fi
dev="$(readlink -f "$link")"

# blkid -p probes the device itself: exit 0 = something is on it, exit 2 =
# nothing found. Anything else is an error, and nothing is formatted.
rc=0
blkid -p "$dev" >/dev/null 2>&1 || rc=$?
case "$rc" in
  0) echo "mount-data: $dev already has a filesystem; not formatting" ;;
  2)
    echo "mount-data: $dev is empty; formatting ext4"
    mkfs.ext4 -q -L data "$dev"
    udevadm settle
    ;;
  *)
    echo "mount-data: blkid failed on $dev (exit $rc); not formatting" >&2
    exit 1
    ;;
esac

uuid="$(blkid -s UUID -o value "$dev")"
if [ -z "$uuid" ]; then
  echo "mount-data: no filesystem UUID on $dev" >&2
  exit 1
fi

mkdir -p "$mount_point"
if ! grep -q "^UUID=$uuid " /etc/fstab; then
  echo "UUID=$uuid $mount_point ext4 defaults,nofail 0 2" >>/etc/fstab
fi
mountpoint -q "$mount_point" || mount "$mount_point"

mkdir -p "$mount_point/postgres"
echo "mount-data: $dev (UUID $uuid) mounted at $mount_point"
