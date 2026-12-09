#!/usr/bin/env bash
# ==============================================================================
# Milestone 6: Reusable Systemd Web App Template Unit
# ==============================================================================
# Installs /etc/systemd/system/webapp@.service so any web app placed in
# ~/projects/<name>/ with an executable start.sh can be managed via:
#   sudo systemctl enable --now webapp@<name>.service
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

log_info "=== [05-web-templates] Installing systemd webapp@.service template ==="

tmp_unit="$(mktemp)"
trap 'rm -f "${tmp_unit}"' EXIT

sed \
  -e "s|__PI_USER__|${PI_USER}|g" \
  -e "s|__APPS_DIR__|${APPS_DIR}|g" \
  -e "s|__DATA_DIR__|${DB_SEARCH_DIR}|g" \
  "${REPO_ROOT}/templates/systemd/webapp@.service" > "${tmp_unit}"

if install_if_changed "${tmp_unit}" "/etc/systemd/system/webapp@.service" 0644; then
  log_info "Reloading systemd daemon..."
  systemctl daemon-reload
  log_ok "Reloaded systemd daemon"
fi

log_info "Template ready. To run an app at ${APPS_DIR}/<name>/start.sh (data in ${DB_SEARCH_DIR}/<name>):"
log_info "  sudo systemctl enable --now webapp@<name>.service"
log_ok "=== [05-web-templates] Complete ==="
