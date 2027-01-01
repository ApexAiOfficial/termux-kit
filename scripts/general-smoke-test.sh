#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

HTTP_TIMEOUT="${HTTP_TIMEOUT:-8}"
NGINX_PORT="${NGINX_PORT:-8080}"
NODE_API_PORT="${NODE_API_PORT:-3000}"
SERVICE_ROOT="${SERVICE_ROOT:-${PREFIX:-/data/data/com.termux/files/usr}/var/service}"
REQUIRED_TOOLS_DEFAULT="${REQUIRED_TOOLS_DEFAULT:-bash curl git python node go tar gzip}"
REQUIRED_TOOLS="${REQUIRED_TOOLS:-$REQUIRED_TOOLS_DEFAULT}"
CHECK_NGINX="${CHECK_NGINX:-auto}"
CHECK_NODE_API="${CHECK_NODE_API:-auto}"

usage() {
  cat <<'USAGE'
general-smoke-test.sh

Checks that the tools are installed, the services run and the local endpoints
answer. A service that is switched off is skipped.

Environment variables:
  REQUIRED_TOOLS     Commands that must exist, separated by spaces.
  CHECK_NGINX        yes, no or auto (check only if the service is set up and
                     not switched off).
  CHECK_NODE_API     yes, no or auto.
  NGINX_PORT, NODE_API_PORT, HTTP_TIMEOUT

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

failures=0

pass() { printf '[PASS] %s\n' "$1"; }
fail() { printf '[FAIL] %s\n' "$1"; failures=$((failures + 1)); }
info() { printf '[INFO] %s\n' "$1"; }
warn() { printf '[WARN] %s\n' "$1"; }

load_required_tools() {
  TOOLS=()
  local item
  while IFS= read -r item; do
    [[ -n "$item" ]] || continue
    TOOLS+=("$item")
  done < <(printf '%s\n' "$REQUIRED_TOOLS" | tr '[:space:]' '\n')
}

has_command() {
  command -v "$1" >/dev/null 2>&1
}

has_service_dir() {
  [[ -d "${SERVICE_ROOT}/$1" ]]
}

# A "down" file means the service was switched off on purpose, for example with
# the bootstrap's --no-ssh or with sv-disable.
service_expected() {
  local svc="$1"
  has_service_dir "$svc" && [[ ! -e "${SERVICE_ROOT}/${svc}/down" ]]
}

check_tools() {
  local -a TOOLS=()
  load_required_tools

  if [[ "${#TOOLS[@]}" -eq 0 ]]; then
    warn "no required tools configured for smoke test"
    return 0
  fi

  local tool
  for tool in "${TOOLS[@]}"; do
    if has_command "$tool"; then
      pass "tool available: $tool"
    else
      fail "required tool missing: $tool"
    fi
  done
}

check_service() {
  local svc="$1"
  if ! service_expected "$svc"; then
    info "service not set up or switched off, skipping: $svc"
    return 0
  fi

  if ! has_command sv; then
    fail "sv command missing while service directory exists for $svc"
    return 0
  fi

  if sv status "${SERVICE_ROOT}/${svc}" | grep -q '^run:'; then
    pass "service running: $svc"
  else
    fail "service not running: $svc"
  fi
}

check_url() {
  local label="$1"
  local url="$2"
  if curl -fsS --max-time "$HTTP_TIMEOUT" "$url" >/dev/null; then
    pass "$label endpoint reachable"
  else
    fail "$label endpoint failed: $url"
  fi
}

check_endpoint_if_expected() {
  local component="$1"
  local mode="$2"
  local url="$3"

  case "$mode" in
    yes|true|1)
      check_url "$component" "$url"
      ;;
    no|false|0)
      info "$component endpoint disabled by configuration; skipping"
      ;;
    auto)
      if service_expected "$component"; then
        check_url "$component" "$url"
      else
        info "$component endpoint not enabled/detected; skipping"
      fi
      ;;
    *)
      warn "unknown endpoint mode for $component: $mode; skipping"
      ;;
  esac
}

printf '[INFO] General Purpose Termux smoke test\n'
check_tools
check_service "sshd"
check_service "nginx"
check_service "node-api"
check_endpoint_if_expected "nginx" "$CHECK_NGINX" "http://127.0.0.1:${NGINX_PORT}/"
check_endpoint_if_expected "node-api" "$CHECK_NODE_API" "http://127.0.0.1:${NODE_API_PORT}/health"

if [[ "$failures" -eq 0 ]]; then
  printf '[PASS] General Purpose Termux smoke test passed.\n'
else
  printf '[FAIL] Smoke test failures: %s\n' "$failures"
  exit 1
fi
