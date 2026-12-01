#!/usr/bin/env bash
# ==============================================================================
# Milestone 5: Antigravity CLI (`agy`) Installation
# ==============================================================================
# Installs the Antigravity CLI (`agy`) for PI_USER into ~/.local/bin/agy using
# the official installer, and ensures ~/.local/bin is in PATH.
#
# Usage:
#   sudo ./scripts/04-antigravity.sh            # Install if missing (idempotent)
#   sudo ./scripts/04-antigravity.sh --upgrade  # Re-run installer to update agy
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh"

require_root
load_env

PI_USER="${PI_USER:-melle}"
PI_HOME="$(getent passwd "${PI_USER}" | cut -d: -f6)"
AGY_BIN="${PI_HOME}/.local/bin/agy"
FORCE_UPGRADE=0

if [[ "${1:-}" == "--upgrade" ]]; then
  FORCE_UPGRADE=1
fi

log_info "=== [04-antigravity] Installing Antigravity CLI (agy) for ${PI_USER} ==="

# 1. Ensure curl and ca-certificates are present
ensure_pkgs curl ca-certificates

# 2. Install agy as PI_USER (never as root) so it lands in ~/.local/bin/agy
if [[ -x "${AGY_BIN}" && "${FORCE_UPGRADE}" -eq 0 ]]; then
  log_ok "Antigravity CLI already installed at ${AGY_BIN}"
else
  log_info "Running official Antigravity CLI installer as ${PI_USER}..."
  # -H sets HOME=/home/<PI_USER> so the installer writes into PI_USER's home, not /root
  sudo -u "${PI_USER}" -H bash -c 'curl -fsSL https://antigravity.google/cli/install.sh | bash'
  if [[ ! -x "${AGY_BIN}" ]]; then
    log_err "Installer finished, but ${AGY_BIN} was not found."
    exit 1
  fi
  log_ok "Installed Antigravity CLI to ${AGY_BIN}"
fi

# 3. Ensure ~/.local/bin is on PATH for login shells via /etc/profile.d/
tmp_profile="$(mktemp)"
trap 'rm -f "${tmp_profile}"' EXIT

cat > "${tmp_profile}" <<'EOF'
# Managed by raspberrypi setup repo (scripts/04-antigravity.sh)
if [ -d "$HOME/.local/bin" ]; then
  case ":$PATH:" in
    *":$HOME/.local/bin:"*) ;;
    *) export PATH="$HOME/.local/bin:$PATH" ;;
  esac
fi
EOF

install_if_changed "${tmp_profile}" "/etc/profile.d/local-bin.sh" 0644 || true

# 4. Verify installed version
log_info "Installed version:"
printf '  agy : %s\n' "$(sudo -u "${PI_USER}" -H "${AGY_BIN}" --version)"
log_ok "=== [04-antigravity] Complete ==="
