#!/usr/bin/env bash
# ==============================================================================
# Main Idempotent Setup Orchestrator for Raspberry Pi 3 Model B
# ==============================================================================
# Runs all numbered provisioning modules in scripts/01-*.sh .. scripts/05-*.sh
# in strict order (zram swap first!). Safe to run repeatedly.
#
# Usage:
#   sudo ./setup.sh
# ==============================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export REPO_ROOT

# shellcheck source=scripts/lib/common.sh
source "${REPO_ROOT}/scripts/lib/common.sh"

require_root
load_env

log_info "Starting Raspberry Pi 3B idempotent setup from ${REPO_ROOT}..."

for module in "${REPO_ROOT}"/scripts/[0-9][0-9]-*.sh; do
  if [[ -x "${module}" ]]; then
    "${module}"
  else
    log_warn "Skipping non-executable module: ${module}"
  fi
done

log_ok "All Raspberry Pi 3B setup modules completed successfully!"
