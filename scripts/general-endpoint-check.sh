#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

HTTP_TIMEOUT="${HTTP_TIMEOUT:-8}"
NGINX_PORT="${NGINX_PORT:-8080}"
NODE_API_PORT="${NODE_API_PORT:-3000}"
CHECK_NGINX="${CHECK_NGINX:-auto}"
CHECK_NODE_API="${CHECK_NODE_API:-auto}"
SERVICE_ROOT="${SERVICE_ROOT:-${PREFIX:-/data/data/com.termux/files/usr}/var/service}"

usage() {
  cat <<'USAGE'
general-endpoint-check.sh

Checks that the local nginx page and the demo Node API answer.

Environment variables:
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
checks=0

# A "down" file means the service was switched off on purpose, for example with
# sv-disable.
service_expected() {
  [[ -d "${SERVICE_ROOT}/$1" && ! -e "${SERVICE_ROOT}/$1/down" ]]
}

is_enabled() {
  local component="$1"
  local mode="$2"

  case "$mode" in
    yes|true|1) return 0 ;;
    no|false|0) return 1 ;;
    auto)
      case "$component" in
        nginx) service_expected "nginx" ;;
        node-api) service_expected "node-api" ;;
        *) return 1 ;;
      esac
      ;;
    *)
      printf '[WARN] Unknown check mode for %s: %s\n' "$component" "$mode"
      return 1
      ;;
  esac
}

check_url() {
  local label="$1"
  local url="$2"
  checks=$((checks + 1))

  if curl -fsS --max-time "$HTTP_TIMEOUT" "$url" >/dev/null; then
    printf '[PASS] %s endpoint reachable: %s\n' "$label" "$url"
  else
    printf '[FAIL] %s endpoint not reachable: %s\n' "$label" "$url"
    failures=$((failures + 1))
  fi
}

if is_enabled "nginx" "$CHECK_NGINX"; then
  check_url "nginx" "http://127.0.0.1:${NGINX_PORT}/"
fi

if is_enabled "node-api" "$CHECK_NODE_API"; then
  check_url "node-api" "http://127.0.0.1:${NODE_API_PORT}/health"
fi

if [[ "$checks" -eq 0 ]]; then
  printf '[INFO] No HTTP endpoints are enabled or detected for this check.\n'
  exit 0
fi

if [[ "$failures" -eq 0 ]]; then
  printf '[PASS] Endpoint checks passed.\n'
else
  printf '[FAIL] Endpoint check failures: %s\n' "$failures"
  exit 1
fi
