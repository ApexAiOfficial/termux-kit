#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'
umask 077

BACKUP_PREFIX="${BACKUP_PREFIX:-general-purpose-termux}"
TERMUX_HOME="${TERMUX_HOME:-${HOME:-}}"
TERMUX_PREFIX="${TERMUX_PREFIX:-${PREFIX:-/data/data/com.termux/files/usr}}"
BACKUP_DIR="${BACKUP_DIR:-$(dirname "$TERMUX_HOME")/general-purpose-termux-backups}"
EXPORT_TO_SHARED="${EXPORT_TO_SHARED:-0}"
SHARED_BACKUP_DIR="${SHARED_BACKUP_DIR:-/sdcard/TermuxBackups}"

usage() {
  cat <<'USAGE'
general-backup.sh

Creates a timestamped archive of your Termux home folder and the installed
packages. SSH keys and .env files are left out. Restore is manual.
A file that ends in .partial is a backup that was broken off. Delete it.

Environment variables:
  BACKUP_DIR          Where the archive goes. The default is the folder
                      general-purpose-termux-backups next to your home folder.
  EXPORT_TO_SHARED    1 makes a second copy in shared storage. Default: 0.
  SHARED_BACKUP_DIR   Where that copy goes. Default: /sdcard/TermuxBackups.

Options:
  --help   Show this help.
USAGE
}

case "${1:-}" in
  "") ;;
  --help|-h)
    usage
    exit 0
    ;;
  *)
    printf '[FAIL] Unknown option: %s\n\n' "$1" >&2
    usage >&2
    exit 2
    ;;
esac

die() {
  printf '[FAIL] %s\n' "$*" >&2
  exit 1
}

human_size() {
  if command -v du >/dev/null 2>&1; then
    du -h "$1" | awk '{print $1}'
  else
    wc -c < "$1"
  fi
}

canonical_path() {
  local py
  py="$(command -v python3 || command -v python)" || die "python3 or python is required for path validation."
  "$py" - "$1" <<'PY_INNER'
import os, sys
print(os.path.realpath(os.path.abspath(os.path.expanduser(sys.argv[1]))))
PY_INNER
}

path_is_within() {
  local child parent
  child="$(canonical_path "$1")"
  parent="$(canonical_path "$2")"
  [[ "$child" == "$parent" || "$child" == "$parent"/* ]]
}

# Prints every archive member that must never be in a backup (.ssh, SSH host
# keys, .env files). Returns nonzero if the archive can't be listed, so a
# failed listing is never mistaken for a clean archive.
forbidden_archive_members() {
  local archive="$1"
  local home_base prefix_base listing
  home_base="$(basename "$TERMUX_HOME")"
  prefix_base="$(basename "$TERMUX_PREFIX")"
  listing="$(tar -tzf "$archive")" || return 1
  printf '%s\n' "$listing" | awk -v home="$home_base" -v prefix="$prefix_base" '
    $0 ~ "^" home "/\\.ssh(/|$)" || $0 ~ "^" prefix "/etc/ssh(/|$)" || $0 ~ "(^|/)\\.env$" { print "  " $0 }
  '
}

[[ -n "$TERMUX_HOME" ]] || die "HOME is not set; cannot locate Termux home."
[[ -d "$TERMUX_HOME" ]] || die "Termux home does not exist: $TERMUX_HOME"
[[ -d "$TERMUX_PREFIX" ]] || die "Termux prefix does not exist: $TERMUX_PREFIX"
[[ "$EXPORT_TO_SHARED" == "0" || "$EXPORT_TO_SHARED" == "1" ]] || die "EXPORT_TO_SHARED must be 0 or 1."

if path_is_within "$BACKUP_DIR" "$TERMUX_HOME" || path_is_within "$BACKUP_DIR" "$TERMUX_PREFIX"; then
  die "BACKUP_DIR must be outside TERMUX_HOME and TERMUX_PREFIX to prevent recursive/self-inclusive backups: $BACKUP_DIR"
fi

mkdir -p "$BACKUP_DIR"
[[ -w "$BACKUP_DIR" ]] || die "Backup directory is not writable: $BACKUP_DIR"

timestamp="$(date +%Y%m%d-%H%M%S)"
backup_file="${BACKUP_DIR}/${BACKUP_PREFIX}-${timestamp}.tar.gz"
home_base="$(basename "$TERMUX_HOME")"
prefix_base="$(basename "$TERMUX_PREFIX")"

# An archive gets its real name only when it is complete and checked.
partial_file="${backup_file}.partial"
shared_partial=""
trap 'rm -f "$partial_file" ${shared_partial:+"$shared_partial"}' EXIT

printf '[INFO] Creating private backup: %s\n' "$backup_file"
printf '[WARN] Restore is manual and documented in the General Purpose Termux guide/troubleshooting material.\n'

if ! tar \
  --exclude="${home_base}/storage" \
  --exclude="${home_base}/.cache" \
  --exclude="${home_base}/.ssh" \
  --exclude="${home_base}/.ssh/*" \
  --exclude="${home_base}/.env" \
  --exclude="${home_base}/*/.env" \
  --exclude="${home_base}/*/*/.env" \
  --exclude="${home_base}/*/*/*/.env" \
  --exclude="${prefix_base}/tmp" \
  --exclude="${prefix_base}/etc/ssh" \
  --exclude="${prefix_base}/etc/ssh/*" \
  --exclude="${prefix_base}/.env" \
  --exclude="${prefix_base}/*/.env" \
  -czf "$partial_file" \
  -C "$(dirname "$TERMUX_HOME")" "$home_base" \
  -C "$(dirname "$TERMUX_PREFIX")" "$prefix_base"; then
  die "tar failed while creating the backup, so the partial archive was deleted. Run it again; if it keeps failing, stop the running services first (sv down <name>)."
fi

# Fail closed: if the archive can't be read back, it is deleted, not trusted.
if ! offending="$(forbidden_archive_members "$partial_file")"; then
  die "Could not read back the new archive to check it, so it was deleted: $backup_file"
fi
if [[ -n "$offending" ]]; then
  printf '[FAIL] Offending archive members:\n%s\n' "$offending" >&2
  die "Backup archive contained forbidden sensitive material (.ssh, SSH host keys, or .env). Deleted unsafe archive."
fi
mv "$partial_file" "$backup_file"

printf '[PASS] Private backup created: %s\n' "$backup_file"
printf '[INFO] Backup size: %s\n' "$(human_size "$backup_file")"

if [[ "$EXPORT_TO_SHARED" == "1" ]]; then
  if path_is_within "$SHARED_BACKUP_DIR" "$TERMUX_HOME" || path_is_within "$SHARED_BACKUP_DIR" "$TERMUX_PREFIX"; then
    die "SHARED_BACKUP_DIR must be outside TERMUX_HOME and TERMUX_PREFIX: $SHARED_BACKUP_DIR"
  fi
  mkdir -p "$SHARED_BACKUP_DIR" || die "Could not create shared export directory. Run termux-setup-storage if exporting under /sdcard: $SHARED_BACKUP_DIR"
  [[ -w "$SHARED_BACKUP_DIR" ]] || die "Shared export directory is not writable: $SHARED_BACKUP_DIR"
  shared_file="${SHARED_BACKUP_DIR}/$(basename "$backup_file")"
  printf '[WARN] Explicit shared-storage export requested. Android shared storage does not provide the same app-private isolation as Termux internal storage.\n'
  printf '[WARN] Treat the exported archive as sensitive even though known SSH/.env material is excluded and verified.\n'
  shared_partial="${shared_file}.partial"
  cp -- "$backup_file" "$shared_partial"
  mv -- "$shared_partial" "$shared_file"
  printf '[PASS] Shared export created: %s\n' "$shared_file"
fi
