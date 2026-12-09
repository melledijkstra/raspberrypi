#!/usr/bin/env bash
# ==============================================================================
# Milestone 8: Tailscale VPN & App Serving (Remote Access without Port Forwarding)
# ==============================================================================
# Installs Tailscale via the official installer (idempotently), enables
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

# 1. Ensure prerequisites for the official installer
ensure_pkgs ca-certificates curl

# 2. Install Tailscale via official installer if not already present
if command -v tailscale >/dev/null 2>&1; then
  log_ok "Tailscale already installed ($(tailscale version | head -n 1))"
else
  log_info "Installing Tailscale via official installer..."
  curl -fsSL https://tailscale.com/install.sh | sh
  log_ok "Installed Tailscale ($(tailscale version | head -n 1))"
fi

# 3. Enable and start tailscaled.service
if ! systemctl is-enabled --quiet tailscaled 2>/dev/null || ! systemctl is-active --quiet tailscaled 2>/dev/null; then
  log_info "Enabling and starting tailscaled.service..."
  systemctl enable --now tailscaled
  log_ok "tailscaled.service is active"
else
  log_ok "tailscaled.service already enabled and active"
fi

# 4. Grant PI_USER operator permissions so `tailscale status` & `tailscale serve`
#    can be run without sudo
tailscale set --operator="${PI_USER}"
log_ok "Set Tailscale operator to ${PI_USER}"

# 5. Check authentication state and connect if TAILSCALE_AUTHKEY is provided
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
