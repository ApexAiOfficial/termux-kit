# General Purpose Termux Kit v3.0.0 Release Notes

These notes describe v3.0.0. For v3.0.3 (checking that SSH is really off), v3.0.2 (turning SSH off, restarts after a config change) and v3.0.1 (Go package name, npm, service start, opt-in key-only SSH, fail-closed backups, Fastify 5), see `CHANGELOG.md`.

Release date: 2026-05-20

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

Legacy pre-release validation material is internal historical evidence and does not attest to these final public bytes. The published GitHub Release notes are the authoritative record of the final tag/commit, reproducible checks run against that candidate, checksum results, and the physical Android/Termux live tests that were not performed.

Do not claim live validation unless it was actually executed.

## Checksum verification

From the kit directory, run:

```bash
cd termux-kit
sha256sum -c CHECKSUMS.sha256
```

All listed files should report `OK`.
