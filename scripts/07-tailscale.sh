#!/usr/bin/env bash
# ==============================================================================
# Milestone 8: Tailscale VPN & App Serving (Remote Access without Port Forwarding)
# ==============================================================================
# Installs Tailscale from the official Debian apt repository, enables
# tailscaled.service, grants PI_USER operator permissions (so `tailscale serve`
# works without sudo), and optionally authenticates using TAILSCALE_AUTHKEY
# from the gitignored .env file.
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh"

require_root
load_env

PI_USER="${PI_USER:-melle}"
TAILSCALE_SSH="${TAILSCALE_SSH:-0}"
TAILSCALE_AUTHKEY="${TAILSCALE_AUTHKEY:-}"
TAILSCALE_EXTRA_ARGS="${TAILSCALE_EXTRA_ARGS:-}"

log_info "=== [07-tailscale] Configuring Tailscale remote access ==="

# 1. Ensure prerequisites for apt HTTPS repo
ensure_pkgs ca-certificates curl gnupg

# 2. Detect Debian/Raspberry Pi OS codename (e.g. bookworm, trixie)
# shellcheck source=/dev/null
CODENAME="$(. /etc/os-release && printf '%s' "${VERSION_CODENAME:-bookworm}")"
KEYRING="/usr/share/keyrings/tailscale-archive-keyring.gpg"
REPO_LIST="/etc/apt/sources.list.d/tailscale.list"

install -d -m 0755 /usr/share/keyrings

if [[ ! -s "${KEYRING}" ]]; then
  log_info "Adding Tailscale GPG key (${CODENAME})..."
  curl -fsSL "https://pkgs.tailscale.com/stable/debian/${CODENAME}.noarmor.gpg" -o "${KEYRING}"
  chmod 0644 "${KEYRING}"
  log_ok "Installed ${KEYRING}"
else
  log_ok "Tailscale GPG key already present: ${KEYRING}"
fi

tmp_repo="$(mktemp)"
trap 'rm -f "${tmp_repo}"' EXIT
curl -fsSL "https://pkgs.tailscale.com/stable/debian/${CODENAME}.tailscale-keyring.list" -o "${tmp_repo}"

if install_if_changed "${tmp_repo}" "${REPO_LIST}" 0644; then
  # Force apt-get update before installing tailscale from the newly added repo
  _APT_UPDATED=0
fi

# 3. Install Tailscale package
ensure_pkgs tailscale

# 4. Enable and start tailscaled.service
if ! systemctl is-enabled --quiet tailscaled 2>/dev/null || ! systemctl is-active --quiet tailscaled 2>/dev/null; then
  log_info "Enabling and starting tailscaled.service..."
  systemctl enable --now tailscaled
  log_ok "tailscaled.service is active"
else
  log_ok "tailscaled.service already enabled and active"
fi

# 5. Grant PI_USER operator permissions so `tailscale status` & `tailscale serve`
#    can be run without sudo
tailscale set --operator="${PI_USER}"
log_ok "Set Tailscale operator to ${PI_USER}"

# 6. Check authentication state and connect if TAILSCALE_AUTHKEY is provided
backend_state="$(
  tailscale status --json 2>/dev/null \
    | sed -n 's/.*"BackendState"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' \
    | head -n 1
)"

up_args=(--operator="${PI_USER}")
if [[ "${TAILSCALE_SSH}" -eq 1 ]]; then
  up_args+=(--ssh)
fi
if [[ -n "${TAILSCALE_EXTRA_ARGS}" ]]; then
  # shellcheck disable=SC2206
  extra_arr=(${TAILSCALE_EXTRA_ARGS})
  up_args+=("${extra_arr[@]}")
fi

if [[ "${backend_state}" == "Running" ]]; then
  ts_ip="$(tailscale ip -4 2>/dev/null | head -n 1 || true)"
  log_ok "Tailscale is connected (${ts_ip:-IP unavailable})"
  if [[ "${TAILSCALE_SSH}" -eq 1 ]]; then
    tailscale set --ssh
  fi
elif [[ -n "${TAILSCALE_AUTHKEY}" ]]; then
  log_info "Authenticating Tailscale using TAILSCALE_AUTHKEY from .env..."
  tailscale up --authkey="${TAILSCALE_AUTHKEY}" "${up_args[@]}"
  ts_ip="$(tailscale ip -4 2>/dev/null | head -n 1 || true)"
  log_ok "Tailscale connected (${ts_ip:-IP unavailable})"
else
  log_warn "Tailscale is installed but NOT authenticated yet."
  if [[ "${TAILSCALE_SSH}" -eq 1 ]]; then
    log_warn "Run once interactively: sudo tailscale up --ssh --operator=${PI_USER}"
  else
    log_warn "Run once interactively: sudo tailscale up --operator=${PI_USER}"
  fi
  log_warn "Tip: Disable key expiry for this Pi in the Tailscale Admin Console so it stays connected."
fi

log_info "Installed version:"
printf '  tailscale : %s\n' "$(tailscale version | head -n 1)"
log_ok "=== [07-tailscale] Complete ==="
