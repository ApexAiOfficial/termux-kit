# Changelog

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
