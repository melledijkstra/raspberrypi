#!/usr/bin/env bash
# ==============================================================================
# Workstation Helper: Prepare a Flashed Raspberry Pi OS microSD Card
# ==============================================================================
# Automates everything after flashing Raspberry Pi OS Lite:
#   1. Reads your SSH public key (~/.ssh/id_ed25519.pub by default)
#   2. Renders cloud-init/user-data from cloud-init/user-data.example
#   3. Copies user-data to the mounted `bootfs` partition
#   4. Creates the empty `ssh` file on `bootfs` so sshd starts on first boot
#   5. Flushes writes with `sync`
#
# Usage:
#   ./scripts/prepare-sd.sh [BOOTFS_PATH] [SSH_PUBKEY_PATH]
# ==============================================================================
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TEMPLATE="${REPO_ROOT}/cloud-init/user-data.example"
OUTPUT="${REPO_ROOT}/cloud-init/user-data"

# 1. Locate bootfs mount point
BOOTFS="${1:-}"
if [[ -z "${BOOTFS}" ]]; then
  for candidate in \
    "/run/media/${USER}/bootfs" \
    "/media/${USER}/bootfs" \
    "/Volumes/bootfs"; do
    if [[ -d "${candidate}" ]]; then
      BOOTFS="${candidate}"
      break
    fi
  done
fi

if [[ -z "${BOOTFS}" || ! -d "${BOOTFS}" ]]; then
  echo "ERROR: Could not find mounted 'bootfs' partition." >&2
  echo "Insert the flashed SD card or pass the path explicitly:" >&2
  echo "  $0 /run/media/${USER}/bootfs" >&2
  exit 1
fi

# 2. Locate SSH public key
PUBKEY_PATH="${2:-}"
if [[ -z "${PUBKEY_PATH}" ]]; then
  for candidate in \
    "${HOME}/.ssh/id_ed25519.pub" \
    "${HOME}/.ssh/id_rsa.pub"; do
    if [[ -f "${candidate}" ]]; then
      PUBKEY_PATH="${candidate}"
      break
    fi
  done
fi

if [[ -z "${PUBKEY_PATH}" || ! -f "${PUBKEY_PATH}" ]]; then
  echo "ERROR: No SSH public key found (~/.ssh/id_ed25519.pub or id_rsa.pub)." >&2
  echo "Generate one first with: ssh-keygen -t ed25519" >&2
  exit 1
fi

SSH_PUBKEY="$(tr -d '\r\n' < "${PUBKEY_PATH}")"

# 3. Render cloud-init/user-data (gitignored) from template
echo "[1/4] Rendering cloud-init/user-data using ${PUBKEY_PATH}..."
awk -v key="${SSH_PUBKEY}" '{ gsub(/YOUR_SSH_PUBLIC_KEY/, key); print }' "${TEMPLATE}" > "${OUTPUT}"

# 4. Copy user-data and enable SSH on bootfs
echo "[2/4] Copying user-data to ${BOOTFS}/user-data..."
cp "${OUTPUT}" "${BOOTFS}/user-data"

echo "[3/4] Enabling headless SSH (${BOOTFS}/ssh)..."
touch "${BOOTFS}/ssh"

echo "[4/4] Flushing writes to SD card (sync)..."
sync

echo ""
echo "Done! You can now safely eject ${BOOTFS}, insert the SD card into your Pi, and boot."
echo "After ~2 minutes, connect with:"
echo "  ssh melle@raspberrypi.local"
