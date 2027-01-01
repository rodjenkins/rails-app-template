#!/usr/bin/env bash
# Nightly database backup on the app host. Installed by cloud-init as
# /usr/local/sbin/pg-backup and run by rails-app-pg-backup.timer
# (infra/systemd/). Runs pg_dump inside the Postgres accessory container,
# gzips the dump and uploads it to the backup bucket with the instance role:
#
#   s3://<backup bucket>/postgres/<UTC timestamp>.sql.gz
#
# The dump goes to a temporary file first, so a failed pg_dump never
# uploads a partial dump. The bucket expires old dumps (backup_retention_days).
#
# Settings come from /etc/default/rails-app-pg-backup (written by
# cloud-init):
#   BACKUP_BUCKET  backup bucket name
#   DB_CONTAINER   Postgres accessory container (<app_name>-db)
#   AWS_REGION     region of the bucket

set -euo pipefail

: "${BACKUP_BUCKET:?BACKUP_BUCKET is not set}"
: "${DB_CONTAINER:?DB_CONTAINER is not set}"
: "${AWS_REGION:?AWS_REGION is not set}"

if [ "$(docker inspect -f '{{.State.Running}}' "$DB_CONTAINER" 2>/dev/null)" != true ]; then
  echo "pg-backup: container $DB_CONTAINER is not running; no backup taken" >&2
  exit 1
fi

tmp="$(mktemp /var/tmp/pg-backup.XXXXXX)"
trap 'rm -f "$tmp"' EXIT
key="postgres/$(date -u +%Y%m%dT%H%M%SZ).sql.gz"

# POSTGRES_USER and POSTGRES_DB are the container's own settings
# (config/deploy.yml), read inside it, over the local socket.
# shellcheck disable=SC2016 # expanded inside the container
docker exec "$DB_CONTAINER" sh -c 'exec pg_dump --no-owner -U "$POSTGRES_USER" "$POSTGRES_DB"' | gzip >"$tmp"

aws s3 cp "$tmp" "s3://$BACKUP_BUCKET/$key" --region "$AWS_REGION" --only-show-errors
echo "pg-backup: uploaded s3://$BACKUP_BUCKET/$key ($(stat -c %s "$tmp") bytes)"
