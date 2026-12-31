#!/usr/bin/env bash
set -euo pipefail

BACKUP_GZ="${1:?Usage: restore-db.sh <backup.db.gz> [target_db_path]}"
DB_PATH="${2:-/srv/folio/data/folio.db}"
TMP_DB="${DB_PATH}.restore.tmp"

gzip -dc "${BACKUP_GZ}" > "${TMP_DB}"
sqlite3 "${TMP_DB}" "PRAGMA integrity_check;" | grep -qx "ok"
mv "${TMP_DB}" "${DB_PATH}"
echo "Restored database to ${DB_PATH}"
