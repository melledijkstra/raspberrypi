# Raspberry Pi 3B Server Setup

An idempotent, lightweight, GitHub-ready infrastructure repository for provisioning a **Raspberry Pi 3 Model B** (ARM64, 1 GB RAM, 64-bit Raspberry Pi OS Lite) as an application and SQLite database server.

## Design Principles

- **Memory-first:** Configures compressed RAM swap (`zram-tools`) before installing or running workloads, protecting the 1 GB RAM limit and reducing microSD wear.
- **Idempotent:** Every script in `scripts/` can be run repeatedly without duplicating configuration lines, breaking services, or failing on existing state.
- **Zero-secret repository:** `.env`, `rclone.conf`, SSH keys, and personalized `cloud-init/user-data` files are strictly gitignored. Only `.example` templates are committed.
- **Zero-touch first boot:** Uses `cloud-init` (`user-data`) on the SD card's boot partition to bootstrap the Pi automatically.

## Repository Layout

```text
.
├── .gitignore                 # Blocks secrets, keys, DBs, and personalized cloud-init files
├── .env.example               # Template for local/server environment variables
├── cloud-init/
│   └── user-data.example      # First-boot provisioning template
├── scripts/
│   ├── lib/common.sh          # Shared logging and idempotency helpers
│   ├── 01-zram.sh             # Compressed RAM swap (runs first)
│   ├── 02-packages.sh         # Core packages (sqlite3, rclone, etc.)
│   ├── 03-backups.sh          # Weekly SQLite -> Google Drive cron backups
│   ├── 04-antigravity.sh      # Antigravity CLI installation
│   └── 05-web-templates.sh    # Reusable systemd service templates
├── templates/                 # Config files and systemd unit templates
└── setup.sh                   # Main idempotent orchestrator
```

## Quick Start

1. Copy `.env.example` to `.env` and fill in your values.
2. Flash 64-bit Raspberry Pi OS Lite with `cloud-init/user-data` (see Milestone 1 instructions).
3. Run `./setup.sh` on the Pi (or let `cloud-init` run it automatically on first boot).
