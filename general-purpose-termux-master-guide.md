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

The backup helper refuses a `BACKUP_DIR` placed inside `$HOME` or `$PREFIX`, so prior archives cannot recursively enter later archives. Known SSH key material and `.env` files are excluded and the finished archive is inspected before success is reported. If tar fails while writing the archive, or the archive can't be read back for that inspection, it is deleted and the helper exits with an error: an archive that wasn't checked is never kept. The archive gets its real name only when it is complete and checked. A file that ends in `.partial` is a backup that was broken off, for example because Android stopped Termux. Delete it and run the backup again.

Shared Android storage is **not** the default. If you intentionally need a copy under `/sdcard`, first grant storage access with `termux-setup-storage`, then opt in explicitly:

```bash
EXPORT_TO_SHARED=1 ~/scripts/general-backup.sh
```

The shared copy defaults to `/sdcard/TermuxBackups`. Treat any shared-storage archive as sensitive: Android shared storage does not provide the same app-private isolation as Termux internal storage.

## 5. Package updates

The bootstrap runs package update and package installation. A required package failure is fatal because services should not be registered without the packages they need.

A `pkg upgrade` failure is a warning. That warning is recorded in state JSON because mirror issues and held packages can happen.

Package names follow Termux: Go comes from `golang` (the command is still `go`), and `npm` is its own package because Termux's Node.js packages no longer bundle it. Termux's `nodejs` and `nodejs-lts` conflict, so if you already have `nodejs-lts` the bootstrap installs `npm` next to it and leaves it in place. One unknown package name makes `pkg install` reject the whole line, which is why these names matter.

## 6. First command: dry run

Run the bootstrap commands below from the kit folder. If you are somewhere else, go there first:

```bash
cd ~/termux-kit
```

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

Default setup includes core packages, development stack, nginx, demo Node API, monitoring helpers, backup helper, managed shell aliases, managed Termux properties, service definitions, boot hook, logs, and state JSON. SSH is not part of the default; add `--with-ssh` (section 15).

Services run under termux-services (runit). Its daemon normally starts from the login profile when you open a Termux session, so right after `termux-services` is first installed nothing is running yet. The bootstrap starts the daemon the same way that profile does, then starts and checks each service. If the daemon still isn't running, the bootstrap enables the services, skips their live checks with a warning, and lists them in the summary: open a new Termux session (swipe in from the left edge, tap NEW SESSION) and they start on their own. Then run `~/scripts/general-smoke-test.sh`.

## 8. Bootstrap flags

### `--foundation-only`

Installs tools without service setup:

```bash
bash general-purpose-termux-bootstrap.sh --foundation-only
```

It disables SSH, nginx, demo Node API, monitoring helpers, and boot hook service setup.

### `--with-ssh`

```bash
bash general-purpose-termux-bootstrap.sh --with-ssh
```

Also sets up an SSH server, key login only (section 15). It needs your public key in `~/.ssh/authorized_keys` before the run and can't be combined with `--foundation-only`.

### `--no-ssh`

```bash
bash general-purpose-termux-bootstrap.sh --no-ssh
```

Skips SSH and turns off the SSH service if it is already on, so it doesn't come back after a restart. An `sshd` you started by hand, or a connection that is still open, isn't stopped; the run tells you if one is there. Without the flag, SSH isn't set up either, but a service from an earlier `--with-ssh` run stays on and the run says so.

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
| `SSH_PORT` | `8022` | SSH service port (used with `--with-ssh`). |
| `NGINX_PORT` | `8080` | nginx local HTTP port. |
| `NODE_API_PORT` | `3000` | demo Node API local HTTP port. |
| `HTTP_TIMEOUT` | `8` | HTTP check timeout in seconds. |

Examples:

```bash
SSH_PORT=8023 bash general-purpose-termux-bootstrap.sh --with-ssh
NGINX_PORT=8181 bash general-purpose-termux-bootstrap.sh
NODE_API_PORT=9090 bash general-purpose-termux-bootstrap.sh
HTTP_TIMEOUT=12 bash general-purpose-termux-bootstrap.sh
```

Give the same options and ports every time you run the bootstrap. A run without `NGINX_PORT=8181`, for example, puts nginx back on 8080.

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

Each service has its own log in `~/.termux/logs/<service>/current`. The services are `sshd`, `nginx` and `node-api`:

```bash
tail -n 50 ~/.termux/logs/node-api/current
```

## 15. SSH

SSH is off by default. Add `--with-ssh` to set it up. It is key login only: the generated `sshd_config` sets `PasswordAuthentication no` and `KbdInteractiveAuthentication no`, and there is no password fallback.

Put your public key on the phone before the run. On your computer, print it with `cat ~/.ssh/id_ed25519.pub` (make one with `ssh-keygen -t ed25519` if you have none), then on the phone:

```bash
mkdir -p ~/.ssh
chmod 700 ~/.ssh
nano ~/.ssh/authorized_keys   # paste your public key (never a private key), save
chmod 600 ~/.ssh/authorized_keys
bash general-purpose-termux-bootstrap.sh --with-ssh
```

If `~/.ssh/authorized_keys` has no key, the bootstrap stops before it installs or writes anything.

sshd listens on the configured port on all interfaces, so a computer on the same network can reach it; anyone whose key is in `~/.ssh/authorized_keys` can log in, nobody else. Check that file for keys you don't know. Use it on networks you trust and don't expose the port to the public internet. Connect from your computer:

```bash
ssh -p 8022 <phone-wifi-ip>
```

Check it on the phone:

```bash
sv status "$PREFIX/var/service/sshd"
```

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

Run the Python example in its own virtual environment:

```bash
cd ~/termux-kit/examples/python-venv
python -m venv venv
. venv/bin/activate
pip install -r requirements.txt
python hello.py
deactivate
```

Run the Node example. It uses port 3001, because the demo Node API from the default setup already uses 3000:

```bash
cd ~/termux-kit/examples/node-api
npm install
PORT=3001 npm start
```

The server keeps the terminal busy until you press Ctrl+C. Check it from a second Termux session:

```bash
curl --max-time 8 http://127.0.0.1:3001/health
```

Build and run the Go example. Stop the Node example first, or pick another port:

```bash
cd ~/termux-kit/examples/go-server
go build -o go-server main.go
PORT=3001 ./go-server
```

Check it from a second session the same way.

Show the nginx example in place of the kit's page (the next run of the bootstrap writes the kit's page again):

```bash
cp ~/termux-kit/examples/nginx-site/index.html ~/www/general-purpose/index.html
curl --max-time 8 http://127.0.0.1:8080/
```

## 19. Helper scripts

Every helper explains itself with `--help`.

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

When services are enabled, the bootstrap can create a Termux:Boot hook. It includes a short delay, guarded wake-lock behavior, a start of the termux-services daemon, and then the enabled services only. Termux:Boot doesn't run your login profile, so without the daemon start no service could run after a reboot. Install Termux:Boot from the same place as Termux and open it once so Android lets it run at boot.

This helps after reboot. It does not guarantee uptime.

## 22. Rollback limitations

Rollback is file-level only. The bootstrap backs up files before replacing them and attempts to restore them on error or interrupt.

Rollback does not uninstall packages, remove service directories, stop services, undo Android permissions, or reverse every external side effect.

Use dry run before important changes.

## 23. What to do after installation

Run these checks. After `--foundation-only` or `--no-monitoring` there is no `~/scripts` from this run; use the same scripts in `~/termux-kit/scripts` instead.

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
