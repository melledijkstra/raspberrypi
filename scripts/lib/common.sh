#!/usr/bin/env bash
# ==============================================================================
# Shared Library for Idempotent Raspberry Pi Setup Scripts
# ==============================================================================
# Sourced by scripts/01-*.sh .. scripts/05-*.sh and setup.sh.
# Provides:
#   - Consistent logging (log_info, log_ok, log_warn, log_err)
#   - Root privilege check (require_root)
#   - Optional .env loader (load_env)
#   - Idempotent apt installer (ensure_pkgs)
#   - Change-detecting file installer (install_if_changed)
# ==============================================================================

# Guard against double-sourcing when setup.sh runs multiple modules
if [[ -n "${_RPI_COMMON_SH_LOADED:-}" ]]; then
  return 0
fi
_RPI_COMMON_SH_LOADED=1

REPO_ROOT="${REPO_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"
_APT_UPDATED=0

# --- Logging ------------------------------------------------------------------
log_info() { printf '\033[1;34m[INFO]\033[0m  %s\n' "$*"; }
log_ok()   { printf '\033[1;32m[OK]\033[0m    %s\n' "$*"; }
log_warn() { printf '\033[1;33m[WARN]\033[0m  %s\n' "$*" >&2; }
log_err()  { printf '\033[1;31m[ERR]\033[0m   %s\n' "$*" >&2; }

# --- Privilege & Environment --------------------------------------------------
require_root() {
  if [[ "${EUID}" -ne 0 ]]; then
    log_err "This script must be run with root privileges (use: sudo $0)."
    exit 1
  fi
}

load_env() {
  local env_file="${REPO_ROOT}/.env"
  if [[ -f "${env_file}" ]]; then
    log_info "Loading environment overrides from ${env_file}"
    set -a
    # shellcheck disable=SC1090
    source "${env_file}"
    set +a
  fi

  # Shared defaults (overridable via .env or environment)
  PI_USER="${PI_USER:-melle}"
  PI_HOME="${PI_HOME:-$(getent passwd "${PI_USER}" 2>/dev/null | cut -d: -f6 || true)}"
  PI_HOME="${PI_HOME:-/home/${PI_USER}}"
  APPS_DIR="${APPS_DIR:-${PI_HOME}/projects}"
  DB_SEARCH_DIR="${DB_SEARCH_DIR:-${PI_HOME}/data}"
  export PI_USER PI_HOME APPS_DIR DB_SEARCH_DIR
}

# --- Idempotent Package Management --------------------------------------------
# Installs only packages that are not already installed via dpkg.
# Runs `apt-get update` at most once per execution.
ensure_pkgs() {
  local missing=()
  local pkg
  for pkg in "$@"; do
    if ! dpkg-query -W -f='${Status}' "${pkg}" 2>/dev/null | grep -q "install ok installed"; then
      missing+=("${pkg}")
    fi
  done

  if [[ "${#missing[@]}" -eq 0 ]]; then
    log_ok "Packages already installed: $*"
    return 0
  fi

  if [[ "${_APT_UPDATED}" -eq 0 ]]; then
    log_info "Updating apt package index..."
    DEBIAN_FRONTEND=noninteractive apt-get update -qq
    _APT_UPDATED=1
  fi

  log_info "Installing missing packages: ${missing[*]}"
  DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends "${missing[@]}"
  log_ok "Installed: ${missing[*]}"
}

# --- Change-Detecting File Installer ------------------------------------------
# Copies <src> to <dest> with <mode> ONLY if <dest> does not exist or differs.
# Returns 0 if the file was updated (changed), 1 if already identical (unchanged).
install_if_changed() {
  local src="$1"
  local dest="$2"
  local mode="${3:-0644}"

  if [[ -f "${dest}" ]] && cmp -s "${src}" "${dest}"; then
    chmod "${mode}" "${dest}"
    log_ok "Unchanged: ${dest}"
    return 1
  fi

  install -D -m "${mode}" "${src}" "${dest}"
  log_ok "Updated: ${dest}"
  return 0
}
