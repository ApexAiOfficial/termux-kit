# General Purpose Termux Kit Quick Reference

## Bootstrap

Dry run:

```bash
bash general-purpose-termux-bootstrap.sh --dry-run
```

Default setup:

```bash
bash general-purpose-termux-bootstrap.sh
```

Foundation only:

```bash
bash general-purpose-termux-bootstrap.sh --foundation-only
```

Add SSH (key login only; put your public key in `~/.ssh/authorized_keys` first):

```bash
bash general-purpose-termux-bootstrap.sh --with-ssh
```

Disable pieces:

```bash
bash general-purpose-termux-bootstrap.sh --no-nginx
bash general-purpose-termux-bootstrap.sh --no-node-api
bash general-purpose-termux-bootstrap.sh --no-monitoring
```

Custom ports:

```bash
NGINX_PORT=8181 NODE_API_PORT=9090 bash general-purpose-termux-bootstrap.sh
SSH_PORT=8023 bash general-purpose-termux-bootstrap.sh --with-ssh
```

Custom timeout:

```bash
HTTP_TIMEOUT=12 bash general-purpose-termux-bootstrap.sh
```

Help:

```bash
bash general-purpose-termux-bootstrap.sh --help
```

## Status

Services not running right after the first run? Open a new Termux session (swipe in from the left edge, tap NEW SESSION); they start on their own.

```bash
~/scripts/general-status.sh
sv status "$PREFIX/var/service/sshd"
sv status "$PREFIX/var/service/nginx"
sv status "$PREFIX/var/service/node-api"
ss -lntu
```

## Endpoints

```bash
~/scripts/general-endpoint-check.sh
curl --max-time 8 http://127.0.0.1:8080/
curl --max-time 8 http://127.0.0.1:3000/health
```

## Resources

```bash
~/scripts/general-resource-check.sh
df -h "$HOME"
free -h
```

## Smoke test

```bash
~/scripts/general-smoke-test.sh
```

## Backup

```bash
~/scripts/general-backup.sh
ls -lah "$(dirname "$HOME")/general-purpose-termux-backups"
# Explicit shared export only when needed:
EXPORT_TO_SHARED=1 ~/scripts/general-backup.sh
```

## Logs and state

```bash
ls -lah ~/bootstrap-logs
tail -n 100 ~/bootstrap-logs/*
python -m json.tool ~/.termux-kit/general-purpose-termux-state.json
```

## Basic troubleshooting entry points

```bash
bash general-purpose-termux-bootstrap.sh --dry-run
SSH_PORT=22 bash general-purpose-termux-bootstrap.sh --dry-run
ls -lah /sdcard
ls -lah "$PREFIX/var/service"
```

## Android caveat

Termux is not a VPS. Android can kill Termux. Termux:Boot helps after reboot. Wake locks help but cost battery. No uptime guarantee exists.
