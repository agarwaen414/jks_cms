#!/usr/bin/env bash
# Nightly backup of the database and mishka_data (uploads, Mnesia, extensions). Run on the VM, e.g.
#   crontab -e  →  15 3 * * * /home/ubuntu/jks_cms/deploy/oracle/backup.sh >> /home/ubuntu/backup.log 2>&1
#
# This keeps copies ON THE VM only. An Always Free instance can be reclaimed, so also copy
# $BACKUP_DIR off the box (e.g. rclone to Oracle Object Storage or Cloudflare R2, both free tiers).
set -euo pipefail
cd "$(dirname "$0")"

BACKUP_DIR=${BACKUP_DIR:-$HOME/backups}
KEEP_DAYS=${KEEP_DAYS:-14}
stamp=$(date -u +%Y%m%dT%H%M%SZ)
mkdir -p "$BACKUP_DIR"

docker compose exec -T db pg_dump -U mishka -Fc mishka_cms > "$BACKUP_DIR/db-$stamp.dump"

# Mnesia is copied while running; it is small and rarely written, but for a guaranteed-consistent
# copy, stop the app first (docker compose stop app) and start it after.
docker compose exec -T app tar czf - -C /app/mishka_data . > "$BACKUP_DIR/mishka_data-$stamp.tar.gz"

find "$BACKUP_DIR" -type f -mtime +"$KEEP_DAYS" -delete
echo "$(date -u) backup ok: $stamp"
