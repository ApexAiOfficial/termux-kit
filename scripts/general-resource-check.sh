#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

DISK_WARN_PERCENT="${DISK_WARN_PERCENT:-90}"
MEM_WARN_AVAILABLE_PERCENT="${MEM_WARN_AVAILABLE_PERCENT:-10}"
NOTIFY_TITLE="${NOTIFY_TITLE:-General Termux resource warning}"

usage() {
  cat <<'USAGE'
general-resource-check.sh

Warns when the disk is nearly full or little memory is left. With Termux:API it
also sends a notification.

Environment variables:
  DISK_WARN_PERCENT            Warn above this disk usage. Default: 90.
  MEM_WARN_AVAILABLE_PERCENT   Warn below this free memory. Default: 10.
  NOTIFY_TITLE                 Title of the notification.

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

has_command() {
  command -v "$1" >/dev/null 2>&1
}

notify_warn() {
  local message="$1"
  if has_command termux-notification; then
    termux-notification --title "$NOTIFY_TITLE" --content "$message" >/dev/null 2>&1 || true
  fi
}

check_disk() {
  local target="${HOME:-.}"
  local used

  if ! has_command df; then
    printf '[WARN] df command not available; disk check skipped.\n'
    return 0
  fi

  used="$(df -P "$target" 2>/dev/null | awk 'NR==2 {gsub("%","",$5); print $5}')"
  if [[ -z "$used" || ! "$used" =~ ^[0-9]+$ ]]; then
    printf '[WARN] Could not parse disk usage for %s.\n' "$target"
    return 0
  fi

  if (( used > DISK_WARN_PERCENT )); then
    printf '[WARN] Disk usage is high: %s%% used at %s.\n' "$used" "$target"
    notify_warn "Disk usage is high: ${used}% used."
  else
    printf '[PASS] Disk usage OK: %s%% used at %s.\n' "$used" "$target"
  fi
}

check_memory() {
  local total available percent

  if has_command free; then
    total="$(free -k | awk '/^Mem:/ {print $2}')"
    available="$(free -k | awk '/^Mem:/ {print $7}')"
  elif [[ -r /proc/meminfo ]]; then
    total="$(awk '/^MemTotal:/ {print $2}' /proc/meminfo)"
    available="$(awk '/^MemAvailable:/ {print $2}' /proc/meminfo)"
  else
    printf '[WARN] No memory information source available; memory check skipped.\n'
    return 0
  fi

  if [[ -z "${total:-}" || -z "${available:-}" || "$total" -le 0 ]]; then
    printf '[WARN] Could not parse memory availability.\n'
    return 0
  fi

  percent=$(( available * 100 / total ))
  if (( percent < MEM_WARN_AVAILABLE_PERCENT )); then
    printf '[WARN] Available memory is low: %s%% available.\n' "$percent"
    notify_warn "Available memory is low: ${percent}%."
  else
    printf '[PASS] Memory availability OK: %s%% available.\n' "$percent"
  fi
}

printf '[INFO] General Purpose Termux resource check\n'
check_disk
check_memory
printf '[PASS] Resource check completed.\n'
