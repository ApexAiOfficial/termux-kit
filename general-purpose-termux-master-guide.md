# General Purpose Termux Kit Master Guide

This is the plain-English master guide for the General Purpose Termux Kit. It starts from first principles and builds toward confident operation.

## 1. The simple idea

Your Android device can run Termux. Termux gives you a terminal and a Linux-like package environment. This kit organizes that environment into a practical foundation: tools, services, examples, helper scripts, logs, state, and backups.

Technical wording: the kit bootstraps a Termux userland with component-aware package installation, runit service definitions, local endpoint checks, helper scripts, state JSON, and a Termux:Boot hook.

## 2. What Termux can and cannot do

Termux can run shells, compilers, scripts, local web servers, SSH, Python, Node, and Go.

Termux cannot override Android power management. Android can kill Termux, freeze background work, change networks, or restrict startup. Termux is not a VPS and there is no uptime guarantee.

## 3. Safety and authorized use

Use this kit for your own device, your own local services, your own lab, or a system you have permission to manage. Do not use it for credential theft, evasion, spam, abuse, or unauthorized probing.

If you use network discovery or endpoint checks, keep them authorized and local unless you have explicit permission.

## 4. Backup storage model

Backups now default to **Termux app-private storage**, outside both `$HOME` and `$PREFIX`:

```bash
$(dirname "$HOME")/general-purpose-termux-backups
```

The backup helper refuses a `BACKUP_DIR` placed inside `$HOME` or `$PREFIX`, so prior archives cannot recursively enter later archives. Known SSH key material and `.env` files are excluded and the finished archive is inspected before success is reported.

Shared Android storage is **not** the default. If you intentionally need a copy under `/sdcard`, first grant storage access with `termux-setup-storage`, then opt in explicitly:

```bash
EXPORT_TO_SHARED=1 ~/scripts/general-backup.sh
```

The shared copy defaults to `/sdcard/TermuxBackups`. Treat any shared-storage archive as sensitive: Android shared storage does not provide the same app-private isolation as Termux internal storage.

## 5. Package updates

The bootstrap runs package update and package installation. A required package failure is fatal because services should not be registered without the packages they need.

A `pkg upgrade` failure is a warning. That warning is recorded in state JSON because mirror issues and held packages can happen.

## 6. First command: dry run

Always start with:

```bash
bash general-purpose-termux-bootstrap.sh --dry-run
```

Dry run prints the plan and writes nothing. Invalid values still fail before the plan.

## 7. Default setup

Run:

```bash
bash general-purpose-termux-bootstrap.sh
```

Default setup includes core packages, development stack, SSH, nginx, demo Node API, monitoring helpers, backup helper, managed shell aliases, managed Termux properties, service definitions, boot hook, logs, and state JSON.

## 8. Bootstrap flags

### `--foundation-only`

Installs tools without service setup:

```bash
bash general-purpose-termux-bootstrap.sh --foundation-only
```

It disables SSH, nginx, demo Node API, monitoring helpers, and boot hook service setup.

### `--no-ssh`

```bash
bash general-purpose-termux-bootstrap.sh --no-ssh
```

Skips SSH setup and excludes SSH from monitoring and boot hook behavior.

### `--no-nginx`

```bash
bash general-purpose-termux-bootstrap.sh --no-nginx
```

Skips nginx setup and prevents nginx endpoint checks from being treated as failures.

### `--no-node-api`

```bash
bash general-purpose-termux-bootstrap.sh --no-node-api
```

Skips the demo Node API service only. Node.js remains part of the development stack.

### `--no-monitoring`

```bash
bash general-purpose-termux-bootstrap.sh --no-monitoring
```

Skips helper script generation. The final summary and shell aliases should not point to missing helper scripts.

### `--dry-run`

```bash
bash general-purpose-termux-bootstrap.sh --dry-run
```

Shows the plan and writes nothing.

### `--help`

```bash
bash general-purpose-termux-bootstrap.sh --help
```

Shows flags, variables, and rollback limitations.

## 9. Environment variables

Use environment variables before the command.

| Variable | Default | Purpose |
|---|---:|---|
| `SSH_PORT` | `8022` | SSH service port. |
| `NGINX_PORT` | `8080` | nginx local HTTP port. |
| `NODE_API_PORT` | `3000` | demo Node API local HTTP port. |
| `HTTP_TIMEOUT` | `8` | HTTP check timeout in seconds. |

Examples:

```bash
SSH_PORT=8023 bash general-purpose-termux-bootstrap.sh
NGINX_PORT=8181 bash general-purpose-termux-bootstrap.sh
NODE_API_PORT=9090 bash general-purpose-termux-bootstrap.sh
HTTP_TIMEOUT=12 bash general-purpose-termux-bootstrap.sh
```

## 10. Port validation

Ports must be integers from 1024 through 65535. The kit avoids privileged ports because Termux runs as an Android app user.

Bad:

```bash
SSH_PORT=22 bash general-purpose-termux-bootstrap.sh --dry-run
```

Good:

```bash
SSH_PORT=8022 bash general-purpose-termux-bootstrap.sh --dry-run
```

## 11. What the bootstrap creates

Depending on flags, it creates:

- `~/bootstrap-logs/`
- `~/.termux-kit/general-purpose-termux-state.json`
- `~/termux-bootstrap-backups/`
- `~/scripts/`
- `~/.termux/boot/general-purpose-termux-start.sh`
- managed `.bashrc` block
- managed `.termux/termux.properties` block
- service directories under `$PREFIX/var/service`
- SSH, nginx, and Node API runtime files when enabled

## 12. What the bootstrap does not create

It does not create account automation, credential collection, restore scripts, public hosting guarantees, or service-level promises. It does not remove packages during rollback.

## 13. State JSON

The state file records completed sections, ports, enabled flags, warnings, and dry-run status.

Read it:

```bash
python -m json.tool ~/.termux-kit/general-purpose-termux-state.json
```

Dry run does not write state JSON.

## 14. Logs

Bootstrap logs live under:

```bash
~/bootstrap-logs
```

View recent logs:

```bash
tail -n 100 ~/bootstrap-logs/*
```

## 15. SSH

SSH lets another device connect to your Termux shell when the service is enabled. The generated `sshd_config` listens on the configured SSH port beyond loopback, so devices on a reachable network can attempt to connect. Use it only on networks you trust and do not expose the port to the public internet without a separate hardening plan.

Check it:

```bash
sv status "$PREFIX/var/service/sshd"
ss -lntu
```

### Prefer key-based authentication

The bootstrap checks `~/.ssh/authorized_keys`. If that file contains a non-comment key, the generated configuration sets `PasswordAuthentication no`. A simple setup is:

```bash
mkdir -p ~/.ssh
chmod 700 ~/.ssh
# append your public key (never a private key) to ~/.ssh/authorized_keys
chmod 600 ~/.ssh/authorized_keys
```

Rerun the bootstrap after adding the key so the stronger authentication branch is written.

If no usable authorized key exists, the bootstrap leaves password authentication enabled. Termux OpenSSH password authentication requires a password configured with `passwd`. If you intentionally use that branch, set a strong unique password and keep SSH limited to trusted networks.

## 16. nginx

nginx serves a minimal local static page.

Default check:

```bash
curl --max-time 8 http://127.0.0.1:8080/
```

Custom port check:

```bash
curl --max-time 8 http://127.0.0.1:8181/
```

## 17. Node API

The demo Node API provides `/` and `/health`.

Default check:

```bash
curl --max-time 8 http://127.0.0.1:3000/health
```

If npm setup fails, the service should not be registered.

## 18. Examples

The examples are intentionally small so a beginner can understand them.

- `examples/nginx-site/index.html` is the nginx static page example.
- `examples/node-api/index.js` and `examples/node-api/package.json` are the Node API example.
- `examples/python-venv/hello.py` and `examples/python-venv/requirements.txt` are the Python venv example.
- `examples/go-server/main.go` is the Go server example.

Run the Python example:

```bash
cd examples/python-venv
python hello.py
```

Build the Go example:

```bash
cd examples/go-server
go build -o go-server main.go
PORT=3000 ./go-server
```

Check the Go example:

```bash
curl --max-time 8 http://127.0.0.1:3000/health
```

## 19. Helper scripts

### `general-status.sh`

Shows managed service status, listening ports, disk usage, and memory.

```bash
~/scripts/general-status.sh
```

### `general-smoke-test.sh`

Checks tools, detected services, and expected endpoints.

```bash
~/scripts/general-smoke-test.sh
```

### `general-resource-check.sh`

Checks disk and memory pressure.

```bash
~/scripts/general-resource-check.sh
```

It uses notifications only when thresholds are exceeded and the command is available.

### `general-endpoint-check.sh`

Checks nginx and Node API endpoints when expected.

```bash
~/scripts/general-endpoint-check.sh
```

Force only nginx:

```bash
CHECK_NGINX=yes CHECK_NODE_API=no ~/scripts/general-endpoint-check.sh
```

### `general-backup.sh`

Creates a timestamped archive:

```bash
~/scripts/general-backup.sh
```

Default destination is app-private storage outside `$HOME` and `$PREFIX`. To create an explicit shared-storage copy, run:

```bash
EXPORT_TO_SHARED=1 ~/scripts/general-backup.sh
```

Restore is manual. Inspect archives before copying anything back, and treat shared-storage copies as sensitive.

## 20. Component-aware behavior

Disabled components should not be reported as failed.

Examples:

```bash
bash general-purpose-termux-bootstrap.sh --no-nginx
bash general-purpose-termux-bootstrap.sh --no-node-api
bash general-purpose-termux-bootstrap.sh --no-monitoring
```

## 21. Boot hook

When services are enabled, the bootstrap can create a Termux:Boot hook. It includes a short delay, service availability guard, enabled services only, and guarded wake-lock behavior.

This helps after reboot. It does not guarantee uptime.

## 22. Rollback limitations

Rollback is file-level only. The bootstrap backs up files before replacing them and attempts to restore them on error or interrupt.

Rollback does not uninstall packages, remove service directories, stop services, undo Android permissions, or reverse every external side effect.

Use dry run before important changes.

## 23. What to do after installation

Run:

```bash
~/scripts/general-status.sh
~/scripts/general-smoke-test.sh
~/scripts/general-resource-check.sh
~/scripts/general-endpoint-check.sh
```

Make a backup:

```bash
~/scripts/general-backup.sh
```

If something fails, use the troubleshooting guide by symptom.
