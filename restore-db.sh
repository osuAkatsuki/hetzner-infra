#!/usr/bin/env bash
set -euo pipefail

# Restore the MySQL database from a backup that sql-backup-job uploaded to S3.
# Usage: ./restore-db.sh <backup_name> [age_identity_file]
# Example: ./restore-db.sh 2026-12-21T04:22Z /root/restore-identity
#
# Encrypted backups (*.age) need the age identity that matches sql-backup-job's
# BACKUP_AGE_RECIPIENT. They are compressed with zstd, and older ones with gzip.
# Plain backups (*.sql.gz) need none.

BACKUP_NAME="${1:-}"
AGE_IDENTITY="${2:-}"
S3_ENDPOINT_URL="https://s3.ca-central-1.wasabisys.com"
S3_BUCKET_NAME="akatsuki.pw"
BACKUP_URL="s3://${S3_BUCKET_NAME}/db-backups/${BACKUP_NAME}"
EXPORT_DIR="/tmp/db-restore"

if [ -z "$BACKUP_NAME" ]; then
    echo "Available backups:"
    aws s3 ls "s3://${S3_BUCKET_NAME}/db-backups/" \
        --endpoint-url="${S3_ENDPOINT_URL}" \
        | tail -10
    echo ""
    echo "Usage: $0 <backup_name> [age_identity_file]"
    echo "Example: $0 2026-12-21T04:22Z /root/restore-identity"
    exit 1
fi

if ! listing=$(aws s3 ls "${BACKUP_URL}/" --endpoint-url="${S3_ENDPOINT_URL}"); then
    echo "Cannot list backup ${BACKUP_NAME}. Run $0 without arguments to see the available backups." >&2
    exit 1
fi
file_names=$(awk '{print $4}' <<< "$listing")
suffix=""
for known_suffix in .sql.zst.age .sql.gz.age .sql.gz; do
    grep -q "${known_suffix//./\\.}\$" <<< "$file_names" || continue
    if [ -n "$suffix" ]; then
        echo "Backup ${BACKUP_NAME} has both *${suffix} and *${known_suffix} dumps; restore it by hand." >&2
        exit 1
    fi
    suffix="$known_suffix"
done

if [ -z "$suffix" ]; then
    echo "Backup ${BACKUP_NAME} has no dumps to restore." >&2
    exit 1
fi
if [[ "$suffix" = *.age ]]; then
    if [ -z "$AGE_IDENTITY" ]; then
        echo "Backup ${BACKUP_NAME} is encrypted: pass the age identity file as the second argument." >&2
        exit 1
    fi
    if [ ! -r "$AGE_IDENTITY" ]; then
        echo "Cannot read the age identity file ${AGE_IDENTITY}." >&2
        exit 1
    fi
    command -v age >/dev/null 2>&1 || { echo "age is required to decrypt this backup." >&2; exit 1; }
fi
if [ "$suffix" = .sql.zst.age ]; then
    command -v zstd >/dev/null 2>&1 || { echo "zstd is required to decompress this backup." >&2; exit 1; }
fi

read_dump() {
    case "$suffix" in
        .sql.zst.age) age --decrypt --identity "$AGE_IDENTITY" "$1" | zstd -dc ;;
        .sql.gz.age) age --decrypt --identity "$AGE_IDENTITY" "$1" | gzip -dc ;;
        .sql.gz) gzip -dc "$1" ;;
    esac
}

echo "=== Downloading backup ${BACKUP_NAME} from S3 ==="
rm -rf "${EXPORT_DIR:?}"
mkdir -p "${EXPORT_DIR}"
aws s3 sync \
    --endpoint-url="${S3_ENDPOINT_URL}" \
    "${BACKUP_URL}" \
    "${EXPORT_DIR}"

echo "=== Creating database ==="
mysql -e "CREATE DATABASE IF NOT EXISTS akatsuki;"

echo "=== Restoring tables ==="
dumps=("${EXPORT_DIR}"/*"${suffix}")
count=0
for f in "${dumps[@]}"; do
    table_name=$(basename "$f" "$suffix" | sed 's/^akatsuki\.//')
    count=$((count + 1))
    echo "[${count}/${#dumps[@]}] Restoring ${table_name}..."
    read_dump "$f" | mysql akatsuki
done

echo "=== Restore complete ==="
echo "Restored ${count} tables from backup ${BACKUP_NAME}"

rm -rf "${EXPORT_DIR:?}"
