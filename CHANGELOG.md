# Changelog

## General Purpose Termux Kit v3.0.4 — 2027-01-01

To update: `cd ~/termux-kit`, `git pull`, then run the bootstrap again with your usual options. It writes the scripts in `~/scripts` again.

### Fixed

- A backup that was broken off kept the normal name of a finished one. The archive, and its copy in shared storage, now end in `.partial` until they are complete.
- The five helper scripts ignored every option, so `general-backup.sh --help` made a real backup. They now show help with `--help` and refuse an unknown option.
- After `--no-ssh` the smoke test reported SSH as a failure, because the service folder is still there. It now skips a service that is switched off, and so does the endpoint check. That includes nginx and the demo Node API after `sv-disable`. To check one of them anyway, put `CHECK_NGINX=yes` or `CHECK_NODE_API=yes` before the command.

### Docs

- The examples in the guide start from the right folder, use a port that the demo Node API doesn't already use, and now include the virtual environment, the Node example and the nginx example.
- New: how to update the kit, where each service keeps its log, and that a run without your custom ports goes back to the default ports.
- Troubleshooting said to install a missing tool under its own name. For `go` the package is `golang`, for `node` it is `nodejs`.
- The release notes are for this version.

### Not tested

No Android device run, and the Go example was not compiled for this release. Checks were `bash -n`, each helper script before and after its fix (the copy in `scripts/` and the one the bootstrap writes), a comparison of the two copies, and the Node and Python examples on Linux.

## General Purpose Termux Kit v3.0.3 — 2026-12-23

### Fixed

- `--no-ssh` could say SSH was off while runit was about to start it again (for example when sshd had just crashed). It now always sends the stop command, and only says "off" when runit confirms it. If an `sshd` is running that the service doesn't control, the run says so.
- If a run failed after it had restarted a service, the old files were put back but the service kept running with the new settings. It's now restarted with the old files.
- The SSH setup names the one file it takes keys from, `~/.ssh/authorized_keys`. Before, sshd also accepted keys from its second default file, `~/.ssh/authorized_keys2`.

### Not tested

No Android device run. Checks were `bash -n`, shellcheck (no new findings), and the service functions against the real runit tools (`sv`, `runsv`) on Linux.

## General Purpose Termux Kit v3.0.2 — 2026-12-23

### Fixed

- `--no-ssh` turns SSH off. Before, it only skipped the SSH setup, so a service from an earlier `--with-ssh` run kept running and came back after a restart. A run without the flag leaves such a service on and now says so.
- Running the bootstrap again restarts services that are already running. `sv up` leaves a running service alone, so a new port or config was written but not used, and the check on the new port failed.
- The docs said only your key gets in over SSH. It's every key in `~/.ssh/authorized_keys`, so check that file.

### Not tested

No Android device run. Checks were `bash -n`, `dash -n` on the boot hook, shellcheck (no new findings), and the service functions against a stand-in for `sv`.

## General Purpose Termux Kit v3.0.1 — 2026-12-17

### Fixed

- Go installs again. The dev-stack line asked for `go`, but Termux's package is `golang` (the command is still `go`). One unknown name makes `pkg install` reject the whole line, so none of the dev tools installed.
- npm is installed explicitly. Termux's Node.js packages stopped bundling npm, so the demo Node API's `npm install` had nothing to run. If you already have `nodejs-lts`, it's kept instead of being swapped for `nodejs` (the two conflict).
- Services start on a fresh install. The termux-services daemon only starts with a new Termux session, so the first run failed at `sv up` and rolled back. The bootstrap now starts the daemon the same way Termux's own profile script does. If it still isn't running, the services are enabled, their live checks are skipped with a warning, and the summary says to open a new session.
- New service directories get a `down` file while their run scripts are written, so a running daemon can't start a half-written service.
- The Termux:Boot hook starts the termux-services daemon before its services. Termux:Boot doesn't run the login profile, so the old hook's `sv up` calls had no daemon to talk to.
- The SSH port check connects with bash's `/dev/tcp` instead of parsing `ss` output.
- Backups fail closed. The sensitive-file check piped `tar -tzf` into `awk`, and a failed listing read as a clean archive. Now an archive that can't be read back, or that tar failed to write, is deleted and the helper exits with an error. Same fix in `scripts/general-backup.sh` and the generated copy.

### Changed

- SSH is opt-in: add `--with-ssh`. It's key login only (`PasswordAuthentication no`, `KbdInteractiveAuthentication no`), and the run stops before changing anything if `~/.ssh/authorized_keys` has no key. `--no-ssh` still works and is now the default. `--with-ssh` can't be combined with `--foundation-only`.
- The demo Node API and `examples/node-api` use Fastify 5 (`^5.12.10`); Fastify 4's long-term support ended on 2025-06-30. Checked locally on Node 22; Termux ships Node 24 (`nodejs-lts`) and 26 (`nodejs`).
- The README leads with the dry run and `--foundation-only`, has an SSH section, and links the Telegram bot kit.
- The state file's version comes from the script's `KIT_VERSION`.
- Removed the 42 `# AICR:` review comments from the bootstrap. The boilerplate ones are gone; the useful ones are now plain comments.
- The guide, quick reference and troubleshooting cover all of the above.

### Not tested

No Android device run was possible for this release. Checks were `bash -n`, `dash -n` on the boot hook, shellcheck (no new findings), Termux's upstream package recipes, a logic harness for the service start paths, the backup helper against failing and forbidden-file cases, and the Node example on Fastify 5.

## General Purpose Termux Kit v3.0.0 — 2026-05-20

### Summary

This release finalizes the General Purpose Termux Kit as a standalone Termux foundation package for practical Android-based Linux-style work.

The kit is separate from the Telegram Bot Termux Kit. It is not a Telegram bot deployment package.

### Included release contents

- General Purpose Termux bootstrap.
- General helper scripts.
- nginx static-site example.
- Node API example.
- Python virtual environment example.
- Go server example.
- General Purpose README.
- General Purpose master guide.
- General Purpose quick reference.
- General Purpose troubleshooting guide.
- Kit-local checksum file.

### Android and Termux caveat

Termux is not a VPS. Android may pause or kill background apps. Termux:Boot and wake locks can help in some situations, but they do not create an uptime guarantee.

### Release boundary

This release does not include metasploit and does not claim live physical-device validation. Final-byte static/semantic checks and untested limitations are recorded with the published GitHub release.
