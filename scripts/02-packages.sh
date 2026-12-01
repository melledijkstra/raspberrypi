#!/usr/bin/env bash
# ==============================================================================
# Milestone 3: Core Packages & Server Directory Layout
# ==============================================================================
# Installs lightweight, essential server tooling (sqlite3, rclone, cron, etc.)
# and prepares the /srv/apps directory for your applications and databases.
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh"

require_root
load_env

PI_USER="${PI_USER:-melle}"
APPS_DIR="${APPS_DIR:-/srv/apps}"

log_info "=== [02-packages] Installing core packages & preparing directories ==="

# 1. Install lean core packages (--no-install-recommends via ensure_pkgs)
ensure_pkgs \
  ca-certificates \
  cron \
  curl \
  git \
  gnupg \
  htop \
  jq \
  rclone \
  sqlite3

# 2. Ensure cron daemon is enabled and running (needed for weekly backups)
if ! systemctl is-enabled --quiet cron 2>/dev/null || ! systemctl is-active --quiet cron 2>/dev/null; then
  log_info "Enabling and starting cron.service..."
  systemctl enable --now cron
  log_ok "cron.service is active"
else
  log_ok "cron.service already enabled and active"
fi

# 3. Prepare application root directory (/srv/apps) owned by PI_USER
if [[ ! -d "${APPS_DIR}" ]]; then
  log_info "Creating ${APPS_DIR} owned by ${PI_USER}:${PI_USER}..."
  install -d -m 0755 -o "${PI_USER}" -g "${PI_USER}" "${APPS_DIR}"
  log_ok "Created ${APPS_DIR}"
else
  current_owner="$(stat -c '%U:%G' "${APPS_DIR}")"
  if [[ "${current_owner}" != "${PI_USER}:${PI_USER}" ]]; then
    chown "${PI_USER}:${PI_USER}" "${APPS_DIR}"
    log_ok "Updated ownership of ${APPS_DIR} to ${PI_USER}:${PI_USER}"
  else
    log_ok "Directory already ready: ${APPS_DIR} (${current_owner})"
  fi
fi

log_info "Installed versions:"
printf '  sqlite3 : %s\n' "$(sqlite3 --version)"
printf '  rclone  : %s\n' "$(rclone version | head -n 1)"
log_ok "=== [02-packages] Complete ==="
