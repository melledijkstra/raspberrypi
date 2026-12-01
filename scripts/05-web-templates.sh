#!/usr/bin/env bash
# ==============================================================================
# Milestone 6: Reusable Systemd Web App Template Unit
# ==============================================================================
# Installs /etc/systemd/system/webapp@.service so any web app placed in
# /srv/apps/<name>/ with an executable start.sh can be managed via:
#   sudo systemctl enable --now webapp@<name>.service
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh"

require_root
load_env

PI_USER="${PI_USER:-melle}"
APPS_DIR="${APPS_DIR:-/srv/apps}"

log_info "=== [05-web-templates] Installing systemd webapp@.service template ==="

tmp_unit="$(mktemp)"
trap 'rm -f "${tmp_unit}"' EXIT

sed \
  -e "s|__PI_USER__|${PI_USER}|g" \
  -e "s|__APPS_DIR__|${APPS_DIR}|g" \
  "${REPO_ROOT}/templates/systemd/webapp@.service" > "${tmp_unit}"

if install_if_changed "${tmp_unit}" "/etc/systemd/system/webapp@.service" 0644; then
  log_info "Reloading systemd daemon..."
  systemctl daemon-reload
  log_ok "Reloaded systemd daemon"
fi

log_info "Template ready. To run an app at ${APPS_DIR}/<name>/start.sh:"
log_info "  sudo systemctl enable --now webapp@<name>.service"
log_ok "=== [05-web-templates] Complete ==="
