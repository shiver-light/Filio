#!/usr/bin/env bash
set -euo pipefail

DB_PATH="${1:-/srv/folio/data/folio.db}"
BACKUP_DIR="${2:-/srv/folio/backups}"
TIMESTAMP="$(date -u +%Y%m%dT%H%M%SZ)"
OUT_FILE="${BACKUP_DIR}/folio-${TIMESTAMP}.db"

mkdir -p "${BACKUP_DIR}"
sqlite3 "${DB_PATH}" ".backup '${OUT_FILE}'"
gzip -f "${OUT_FILE}"
echo "Backup written: ${OUT_FILE}.gz"
