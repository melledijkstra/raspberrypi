# Raspberry Pi 3B Infrastructure Rules

- **Target Hardware:** Raspberry Pi 3 Model B (ARM64 / aarch64, 1 GB RAM, microSD storage).
- **OS:** Raspberry Pi OS Lite (64-bit, Debian-based).
- **Idempotency:** Every script or playbook must be safe to run multiple times without duplicating lines, failing on existing directories/services, or breaking state.
- **Memory Discipline:** Always configure zram swap first; avoid heavy daemons; keep services lightweight.
- **Secrets:** Never hardcode credentials, tokens, or `rclone.conf` into tracked files. Use `.env` (gitignored) or `sops`/`age` encrypted files.
- **Workflow:** Guide step-by-step. Generate/update files locally, test via SSH against `pi@raspberrypi.local`, verify state, then prepare clean Git commits.
