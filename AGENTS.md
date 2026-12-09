# Raspberry Pi 3B Infrastructure Rules

- **Target Hardware:** Raspberry Pi 3 Model B (ARM64 / aarch64, 1 GB RAM, microSD storage).
- **OS:** Raspberry Pi OS Lite (64-bit, Debian-based).
- **Idempotency:** Every script must be safe to run repeatedly without duplicating config lines, failing on existing directories/services, or breaking state.
- **Memory Discipline:** Configure zram swap first; avoid heavy daemons; keep services lightweight.
- **Secrets:** Keep credentials, tokens, and `rclone.conf` out of tracked files; use `.env` (gitignored) or `sops`/`age` encrypted files.
- **Shared Defaults:** Resolve `PI_USER`, `PI_HOME`, `APPS_DIR`, and `DB_SEARCH_DIR` via `load_env` in `scripts/lib/common.sh` instead of duplicating defaults across modules.
- **Workflow:** Validate scripts locally (`shellcheck -x`, `bash -n`, executable bits) and open clean PRs; verify live state on the Pi via SSH (`melle@raspberrypi.local` or Tailscale MagicDNS).
