# General Purpose Termux Kit

The General Purpose Termux Kit turns a normal Android Termux install into a practical local Linux-style workbench for learning, diagnostics, small personal services, and safe development practice.

This kit is not tied to any chat platform, messaging platform, social platform, bot framework, or account automation workflow. It is general purpose only.

## What this kit is for

Use it to learn and operate shell basics, package updates, optional SSH access to your own phone, a local nginx static page, a local Node API, Python virtual environments, Go HTTP servers, service status checks, endpoint checks, resource checks, and manual backups.

Use network tools only on systems and networks you own or have clear permission to manage.

Want a Telegram bot running on the phone? That's a separate kit: [termux-telegram-bot](https://github.com/ApexAiOfficial/termux-telegram-bot).

## Included files

```text
termux-kit/
  README.md
  VERSION
  CHANGELOG.md
  CHECKSUMS.sha256
  general-purpose-termux-bootstrap.sh
  general-purpose-termux-master-guide.md
  general-purpose-termux-quick-reference.md
  general-purpose-termux-troubleshooting.md
  scripts/
    general-status.sh
    general-smoke-test.sh
    general-resource-check.sh
    general-endpoint-check.sh
    general-backup.sh
  examples/
    nginx-site/index.html
    node-api/index.js
    node-api/package.json
    python-venv/hello.py
    python-venv/requirements.txt
    go-server/main.go
```

## Install

1. **Get Termux** from [F-Droid](https://f-droid.org/packages/com.termux/) or the [Termux GitHub releases](https://github.com/termux/termux-app/releases). Get its add-ons (Termux:API, Termux:Boot) from the same place: builds from different sources don't work together. The Google Play build is a separate, experimental one.

2. **Get the kit:**

   ```bash
   pkg install git
   cd ~
   git clone https://github.com/ApexAiOfficial/termux-kit.git
   cd termux-kit
   ```

3. **Preview first.** Nothing is written, installed or started:

   ```bash
   bash general-purpose-termux-bootstrap.sh --dry-run
   ```

4. **Pick a setup.** Tools only (packages and dev tools, no services):

   ```bash
   bash general-purpose-termux-bootstrap.sh --foundation-only
   ```

   Or the default: the same tools plus a local nginx page, the demo Node API and the monitoring helpers. SSH is not part of it; see [SSH (optional)](#ssh-optional).

   ```bash
   bash general-purpose-termux-bootstrap.sh
   ```

5. **Check the services.** They run under termux-services, whose daemon normally starts when you open a Termux session. On a fresh install the script starts it for you. If it couldn't, the summary lists the services it left waiting: open a new Termux session (swipe in from the left edge, tap NEW SESSION) and they start on their own. Then run:

   ```bash
   ~/scripts/general-smoke-test.sh
   ```

Custom ports:

```bash
NGINX_PORT=8181 NODE_API_PORT=9090 bash general-purpose-termux-bootstrap.sh
```

Give the same options and ports every time you run the bootstrap. A run without `NGINX_PORT=8181`, for example, puts nginx back on 8080.

To update later, get the new version of the kit and run the bootstrap again with the same options. This also writes the helper scripts in `~/scripts` again:

```bash
cd ~/termux-kit
git pull
bash general-purpose-termux-bootstrap.sh
```

The dev tools include Python, Node.js with npm, Go, clang, make and cmake. If you already have `nodejs-lts`, the script keeps it instead of swapping in `nodejs`.

## SSH (optional)

SSH is off unless you ask for it, and it's key login only: password login is turned off. Put your computer's public key on the phone first. On your computer, print it with `cat ~/.ssh/id_ed25519.pub`, then on the phone:

```bash
mkdir -p ~/.ssh && nano ~/.ssh/authorized_keys   # paste the key, save
chmod 700 ~/.ssh && chmod 600 ~/.ssh/authorized_keys
bash general-purpose-termux-bootstrap.sh --with-ssh
```

Without a key in `authorized_keys`, the script stops before it installs or changes anything. sshd listens on your network so your computer can reach it (anyone whose key is in `~/.ssh/authorized_keys` can log in, nobody else). Connect from the computer with `ssh -p 8022 <phone-wifi-ip>`, or set `SSH_PORT` for another port.

## Command and script map

| Item | Purpose |
|---|---|
| 🚦 `bash general-purpose-termux-bootstrap.sh --dry-run` | Preview the setup without writing files. |
| 🚀 `bash general-purpose-termux-bootstrap.sh` | Run the default General Purpose setup. |
| 🧱 `bash general-purpose-termux-bootstrap.sh --foundation-only` | Install the foundation without service setup. |
| 🔑 `bash general-purpose-termux-bootstrap.sh --with-ssh` | Also set up key-only SSH (needs your key in `~/.ssh/authorized_keys`). |
| 🔒 `bash general-purpose-termux-bootstrap.sh --no-ssh` | Skip SSH, and turn off the SSH service if it is already on. |
| 🌐 `bash general-purpose-termux-bootstrap.sh --no-nginx` | Skip nginx setup. |
| 🧪 `bash general-purpose-termux-bootstrap.sh --no-node-api` | Skip only the demo Node API service. |
| 📉 `bash general-purpose-termux-bootstrap.sh --no-monitoring` | Skip monitoring helper generation. |
| ❓ `bash general-purpose-termux-bootstrap.sh --help` | Show flags, variables, and rollback limits. |
| 📋 `scripts/general-status.sh` | Show service status, ports, disk usage, and memory. |
| ✅ `scripts/general-smoke-test.sh` | Check tools, services, and expected local endpoints. |
| 📊 `scripts/general-resource-check.sh` | Check disk and memory pressure. |
| 🌍 `scripts/general-endpoint-check.sh` | Check local HTTP endpoints. |
| 💾 `scripts/general-backup.sh` | Create a timestamped app-private backup; shared `/sdcard` export is explicit opt-in. |
| 🧾 `examples/nginx-site/index.html` | Minimal nginx static page example. |
| 🟩 `examples/node-api/` | Minimal Fastify API example. |
| 🐍 `examples/python-venv/` | Minimal Python virtual environment example. |
| 🐹 `examples/go-server/` | Minimal Go HTTP server example. |

## Android and Termux constraints

Termux is not a VPS. Android can kill Termux or pause background work. Termux:Boot helps services start after reboot: the kit's boot hook starts the termux-services daemon, then the kit's services. Open Termux:Boot once after installing it so Android lets it run at boot. Wake locks help keep work alive but cost battery. No uptime guarantee exists, and this kit does not promise a service-level guarantee.

Use a real server when dependable always-on hosting matters.

## Backup and restore note

`general-backup.sh` creates its archive in Termux app-private storage by default, rejects destinations inside the archived roots, excludes and checks for known sensitive material (if the new archive can't be read back for that check, it's deleted rather than kept), and supports an explicit `EXPORT_TO_SHARED=1` copy to `/sdcard/TermuxBackups`. A file that ends in `.partial` is a backup that was broken off, for example because Android stopped Termux. Delete it and run the backup again. Restore is manual and documented in the guide material. There is no automatic restore script in this kit.

## License

Copyright (c) 2026 ApexAiOfficial.

This software is licensed under the **MIT License** (SPDX: `MIT`). See [`LICENSE`](LICENSE).
