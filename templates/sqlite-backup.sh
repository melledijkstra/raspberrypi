#!/usr/bin/env bash
# ==============================================================================
# Safe Online SQLite Backup -> Google Drive via rclone
# ==============================================================================
# Installed to: /usr/local/bin/rpi-sqlite-backup
# Config file : /etc/rpi-backup.env (non-secret paths & retention)
# Credentials : ~/.config/rclone/rclone.conf (NEVER committed to Git)
#
# Usage:
#   rpi-sqlite-backup             # Run full backup & upload
#   rpi-sqlite-backup --dry-run   # Create local snapshots & simulate rclone upload
# ==============================================================================
set -euo pipefail

DRY_RUN=0
if [[ "${1:-}" == "--dry-run" ]]; then
  DRY_RUN=1
fi

CONFIG_FILE="/etc/rpi-backup.env"
if [[ -f "${CONFIG_FILE}" ]]; then
  # shellcheck disable=SC1090
  source "${CONFIG_FILE}"
fi

DB_SEARCH_DIR="${DB_SEARCH_DIR:-${HOME}/data}"
RCLONE_REMOTE="${RCLONE_REMOTE:-gdrive}"
RCLONE_DEST_DIR="${RCLONE_DEST_DIR:-raspberrypi-backups/sqlite}"
BACKUP_STAGING_DIR="${BACKUP_STAGING_DIR:-/var/backups/sqlite}"
BACKUP_RETENTION_DAYS="${BACKUP_RETENTION_DAYS:-30}"

TIMESTAMP="$(date +%Y-%m-%d_%H%M%S)"
RUN_DIR="${BACKUP_STAGING_DIR}/${TIMESTAMP}"

cleanup() {
  rm -rf "${RUN_DIR}"
}
trap cleanup EXIT

mkdir -p "${RUN_DIR}"

echo "[$(date -Iseconds)] Starting SQLite backup (search: ${DB_SEARCH_DIR}, dry-run: ${DRY_RUN})"

# 1. Discover all SQLite database files under DB_SEARCH_DIR
mapfile -t DB_FILES < <(
  find "${DB_SEARCH_DIR}" -type f \( -name '*.db' -o -name '*.sqlite' -o -name '*.sqlite3' \) 2>/dev/null | sort
)

if [[ "${#DB_FILES[@]}" -eq 0 ]]; then
  echo "[$(date -Iseconds)] No SQLite databases found under ${DB_SEARCH_DIR}. Nothing to back up."
  exit 0
fi

# 2. Take consistent online snapshots using sqlite3 `.backup` + gzip
snapshot_count=0
for db_path in "${DB_FILES[@]}"; do
  # Preserve relative directory structure as a flat, collision-free filename
  rel_path="${db_path#"${DB_SEARCH_DIR}"/}"
  safe_name="${rel_path//\//__}"
  snapshot_path="${RUN_DIR}/${safe_name}"

  echo "  -> Snapshotting ${db_path}..."
  sqlite3 "${db_path}" ".timeout 5000" ".backup '${snapshot_path}'"
  gzip -f "${snapshot_path}"
  snapshot_count=$((snapshot_count + 1))
done

echo "[$(date -Iseconds)] Created ${snapshot_count} compressed snapshot(s) in ${RUN_DIR}."

# 3. Verify rclone remote is configured before uploading
if ! rclone listremotes 2>/dev/null | grep -qx "${RCLONE_REMOTE}:"; then
  echo "ERROR: rclone remote '${RCLONE_REMOTE}:' is not configured for user '$(whoami)'." >&2
  echo "Run 'rclone config' to create the '${RCLONE_REMOTE}' Google Drive remote." >&2
  exit 1
fi

REMOTE_TARGET="${RCLONE_REMOTE}:${RCLONE_DEST_DIR}/${TIMESTAMP}"
RCLONE_FLAGS=(--stats-one-line --stats=30s)
if [[ "${DRY_RUN}" -eq 1 ]]; then
  RCLONE_FLAGS+=(--dry-run)
fi

echo "[$(date -Iseconds)] Uploading snapshots to ${REMOTE_TARGET}..."
rclone copy "${RUN_DIR}" "${REMOTE_TARGET}" "${RCLONE_FLAGS[@]}"

# 4. Prune remote backups older than BACKUP_RETENTION_DAYS
echo "[$(date -Iseconds)] Pruning remote backups older than ${BACKUP_RETENTION_DAYS} days..."
rclone delete "${RCLONE_REMOTE}:${RCLONE_DEST_DIR}" --min-age "${BACKUP_RETENTION_DAYS}d" "${RCLONE_FLAGS[@]}"
rclone rmdirs "${RCLONE_REMOTE}:${RCLONE_DEST_DIR}" --leave-root "${RCLONE_FLAGS[@]}"

echo "[$(date -Iseconds)] SQLite backup complete."
