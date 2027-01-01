#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

SERVICE_ROOT="${SERVICE_ROOT:-${PREFIX:-/data/data/com.termux/files/usr}/var/service}"
MANAGED_SERVICES_DEFAULT="${MANAGED_SERVICES_DEFAULT:-sshd nginx node-api}"
MANAGED_SERVICES="${MANAGED_SERVICES:-$MANAGED_SERVICES_DEFAULT}"

usage() {
  cat <<'USAGE'
general-status.sh

Shows the state of the kit's services, listening ports, disk space and memory.
It changes nothing.

Environment variables:
  MANAGED_SERVICES   Services to show, separated by spaces.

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

print_section() {
  printf '\n== %s ==\n' "$1"
}

has_command() {
  command -v "$1" >/dev/null 2>&1
}

load_services() {
  SERVICES=()
  local item
  while IFS= read -r item; do
    [[ -n "$item" ]] || continue
    SERVICES+=("$item")
  done < <(printf '%s\n' "$MANAGED_SERVICES" | tr '[:space:]' '\n')
}

print_service_status() {
  print_section "Managed service status"

  local -a SERVICES=()
  load_services

  if [[ "${#SERVICES[@]}" -eq 0 ]]; then
    printf '[INFO] No managed services configured for this check.\n'
    return 0
  fi

  local found=0
  local svc
  for svc in "${SERVICES[@]}"; do
    if [[ -d "${SERVICE_ROOT}/${svc}" ]]; then
      found=1
      if has_command sv; then
        if sv status "${SERVICE_ROOT}/${svc}"; then
          :
        else
          printf '[WARN] sv status returned nonzero for %s\n' "$svc"
        fi
      else
        printf '[WARN] sv command not available; cannot inspect %s\n' "$svc"
      fi
    fi
  done

  if [[ "$found" -eq 0 ]]; then
    printf '[INFO] No managed service directories found under %s.\n' "$SERVICE_ROOT"
  fi
}

print_ports() {
  print_section "Listening ports"

  if has_command ss; then
    ss -lntu || printf '[WARN] ss command returned nonzero.\n'
  elif has_command netstat; then
    netstat -lntu || printf '[WARN] netstat command returned nonzero.\n'
  else
    printf '[WARN] Neither ss nor netstat is available.\n'
  fi
}

print_disk() {
  print_section "Disk usage"

  if has_command df; then
    df -h "${HOME:-.}" || df -h || printf '[WARN] df command returned nonzero.\n'
  else
    printf '[WARN] df command not available.\n'
  fi
}

print_memory() {
  print_section "Memory snapshot"

  if has_command free; then
    free -h || printf '[WARN] free command returned nonzero.\n'
  elif [[ -r /proc/meminfo ]]; then
    head -n 8 /proc/meminfo || printf '[WARN] Could not read /proc/meminfo.\n'
  else
    printf '[WARN] No memory information source available.\n'
  fi
}

printf '[INFO] General Purpose Termux status check\n'
print_service_status
print_ports
print_disk
print_memory
printf '\n[PASS] Status check completed.\n'
