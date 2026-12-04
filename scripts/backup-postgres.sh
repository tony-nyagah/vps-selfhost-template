#!/usr/bin/env bash
set -euo pipefail

CONTAINER_NAME="${1:-example-db}"
BACKUP_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/backups"
RETENTION_DAYS="${RETENTION_DAYS:-14}"
TIMESTAMP="$(date -u +%Y%m%dT%H%M%SZ)"

mkdir -p "$BACKUP_DIR"

BACKUP_FILE="${BACKUP_DIR}/${CONTAINER_NAME}_${TIMESTAMP}.sql.gz"
TMP_FILE="${BACKUP_FILE}.partial"
trap 'rm -f "$TMP_FILE"' EXIT

# Credentials come from the container's own environment, so no .env parsing is needed
podman exec "$CONTAINER_NAME" sh -c 'pg_dump -U "$POSTGRES_USER" "$POSTGRES_DB"' | gzip > "$TMP_FILE"
mv "$TMP_FILE" "$BACKUP_FILE"

# Prune backups older than retention window
find "$BACKUP_DIR" -type f -name "*.sql.gz" -mtime +"$RETENTION_DAYS" -delete

# Optional offsite copy: same-disk backups do not survive a disk failure
if [[ -n "${OFFSITE_RSYNC_TARGET:-}" ]]; then
  rsync -a --delete "$BACKUP_DIR"/ "$OFFSITE_RSYNC_TARGET"/
fi

echo "Backup written to ${BACKUP_FILE}"
