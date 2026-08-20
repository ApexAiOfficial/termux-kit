# General Purpose Termux Kit Troubleshooting

Use the section that matches your symptom.

## 1. Bootstrap fails before writing files

Run:

```bash
bash general-purpose-termux-bootstrap.sh --dry-run
```

If dry run fails, fix the displayed configuration problem before a real run.

## 2. Not running inside Termux

A real install must run inside Termux.

Check:

```bash
echo "$PREFIX"
```

Expected shape:

```bash
/data/data/com.termux/files/usr
```

Dry run can be inspected elsewhere, but real installation should fail outside Termux.

## 3. `pkg update` or `pkg install` failures

Run:

```bash
pkg update
```

Then retry.

Required package install failure should stop dependent service registration. This prevents half-created services.

## 4. `pkg upgrade` warning

A package upgrade warning is recorded in state JSON.

Check:

```bash
python -m json.tool ~/.termux-kit/general-purpose-termux-state.json
```

Temporary mirror issues can cause this.

## 5. Invalid port values

Ports must be 1024 through 65535.

```bash
SSH_PORT=22 bash general-purpose-termux-bootstrap.sh --dry-run
SSH_PORT=8022 bash general-purpose-termux-bootstrap.sh --dry-run
```

## 6. SSH service not starting

```bash
sv status "$PREFIX/var/service/sshd"
ss -lntu
sshd -t -f "$PREFIX/etc/ssh/sshd_config"
```

If `--no-ssh` or `--foundation-only` was used, SSH should be absent or skipped.

## 7. nginx service not starting

```bash
sv status "$PREFIX/var/service/nginx"
nginx -t -c "$PREFIX/etc/nginx/nginx.conf"
curl --max-time 8 http://127.0.0.1:8080/
```

If nginx was disabled, it should be skipped.

## 8. Node API npm install failure

Check logs:

```bash
tail -n 100 ~/bootstrap-logs/*
```

Common causes are network problems, low storage, interrupted install, or registry timeout. The service should not be registered if npm setup fails.

## 9. Node API service not starting

```bash
sv status "$PREFIX/var/service/node-api"
curl --max-time 8 http://127.0.0.1:3000/health
```

If you used a custom port, check that port.

## 10. Endpoint check fails

```bash
~/scripts/general-endpoint-check.sh
CHECK_NGINX=yes CHECK_NODE_API=no ~/scripts/general-endpoint-check.sh
```

Disabled endpoints should be skipped, not failed.

## 11. Smoke test fails

```bash
~/scripts/general-smoke-test.sh
```

Read the first `[FAIL]` line.

If a tool is missing:

```bash
pkg install <tool-name>
```

If a service is not running:

```bash
sv status "$PREFIX/var/service/<service-name>"
```

## 12. Resource warning

```bash
~/scripts/general-resource-check.sh
df -h "$HOME"
free -h
```

Free storage or close apps if needed.

## 13. `termux-notification` unavailable

The resource script should still run. Notifications require the command and the companion Android app. If unavailable, read terminal output.

## 14. Termux:Boot not starting services

```bash
ls -lah ~/.termux/boot
```

Make sure Termux:Boot is installed and allowed by Android startup settings. Battery settings may still interfere.

## 15. Android kills Termux

This is a device power-management problem.

Try disabling battery optimization for Termux, keeping the phone charged, reducing services, using wake locks only when needed, or moving always-on work to a real server.

No Android app setup can guarantee uptime.

## 16. Shared `/sdcard` export unavailable

Normal backups do not require `/sdcard`; they use app-private Termux storage. Only explicit shared export requires Android shared-storage access:

```bash
termux-setup-storage
ls -lah /sdcard
EXPORT_TO_SHARED=1 ~/scripts/general-backup.sh
```

If `/sdcard` is unavailable, the private backup can still succeed; only the explicit shared export fails.

## 17. Backup succeeds but restore is manual

The backup script creates an archive. It does not restore.

Before restoring, inspect the archive, choose specific files, copy carefully, and avoid overwriting a working setup blindly.

## 18. State JSON missing or invalid

Dry run writes no state.

For real runs:

```bash
ls -lah ~/.termux-kit
python -m json.tool ~/.termux-kit/general-purpose-termux-state.json
```

If invalid, check the bootstrap log.

## 19. Re-run and idempotency confusion

The bootstrap uses managed blocks.

Check markers:

```bash
grep -n "GENERAL PURPOSE TERMUX KIT" ~/.bashrc ~/.termux/termux.properties
```

Content outside managed blocks should be preserved.

## 20. Rollback limitations

Rollback is file restore only. It does not uninstall packages, remove service directories, stop services, or undo Android settings.

Use dry run first.

## 21. Safe next step

After fixing a problem, run:

```bash
~/scripts/general-status.sh
~/scripts/general-smoke-test.sh
```
