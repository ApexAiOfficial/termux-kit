# General Purpose Termux Kit

The General Purpose Termux Kit turns a normal Android Termux install into a practical local Linux-style workbench for learning, diagnostics, small personal services, and safe development practice.

This kit is not tied to any chat platform, messaging platform, social platform, bot framework, or account automation workflow. It is general purpose only.

## What this kit is for

Use it to learn and operate shell basics, package updates, SSH access to your own phone, a local nginx static page, a local Node API, Python virtual environments, Go HTTP servers, service status checks, endpoint checks, resource checks, and manual backups.

Use network tools only on systems and networks you own or have clear permission to manage.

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

## Beginner-safe installation flow

Preview first:

```bash
cd termux-kit
bash general-purpose-termux-bootstrap.sh --dry-run
```

Run the default setup:

```bash
bash general-purpose-termux-bootstrap.sh
```

Run tools only:

```bash
bash general-purpose-termux-bootstrap.sh --foundation-only
```

Use custom ports:

```bash
SSH_PORT=8023 NGINX_PORT=8181 NODE_API_PORT=9090 bash general-purpose-termux-bootstrap.sh
```

## Command and script map

| Item | Purpose |
|---|---|
| 🚦 `bash general-purpose-termux-bootstrap.sh --dry-run` | Preview the setup without writing files. |
| 🚀 `bash general-purpose-termux-bootstrap.sh` | Run the default General Purpose setup. |
| 🧱 `bash general-purpose-termux-bootstrap.sh --foundation-only` | Install the foundation without service setup. |
| 🔒 `bash general-purpose-termux-bootstrap.sh --no-ssh` | Skip SSH setup. |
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

Termux is not a VPS. Android can kill Termux or pause background work. Termux:Boot helps services start after reboot. Wake locks help keep work alive but cost battery. No uptime guarantee exists, and this kit does not promise a service-level guarantee.

Use a real server when dependable always-on hosting matters.

## Backup and restore note

`general-backup.sh` creates its archive in Termux app-private storage by default, rejects destinations inside the archived roots, excludes/validates known sensitive material, and supports an explicit `EXPORT_TO_SHARED=1` copy to `/sdcard/TermuxBackups`. Restore is manual and documented in the guide material. There is no automatic restore script in this kit.

## License

Copyright (c) 2026 ApexAiOfficial.

This software is licensed under the **MIT License** (SPDX: `MIT`). See [`LICENSE`](LICENSE).
