#!/usr/bin/env bash
# ==============================================================================
# Milestone 2: Idempotent ZRAM Swap & Kernel VM Tuning (Pi 3B — 1 GB RAM)
# ==============================================================================
# Configures compressed RAM swap and tunes Linux VM parameters so a 1 GB Pi 3B
# stays responsive under load without wearing out the microSD card.
#
# Handles both:
#   - Raspberry Pi OS Trixie (built-in systemd-zram-generator / dev-zram0.swap)
#   - Raspberry Pi OS Bookworm / Debian (zram-tools / zramswap.service)
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh"

require_root
load_env

ZRAM_ALGO="${ZRAM_ALGO:-zstd}"
ZRAM_PERCENT="${ZRAM_PERCENT:-50}"

log_info "=== [01-zram] Configuring ZRAM compressed swap & VM tuning ==="

# 1. Disable legacy microSD swapfile if present (prevents slow I/O & SD wear)
if systemctl list-unit-files dphys-swapfile.service &>/dev/null; then
  if systemctl is-enabled dphys-swapfile.service &>/dev/null || systemctl is-active dphys-swapfile.service &>/dev/null; then
    log_info "Disabling legacy dphys-swapfile.service..."
    systemctl disable --now dphys-swapfile.service
    log_ok "Disabled dphys-swapfile.service"
  else
    log_ok "dphys-swapfile.service already disabled"
  fi
fi

# 2. Ensure zram-tools is installed
ensure_pkgs zram-tools

# 3. Render /etc/default/zramswap from template (honoring .env overrides)
tmp_zram_conf="$(mktemp)"
trap 'rm -f "${tmp_zram_conf}"' EXIT

sed \
  -e "s/^ALGO=.*/ALGO=${ZRAM_ALGO}/" \
  -e "s/^PERCENT=.*/PERCENT=${ZRAM_PERCENT}/" \
  "${REPO_ROOT}/templates/zramswap.conf" > "${tmp_zram_conf}"

zram_changed=0
if install_if_changed "${tmp_zram_conf}" "/etc/default/zramswap" 0644; then
  zram_changed=1
fi

# 4. Avoid conflict between Pi OS Trixie's systemd-zram-generator and zram-tools
if systemctl is-active --quiet dev-zram0.swap 2>/dev/null; then
  log_ok "OS-managed zram (dev-zram0.swap via rpi-swap) is already active."
  if systemctl is-enabled --quiet zramswap.service 2>/dev/null; then
    log_info "Disabling redundant zramswap.service to prevent /dev/zram0 collision..."
    systemctl disable zramswap.service
    log_ok "Disabled redundant zramswap.service (dev-zram0.swap remains active)"
  else
    log_ok "Redundant zramswap.service already disabled"
  fi
else
  # Bookworm / generic Debian path: manage zram via zram-tools
  if ! systemctl is-enabled --quiet zramswap.service 2>/dev/null; then
    systemctl enable zramswap.service
  fi
  if [[ "${zram_changed}" -eq 1 ]] || ! systemctl is-active --quiet zramswap.service; then
    log_info "Starting/reloading zramswap.service..."
    systemctl restart zramswap.service
    log_ok "zramswap.service is active"
  else
    log_ok "zramswap.service already active and up to date"
  fi
fi

# 5. Tune Linux kernel VM settings for ZRAM on 1 GB RAM
tmp_sysctl="$(mktemp)"
trap 'rm -f "${tmp_zram_conf}" "${tmp_sysctl}"' EXIT

cat > "${tmp_sysctl}" <<'EOF'
# Managed by raspberrypi setup repo (scripts/01-zram.sh)
# Prefer swapping cold pages to fast compressed RAM (zram) to keep file cache warm
vm.swappiness=100
# Disable multi-page disk swap readahead (zram is random-access RAM, not a spinning disk)
vm.page-cluster=0
# Retain filesystem dentry/inode cache longer to reduce microSD reads
vm.vfs_cache_pressure=50
EOF

if install_if_changed "${tmp_sysctl}" "/etc/sysctl.d/99-zram.conf" 0644; then
  log_info "Applying kernel VM parameters..."
  sysctl -p /etc/sysctl.d/99-zram.conf >/dev/null
  log_ok "Applied /etc/sysctl.d/99-zram.conf"
fi

log_info "Current swap status:"
swapon --show
zramctl
log_ok "=== [01-zram] Complete ==="
