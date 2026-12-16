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
│   ├── 05-web-templates.sh    # Reusable systemd service templates
│   ├── 06-node.sh             # Node.js LTS, Corepack/pnpm, and native build tools
│   └── 07-tailscale.sh        # Tailscale VPN & HTTPS app serving (`tailscale serve`)
├── templates/                 # Config files and systemd unit templates
└── setup.sh                   # Main idempotent orchestrator
```

## Quick Start

### 1. Flash & Prepare the microSD Card (from your workstation)
1. Flash **Raspberry Pi OS Lite (64-bit)** to your microSD card using Raspberry Pi Imager (skip OS customisation if using Ethernet; only configure Wi-Fi if wireless).
2. Re-insert the SD card so `bootfs` mounts, then run the helper script:
   ```bash
   ./scripts/prepare-sd.sh
   ```
   This automatically reads your SSH public key, renders the gitignored `cloud-init/user-data`, copies it to `bootfs`, creates the `bootfs/ssh` trigger file, and runs `sync`.
3. Eject the SD card, insert it into the Pi 3B, power on, and wait ~2 minutes.

### 2. Connect & Verify
```bash
ssh melle@raspberrypi.local 'cloud-init status --wait && uname -m && free -h && zramctl'
```

### 3. Run or Re-run Setup
`cloud-init` clones this repo and runs `./setup.sh` automatically on first boot. You can also re-run `./setup.sh` anytime safely — every module is idempotent:
```bash
sudo ./setup.sh
```

## Deploying a Web App (`webapp@.service`)

`scripts/05-web-templates.sh` installs a single systemd **template unit** at `/etc/systemd/system/webapp@.service` — you never need to create a separate `webapp@<name>.service` file per app. When you enable `webapp@<name>.service`, systemd instantiates the template automatically by substituting `%i` with `<name>` (matching `~/projects/<name>/`).

Place your app in `~/projects/<name>/` with an executable `start.sh` (using `exec` so `systemd` tracks the server process directly) and an optional `.env`:
```bash
sudo systemctl enable --now webapp@<name>.service
journalctl -u webapp@<name>.service -f
```
Each instance is automatically sandboxed (`ProtectSystem=strict`, `ProtectHome=read-only`, `NoNewPrivileges=true`) and memory-capped (`MemoryHigh=256M`, `MemoryMax=384M`) to protect the 1 GB RAM Pi 3B. It receives `DATA_DIR=~/data/<name>` (overridable via `.env`) and has write access to both its project directory and `~/data`.

## Weekly SQLite Backups

Any `*.db`, `*.sqlite`, or `*.sqlite3` file under `~/data` is snapshotted safely using `sqlite3 .backup`, gzipped, and uploaded to Google Drive every Sunday at 03:00 AM via `/etc/cron.d/rpi-sqlite-backup`.
- Test manually: `rpi-sqlite-backup --dry-run`
- View logs: `journalctl -t rpi-sqlite-backup`

## Remote Access & Serving Apps with Tailscale

`scripts/07-tailscale.sh` installs Tailscale and sets `PI_USER` as operator so you can manage `tailscale serve` without `sudo`.

1. **Authenticate once** (or set `TAILSCALE_AUTHKEY` in your gitignored `.env` before running `setup.sh`):
   ```bash
   sudo tailscale up --operator=melle
   ```
   Then disable **key expiry** for this node in the Tailscale Admin Console so it remains reachable indefinitely.

2. **Serve local web apps over HTTPS to your tailnet** (requires MagicDNS + HTTPS enabled in the Tailscale Admin Console; zero extra Nginx/Caddy RAM overhead):
   ```bash
   # Expose an app running on localhost:3000 (e.g. odysea-server)
   tailscale serve --bg --https=3000 http://127.0.0.1:3000

   # Check active routes or reset
   tailscale serve status
   tailscale serve reset
   ```
