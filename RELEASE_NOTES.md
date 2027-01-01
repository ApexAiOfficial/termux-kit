# General Purpose Termux Kit v3.0.4 Release Notes

Release date: 2027-01-01

## What changed in v3.0.4

- A broken-off backup can no longer be taken for a finished one.
- The helper scripts have `--help` and refuse unknown options.
- The smoke test and the endpoint check no longer report a failure for a service that you turned off.
- The examples in the guide start from the right folder and use a free port.

To update, run `git pull` in `~/termux-kit` and then the bootstrap again with your usual options. `CHANGELOG.md` has the full list and the earlier versions.

## What this kit is for

The General Purpose Termux Kit is for building a practical Android Termux foundation for learning, local development, safe diagnostics, local services, and repeatable helper workflows.

It is separate from the Telegram Bot Termux Kit and does not provide Telegram bot setup instructions.

## Included major components

- bootstrap
- helper scripts
- examples
- README
- master guide
- quick reference
- troubleshooting guide
- checksums

## Security and safety notes

Use networking tools only on systems and networks you own or have explicit permission to manage.

Metasploit is not included.

Termux is not a VPS. Android can pause or kill background apps. Termux:Boot and wake locks can help in some situations, but they do not provide an uptime guarantee.

Backups are provided for safety, but restore is manual. Review archives and files carefully before restoring anything.

## Validation scope

The published GitHub Release notes are the authoritative record of the final tag/commit, reproducible checks run against that candidate, checksum results, and the physical Android/Termux live tests that were not performed.

Do not claim live validation unless it was actually executed.

## Checksum verification

```bash
cd ~/termux-kit
sha256sum -c CHECKSUMS.sha256
```

All listed files should report `OK`.
