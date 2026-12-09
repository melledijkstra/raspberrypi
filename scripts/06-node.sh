#!/usr/bin/env bash
# ==============================================================================
# Milestone 7: Node.js Ecosystem (Node.js LTS + Corepack / pnpm)
# ==============================================================================
# Installs Node.js (default: v24 LTS via NodeSource apt repo), enables Corepack
# for pnpm/yarn (`packageManager` support), and installs native addon build
# tools (make, g++, python3) so SQLite bindings (better-sqlite3, sqlite3) build
# cleanly on ARM64 if prebuilds are unavailable.
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh"

require_root
load_env

NODE_MAJOR="${NODE_MAJOR:-24}"
NODE_INSTALL_BUILD_TOOLS="${NODE_INSTALL_BUILD_TOOLS:-1}"

log_info "=== [06-node] Configuring Node.js v${NODE_MAJOR}.x ecosystem & pnpm ==="

# 1. Ensure prerequisites for apt HTTPS repo & GPG keyring
ensure_pkgs ca-certificates curl gnupg

# 2. Configure NodeSource apt repository & keyring idempotently
KEYRING="/etc/apt/keyrings/nodesource.gpg"
REPO_LIST="/etc/apt/sources.list.d/nodesource.list"
REPO_LINE="deb [signed-by=${KEYRING}] https://deb.nodesource.com/node_${NODE_MAJOR}.x nodistro main"

install -d -m 0755 /etc/apt/keyrings

if [[ ! -s "${KEYRING}" ]]; then
  log_info "Adding NodeSource GPG key..."
  curl -fsSL https://deb.nodesource.com/gpgkey/nodesource-repo.gpg.key \
    | gpg --dearmor -o "${KEYRING}"
  chmod 0644 "${KEYRING}"
  log_ok "Installed ${KEYRING}"
else
  log_ok "NodeSource GPG key already present: ${KEYRING}"
fi

tmp_repo="$(mktemp)"
trap 'rm -f "${tmp_repo}"' EXIT
printf '%s\n' "${REPO_LINE}" > "${tmp_repo}"

repo_changed=0
if install_if_changed "${tmp_repo}" "${REPO_LIST}" 0644; then
  repo_changed=1
fi

# 3. Install or upgrade Node.js if missing or different major version
current_major=""
if command -v node >/dev/null 2>&1; then
  current_major="$(node -v | sed -E 's/^v([0-9]+).*/\1/')"
fi

if [[ "${current_major}" == "${NODE_MAJOR}" ]]; then
  log_ok "Node.js v${NODE_MAJOR}.x already installed ($(node -v))"
else
  if [[ "${repo_changed}" -eq 1 || "${_APT_UPDATED}" -eq 0 ]]; then
    log_info "Updating apt package index for NodeSource..."
    DEBIAN_FRONTEND=noninteractive apt-get update -qq
    _APT_UPDATED=1
  fi
  log_info "Installing nodejs (v${NODE_MAJOR}.x)..."
  DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends nodejs
  log_ok "Installed Node.js $(node -v)"
fi

# 4. Enable pnpm (via Corepack when bundled, or global npm fallback)
if command -v pnpm >/dev/null 2>&1; then
  log_ok "pnpm already available ($(command -v pnpm))"
elif command -v corepack >/dev/null 2>&1; then
  log_info "Enabling Corepack (provides pnpm/yarn shims)..."
  corepack enable
  log_ok "Corepack enabled"
else
  log_info "Corepack not bundled; installing pnpm globally via npm..."
  npm install -g pnpm
  log_ok "Installed pnpm globally"
fi

# 5. Optional native addon build tools (zero RAM overhead at runtime; needed for
#    better-sqlite3 / sqlite3 on arm64 when prebuilt binaries aren't available)
if [[ "${NODE_INSTALL_BUILD_TOOLS}" -eq 1 ]]; then
  ensure_pkgs build-essential python3
fi

log_info "Installed versions:"
printf '  node : %s\n' "$(node -v)"
printf '  npm  : %s\n' "$(npm -v)"
if command -v corepack >/dev/null 2>&1; then
  printf '  corepack : %s\n' "$(corepack --version)"
fi
log_ok "=== [06-node] Complete ==="
