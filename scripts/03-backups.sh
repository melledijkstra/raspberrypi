#!/usr/bin/env bash
# ==============================================================================
# Milestone 4: Weekly SQLite -> Google Drive Backup Setup (rclone + cron)
# ==============================================================================
# Installs:
#   - /usr/local/bin/rpi-sqlite-backup  (online SQLite .backup + rclone runner)
#   - /etc/rpi-backup.env               (non-secret paths & retention config)
#   - /var/backups/sqlite               (ephemeral local staging directory)
#   - /etc/cron.d/rpi-sqlite-backup     (weekly Sunday 03:00 cron job as PI_USER)
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh"

require_root
load_env

PI_USER="${PI_USER:-melle}"
PI_HOME="$(getent passwd "${PI_USER}" | cut -d: -f6)"
PI_HOME="${PI_HOME:-/home/${PI_USER}}"
DB_SEARCH_DIR="${DB_SEARCH_DIR:-${PI_HOME}/data}"
RCLONE_REMOTE="${RCLONE_REMOTE:-gdrive}"
RCLONE_DEST_DIR="${RCLONE_DEST_DIR:-raspberrypi-backups/sqlite}"
BACKUP_STAGING_DIR="${BACKUP_STAGING_DIR:-/var/backups/sqlite}"
BACKUP_RETENTION_DAYS="${BACKUP_RETENTION_DAYS:-30}"

log_info "=== [03-backups] Configuring weekly SQLite -> Google Drive backups ==="

# 1. Ensure dependencies exist (safe when run standalone)
ensure_pkgs sqlite3 rclone cron gzip

# 2. Install the backup runner script
install_if_changed "${REPO_ROOT}/templates/sqlite-backup.sh" "/usr/local/bin/rpi-sqlite-backup" 0755 || true

# 3. Render non-secret backup environment file (/etc/rpi-backup.env)
tmp_env="$(mktemp)"
tmp_cron="$(mktemp)"
trap 'rm -f "${tmp_env}" "${tmp_cron}"' EXIT

cat > "${tmp_env}" <<EOF
# Managed by raspberrypi setup repo (scripts/03-backups.sh)
# Non-secret configuration for /usr/local/bin/rpi-sqlite-backup
DB_SEARCH_DIR=${DB_SEARCH_DIR}
RCLONE_REMOTE=${RCLONE_REMOTE}
RCLONE_DEST_DIR=${RCLONE_DEST_DIR}
BACKUP_STAGING_DIR=${BACKUP_STAGING_DIR}
BACKUP_RETENTION_DAYS=${BACKUP_RETENTION_DAYS}
EOF

install_if_changed "${tmp_env}" "/etc/rpi-backup.env" 0644 || true

# 4. Create local staging directory owned by PI_USER (0750)
if [[ ! -d "${BACKUP_STAGING_DIR}" ]]; then
  install -d -m 0750 -o "${PI_USER}" -g "${PI_USER}" "${BACKUP_STAGING_DIR}"
  log_ok "Created staging directory: ${BACKUP_STAGING_DIR}"
else
  chown "${PI_USER}:${PI_USER}" "${BACKUP_STAGING_DIR}"
  chmod 0750 "${BACKUP_STAGING_DIR}"
  log_ok "Staging directory ready: ${BACKUP_STAGING_DIR}"
fi

# 5. Install idempotent weekly cron job in /etc/cron.d/
# Note: /etc/cron.d/* files MUST be owned by root:root, mode 0644, and have no dots in filename.
cat > "${tmp_cron}" <<EOF
# Managed by raspberrypi setup repo (scripts/03-backups.sh)
# Weekly SQLite -> Google Drive backup (every Sunday at 03:00 AM)
SHELL=/bin/bash
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

0 3 * * 0 ${PI_USER} /usr/local/bin/rpi-sqlite-backup 2>&1 | /usr/bin/logger -t rpi-sqlite-backup
EOF

install_if_changed "${tmp_cron}" "/etc/cron.d/rpi-sqlite-backup" 0644 || true
chown root:root /etc/cron.d/rpi-sqlite-backup

# 6. Check whether PI_USER has configured the rclone remote yet
if sudo -u "${PI_USER}" rclone listremotes 2>/dev/null | grep -qx "${RCLONE_REMOTE}:"; then
  log_ok "rclone remote '${RCLONE_REMOTE}:' is configured for ${PI_USER}"
else
  log_warn "rclone remote '${RCLONE_REMOTE}:' is NOT configured yet for ${PI_USER}."
  log_warn "Configure Google Drive interactively (keeps OAuth token off Git):"
  log_warn "  1. On your Pi:     rclone config  (new remote named '${RCLONE_REMOTE}', type 'drive')"
  log_warn "  2. On your laptop: rclone authorize \"drive\"  (paste the token back into the Pi)"
fi

log_ok "=== [03-backups] Complete ==="
