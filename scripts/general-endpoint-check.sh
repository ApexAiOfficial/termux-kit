#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

HTTP_TIMEOUT="${HTTP_TIMEOUT:-8}"
NGINX_PORT="${NGINX_PORT:-8080}"
NODE_API_PORT="${NODE_API_PORT:-3000}"
CHECK_NGINX="${CHECK_NGINX:-auto}"
CHECK_NODE_API="${CHECK_NODE_API:-auto}"
SERVICE_ROOT="${SERVICE_ROOT:-${PREFIX:-/data/data/com.termux/files/usr}/var/service}"

failures=0
checks=0

has_service_dir() {
  [[ -d "${SERVICE_ROOT}/$1" ]]
}

is_enabled() {
  local component="$1"
  local mode="$2"

  case "$mode" in
    yes|true|1) return 0 ;;
    no|false|0) return 1 ;;
    auto)
      case "$component" in
        nginx) has_service_dir "nginx" ;;
        node-api) has_service_dir "node-api" ;;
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
