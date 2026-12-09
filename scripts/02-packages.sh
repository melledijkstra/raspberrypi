#!/usr/bin/env bash
# ==============================================================================
# Milestone 3: Core Packages & Server Directory Layout
# ==============================================================================
# Installs lightweight, essential server tooling (sqlite3, rclone, cron, etc.)
# and prepares the projects and database directories for your applications.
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
APPS_DIR="${APPS_DIR:-${PI_HOME}/projects}"
DB_SEARCH_DIR="${DB_SEARCH_DIR:-${PI_HOME}/data}"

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

# 3. Prepare projects and database directories owned by PI_USER
ensure_user_dir() {
  local dir="$1"
  local mode="$2"
  if [[ ! -d "${dir}" ]]; then
    log_info "Creating ${dir} owned by ${PI_USER}:${PI_USER}..."
    install -d -m "${mode}" -o "${PI_USER}" -g "${PI_USER}" "${dir}"
    log_ok "Created ${dir}"
  else
    local current_owner
    current_owner="$(stat -c '%U:%G' "${dir}")"
    if [[ "${current_owner}" != "${PI_USER}:${PI_USER}" ]]; then
      chown "${PI_USER}:${PI_USER}" "${dir}"
      log_ok "Updated ownership of ${dir} to ${PI_USER}:${PI_USER}"
    else
      log_ok "Directory already ready: ${dir} (${current_owner})"
    fi
  fi
}

ensure_user_dir "${APPS_DIR}" 0755
ensure_user_dir "${DB_SEARCH_DIR}" 0750

log_info "Installed versions:"
printf '  sqlite3 : %s\n' "$(sqlite3 --version)"
printf '  rclone  : %s\n' "$(rclone version | head -n 1)"
log_ok "=== [02-packages] Complete ==="
