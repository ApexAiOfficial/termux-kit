#!/usr/bin/env bash
# General Purpose Termux Kit bootstrap.
# Installs a comprehensive, pragmatic Termux foundation.

set -Eeuo pipefail
IFS=$'\n\t'
umask 077

PROGRAM_NAME="$(basename "$0")"
KIT_VERSION="3.0.4"

SSH_PORT="${SSH_PORT:-8022}"
NGINX_PORT="${NGINX_PORT:-8080}"
NODE_API_PORT="${NODE_API_PORT:-3000}"
HTTP_TIMEOUT="${HTTP_TIMEOUT:-8}"

# SSH is opt-in (--with-ssh) and key-only.
ENABLE_SSH=0
WITH_SSH_REQUESTED=0
SSH_OFF_REQUESTED=0
ENABLE_NGINX=1
ENABLE_NODE_API=1
ENABLE_MONITORING=1
FOUNDATION_ONLY=0
DRY_RUN=0

TERMUX_HOME="${HOME:-}"
TERMUX_PREFIX="${PREFIX:-/data/data/com.termux/files/usr}"

LOG_DIR="${TERMUX_HOME}/bootstrap-logs"
STATE_DIR="${TERMUX_HOME}/.termux-kit"
STATE_FILE="${STATE_DIR}/general-purpose-termux-state.json"
BACKUP_ROOT="${TERMUX_HOME}/termux-bootstrap-backups"
SCRIPTS_DIR="${TERMUX_HOME}/scripts"
BOOT_DIR="${TERMUX_HOME}/.termux/boot"
SERVICE_ROOT="${TERMUX_PREFIX}/var/service"
TERMUX_PROPERTIES="${TERMUX_HOME}/.termux/termux.properties"
BASHRC="${TERMUX_HOME}/.bashrc"
LOG_FILE=""

declare -a SECTIONS_DONE=()
declare -a WARNINGS=()
declare -a ROLLBACK_PAIRS=()
declare -a CLEANUP_FILES=()
declare -a DEFERRED_SERVICES=()
declare -a RESTARTED_SERVICES=()

usage() {
  cat <<USAGE
General Purpose Termux Kit Bootstrap

Usage:
  ./${PROGRAM_NAME} [options]

Start with a dry run, then pick what you want:
  ./${PROGRAM_NAME} --dry-run
  ./${PROGRAM_NAME} --foundation-only   # packages and dev tools, no services
  ./${PROGRAM_NAME}                     # foundation plus nginx, demo API, monitoring

Options:
  --foundation-only   Install only the core/dev foundation. Disables SSH, nginx,
                      demo Node API, monitoring, and Termux:Boot service hook setup.
  --with-ssh          Also set up an SSH server (off by default). Key login only:
                      put your public key in ~/.ssh/authorized_keys first.
                      Cannot be combined with --foundation-only.
  --no-ssh           Skip SSH, and turn off an SSH service that is already on.
                      Without this flag an SSH service from an earlier run stays on.
  --no-nginx         Disable nginx setup and exclude nginx from monitoring/boot hook.
  --no-node-api      Disable only the demo Node API service and endpoint checks.
                      Node.js remains part of the default dev-stack install.
  --no-monitoring    Disable runtime monitoring script generation.
  --dry-run          Print the planned actions, write no files, install no packages,
                      and start no services.
  --help             Show this help text.

Services:
  Services run under termux-services (runit). Its daemon normally starts when
  you open a new Termux session; on the first run this script starts it for you.
  If it still isn't running, open a new Termux session and the enabled services
  start on their own.

Environment variables:
  SSH_PORT           SSH server port (with --with-ssh). Default: 8022. Must be 1024-65535.
  NGINX_PORT         nginx HTTP port. Default: 8080. Must be 1024-65535.
  NODE_API_PORT      demo Node API port. Default: 3000. Must be 1024-65535.
  HTTP_TIMEOUT       curl timeout in seconds for local endpoint checks. Default: 8.

Rollback scope:
  On ERR/INT, this script attempts file-level rollback for files it backed up in
  this run. Rollback does not uninstall packages, remove service directories, remove
  service symlinks, stop services, or undo external Termux/Android settings.

Notes:
  - This script targets stock Android Termux.
  - Termux is an Android app, not a VPS. Android can still stop apps to save battery.
  - Termux:Boot and wake locks improve restart/uptime behavior but do not guarantee it.
USAGE
}

log_plain() {
  local msg="$1"
  if [[ -n "${LOG_FILE}" ]]; then
    printf '%s\n' "$msg" | tee -a "$LOG_FILE"
  else
    printf '%s\n' "$msg"
  fi
}

info() { log_plain "[INFO] $*"; }
ok() { log_plain "[PASS] $*"; }

warn() {
  local msg="$*"
  WARNINGS+=("$msg")
  log_plain "[WARN] $msg"
}

die() {
  local msg="$*"
  log_plain "[FAIL] $msg" >&2
  exit 1
}

mark_section() {
  SECTIONS_DONE+=("$1")
}

# Parses supported CLI flags and exits 2 on unknown/invalid options without mutating state.
parse_args() {
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --foundation-only)
        FOUNDATION_ONLY=1
        ENABLE_SSH=0
        ENABLE_NGINX=0
        ENABLE_NODE_API=0
        ENABLE_MONITORING=0
        ;;
      --with-ssh)
        WITH_SSH_REQUESTED=1
        SSH_OFF_REQUESTED=0
        ;;
      --no-ssh)
        WITH_SSH_REQUESTED=0
        SSH_OFF_REQUESTED=1
        ;;
      --no-nginx)
        ENABLE_NGINX=0
        ;;
      --no-node-api)
        ENABLE_NODE_API=0
        ;;
      --no-monitoring)
        ENABLE_MONITORING=0
        ;;
      --dry-run)
        DRY_RUN=1
        ;;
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
    shift
  done

  if [[ "$WITH_SSH_REQUESTED" -eq 1 ]]; then
    if [[ "$FOUNDATION_ONLY" -eq 1 ]]; then
      printf '[FAIL] --with-ssh cannot be combined with --foundation-only.\n' >&2
      exit 2
    fi
    ENABLE_SSH=1
  fi
}

is_integer() {
  [[ "$1" =~ ^[0-9]+$ ]]
}

validate_port() {
  local name="$1"
  local value="$2"

  if ! is_integer "$value"; then
    printf '[FAIL] %s must be an integer from 1024 through 65535. Got: %s\n' "$name" "$value" >&2
    exit 1
  fi
  if (( value < 1024 || value > 65535 )); then
    printf '[FAIL] %s must be from 1024 through 65535. Got: %s\n' "$name" "$value" >&2
    exit 1
  fi
}

validate_timeout() {
  local name="$1"
  local value="$2"

  if ! is_integer "$value"; then
    printf '[FAIL] %s must be an integer from 1 through 300. Got: %s\n' "$name" "$value" >&2
    exit 1
  fi
  if (( value < 1 || value > 300 )); then
    printf '[FAIL] %s must be from 1 through 300 seconds. Got: %s\n' "$name" "$value" >&2
    exit 1
  fi
}

validate_config() {
  validate_port "SSH_PORT" "$SSH_PORT"
  validate_port "NGINX_PORT" "$NGINX_PORT"
  validate_port "NODE_API_PORT" "$NODE_API_PORT"
  validate_timeout "HTTP_TIMEOUT" "$HTTP_TIMEOUT"
}

is_termux() {
  [[ -d "/data/data/com.termux/files" && -n "${PREFIX:-}" && "${PREFIX}" == /data/data/com.termux/files/usr* ]]
}

require_termux_or_fail() {
  if ! is_termux; then
    die "This bootstrap must run inside Termux. Use --dry-run for safe inspection outside Termux."
  fi
}

# Prints the planned actions without installing packages, writing files, creating services, or calling APIs.
print_dry_run() {
  cat <<PLAN
[DRY-RUN] General Purpose Termux Kit bootstrap plan

No files will be written.
No packages will be installed.
No services will be created, enabled, or started.

Resolved configuration:
  SSH_PORT=${SSH_PORT}
  NGINX_PORT=${NGINX_PORT}
  NODE_API_PORT=${NODE_API_PORT}
  HTTP_TIMEOUT=${HTTP_TIMEOUT}

Enabled components:
  foundation: yes
  ssh:        $(ssh_plan_word)
  nginx:      $(bool_word "$ENABLE_NGINX")
  node-api:   $(bool_word "$ENABLE_NODE_API")
  monitoring: $(bool_word "$ENABLE_MONITORING")
  boot hook:  $(boot_hook_enabled_word)

Package model:
  Core packages: ca-certificates curl wget git nano vim openssl less tree jq procps
                 net-tools iproute2 coreutils findutils tar gzip unzip termux-api
  Dev-stack:     python python-pip $(node_package) npm golang clang make cmake pkg-config
                 (nodejs-lts is kept if you already have it; Go's package is golang)
  Component packages:
    openssh: $(bool_word "$ENABLE_SSH")
    nginx:   $(bool_word "$ENABLE_NGINX")
    termux-services: $(services_needed_word)

Planned runtime paths:
  logs:      ${LOG_DIR}
  state:     ${STATE_FILE}
  backups:   ${BACKUP_ROOT}
  scripts:   ${SCRIPTS_DIR}
  boot hook: ${BOOT_DIR}/general-purpose-termux-start.sh

Rollback scope:
  file restore only; not package uninstall; not service removal.

Android note:
  Termux can supervise services, but Android can still kill the app or network.
PLAN
}

bool_word() {
  if [[ "$1" -eq 1 ]]; then printf 'yes'; else printf 'no'; fi
}

ssh_plan_word() {
  if [[ "$ENABLE_SSH" -eq 1 ]]; then
    printf 'yes, key login only (port %s, needs a key in ~/.ssh/authorized_keys)' "$SSH_PORT"
  else
    if [[ "$SSH_OFF_REQUESTED" -eq 1 ]]; then
      printf 'no (an SSH service that is already on is turned off)'
    else
      printf 'no (add --with-ssh to set it up; one that is already on stays on)'
    fi
  fi
}

# Termux's nodejs and nodejs-lts conflict, so installing nodejs over an
# existing nodejs-lts would swap it out. Keep whichever one is already there.
node_package() {
  local status
  # ${Status} is a dpkg-query field, not a shell variable.
  # shellcheck disable=SC2016
  status="$(dpkg-query -W -f='${Status}' nodejs-lts 2>/dev/null || true)"
  if [[ "$status" == "install ok installed" ]]; then
    printf 'nodejs-lts'
  else
    printf 'nodejs'
  fi
}

services_needed() {
  [[ "$ENABLE_SSH" -eq 1 || "$ENABLE_NGINX" -eq 1 || "$ENABLE_NODE_API" -eq 1 ]]
}

services_needed_word() {
  if services_needed; then printf 'yes'; else printf 'no'; fi
}

boot_hook_enabled_word() {
  if [[ "$FOUNDATION_ONLY" -eq 0 ]] && services_needed; then printf 'yes'; else printf 'no'; fi
}

init_logging() {
  mkdir -p "$LOG_DIR" "$STATE_DIR" "$BACKUP_ROOT"
  LOG_FILE="${LOG_DIR}/general-purpose-bootstrap-$(date +%Y%m%d-%H%M%S).log"
  : > "$LOG_FILE"
  chmod 600 "$LOG_FILE"
}

json_escape() {
  local input="$1"
  input="${input//\\/\\\\}"
  input="${input//\"/\\\"}"
  input="${input//$'\n'/\\n}"
  input="${input//$'\r'/\\r}"
  input="${input//$'\t'/\\t}"
  printf '%s' "$input"
}

# Serializes shell arrays into JSON string arrays for state output.
json_array() {
  local -n arr_ref=$1
  local first=1
  printf '['
  local item
  for item in "${arr_ref[@]}"; do
    if [[ "$first" -eq 0 ]]; then printf ','; fi
    first=0
    printf '"%s"' "$(json_escape "$item")"
  done
  printf ']'
}

# Writes parseable state JSON through a temporary file and excludes secrets by design.
write_state_json() {
  mkdir -p "$STATE_DIR"
  local tmp="${STATE_FILE}.tmp"
  {
    printf '{\n'
    printf '  "kit": "termux-kit",\n'
    printf '  "version": "%s",\n' "$KIT_VERSION"
    printf '  "generated_at": "%s",\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
    printf '  "sections": '
    json_array SECTIONS_DONE
    printf ',\n'
    printf '  "ports": {\n'
    printf '    "ssh": %s,\n' "$SSH_PORT"
    printf '    "nginx": %s,\n' "$NGINX_PORT"
    printf '    "node_api": %s\n' "$NODE_API_PORT"
    printf '  },\n'
    printf '  "applied_flags": {\n'
    printf '    "foundation_only": %s,\n' "$(json_bool "$FOUNDATION_ONLY")"
    printf '    "ssh": %s,\n' "$(json_bool "$ENABLE_SSH")"
    printf '    "nginx": %s,\n' "$(json_bool "$ENABLE_NGINX")"
    printf '    "node_api": %s,\n' "$(json_bool "$ENABLE_NODE_API")"
    printf '    "monitoring": %s\n' "$(json_bool "$ENABLE_MONITORING")"
    printf '  },\n'
    printf '  "warnings": '
    json_array WARNINGS
    printf ',\n'
    printf '  "dry_run": false\n'
    printf '}\n'
  } > "$tmp"
  python -m json.tool "$tmp" >/dev/null
  mv "$tmp" "$STATE_FILE"
  chmod 600 "$STATE_FILE"
  ok "State written: $STATE_FILE"
}

json_bool() {
  if [[ "$1" -eq 1 ]]; then printf 'true'; else printf 'false'; fi
}

backup_path_for() {
  local dest="$1"
  local safe
  safe="$(printf '%s' "$dest" | sed 's#/#__#g')"
  printf '%s/%s.%s.bak' "$BACKUP_ROOT" "$safe" "$(date +%Y%m%d-%H%M%S)"
}

# Records file-level backups so rollback can restore or remove touched paths on failure.
backup_file() {
  local dest="$1"
  mkdir -p "$BACKUP_ROOT"
  local backup
  backup="$(backup_path_for "$dest")"
  if [[ -e "$dest" ]]; then
    cp -a "$dest" "$backup"
    ROLLBACK_PAIRS+=("${dest}|${backup}")
  else
    ROLLBACK_PAIRS+=("${dest}|__MISSING__")
  fi
}

register_cleanup_file() {
  local tmp_path="$1"
  [[ -n "$tmp_path" ]] || return 0
  CLEANUP_FILES+=("$tmp_path")
}

cleanup_temp_files() {
  local tmp_path
  for tmp_path in "${CLEANUP_FILES[@]}"; do
    [[ -n "$tmp_path" ]] || continue
    rm -f "$tmp_path" 2>/dev/null || true
  done
}

# Restores files recorded during this run only and restarts the services this
# run had restarted; it does not uninstall packages or remove services.
rollback_files() {
  if [[ "${#ROLLBACK_PAIRS[@]}" -eq 0 ]]; then
    return 0
  fi
  log_plain "[WARN] Attempting file-level rollback for files touched in this run."
  local pair dest backup
  for pair in "${ROLLBACK_PAIRS[@]}"; do
    dest="${pair%%|*}"
    backup="${pair#*|}"
    if [[ "$backup" == "__MISSING__" ]]; then
      rm -f "$dest" 2>/dev/null || true
    elif [[ -e "$backup" ]]; then
      mkdir -p "$(dirname "$dest")"
      cp -a "$backup" "$dest" 2>/dev/null || true
    fi
  done
  # A service this run restarted is still using the new files. Restart it once
  # more, so that it runs what is on disk again.
  local name
  for name in "${RESTARTED_SERVICES[@]}"; do
    if sv restart "${SERVICE_ROOT}/${name}" >/dev/null 2>&1; then
      log_plain "[INFO] ${name} was restarted with its earlier files."
    else
      log_plain "[WARN] ${name} may still run with the new settings. Run: sv restart ${name}"
    fi
  done
}

# ERR/INT trap handler; runs rollback then tmpfile cleanup before exiting with the original exit code.
on_error() {
  local exit_code=$?
  log_plain "[FAIL] Bootstrap interrupted or failed with exit code ${exit_code}."
  rollback_files
  cleanup_temp_files
  log_plain "[INFO] Rollback scope: files, and a restart of services this run had restarted. Packages and new services may need manual cleanup."
  exit "$exit_code"
}

run_cmd() {
  info "Running: $*"
  "$@"
}

run_cmd_allow_warning() {
  local warning="$1"
  shift
  info "Running: $*"
  if ! "$@"; then
    warn "$warning"
    return 1
  fi
  return 0
}

# Installs the required Termux packages and keeps component installs aligned with selected flags.
install_packages() {
  mark_section "package-update"

  run_cmd pkg update -y
  run_cmd_allow_warning "pkg upgrade failed; continuing, but package mirrors or held packages may need attention." pkg upgrade -y || true

  local -a core_packages=(
    ca-certificates curl wget git nano vim openssl less tree jq procps
    net-tools iproute2 coreutils findutils tar gzip unzip termux-api
  )
  # Termux names: Go is "golang" (the command is still go), and npm is its own
  # package now. One unknown name makes apt reject the whole install line.
  local -a dev_packages=(
    python python-pip "$(node_package)" npm golang clang make cmake pkg-config
  )
  local -a component_packages=()

  if services_needed; then
    component_packages+=(termux-services)
  fi
  if [[ "$ENABLE_SSH" -eq 1 ]]; then
    component_packages+=(openssh)
  fi
  if [[ "$ENABLE_NGINX" -eq 1 ]]; then
    component_packages+=(nginx)
  fi

  mark_section "package-install-core"
  run_cmd pkg install -y "${core_packages[@]}"

  mark_section "package-install-dev-stack"
  run_cmd pkg install -y "${dev_packages[@]}"

  if [[ "${#component_packages[@]}" -gt 0 ]]; then
    mark_section "package-install-components"
    run_cmd pkg install -y "${component_packages[@]}"
  fi
}

# Updates only the kit-managed block in a user file while preserving content outside the markers.
replace_managed_block() {
  local file="$1"
  local begin_marker="$2"
  local end_marker="$3"
  local block="$4"

  mkdir -p "$(dirname "$file")"
  backup_file "$file"

  local tmp
  tmp="$(mktemp)"
  register_cleanup_file "$tmp"
  if [[ -f "$file" ]]; then
    awk -v begin="$begin_marker" -v end="$end_marker" '
      $0 == begin { skip=1; next }
      $0 == end { skip=0; next }
      skip != 1 { print }
    ' "$file" > "$tmp"
  else
    : > "$tmp"
  fi

  {
    cat "$tmp"
    if [[ -s "$tmp" ]]; then printf '\n'; fi
    printf '%s\n' "$begin_marker"
    printf '%s\n' "$block"
    printf '%s\n' "$end_marker"
  } > "$file"

  rm -f "$tmp"
}

# Writes the kit-managed extra-keys block to termux.properties using marker-based idempotency.
configure_termux_properties() {
  mark_section "termux-properties"
  local block
  block=$'# General Purpose Termux Kit managed settings\nextra-keys = [[ESC, TAB, CTRL, ALT, {key: "-", popup: "|"}, DOWN, UP]]'
  replace_managed_block "$TERMUX_PROPERTIES" "# BEGIN GENERAL PURPOSE TERMUX KIT" "# END GENERAL PURPOSE TERMUX KIT" "$block"
  ok "Updated Termux properties with a managed block."
}

# Adds component-aware aliases only for helper scripts that this run is expected to generate.
configure_bashrc() {
  mark_section "bashrc"
  local block
  block=$'# General Purpose Termux Kit managed aliases\nalias cls="clear"\nalias ll="ls -lah"'

  if [[ "$ENABLE_MONITORING" -eq 1 ]]; then
    block+=$'\nalias gs-status="$HOME/scripts/general-status.sh"'
    block+=$'\nalias gs-smoke="$HOME/scripts/general-smoke-test.sh"'
    if [[ "$ENABLE_NGINX" -eq 1 || "$ENABLE_NODE_API" -eq 1 ]]; then
      block+=$'\nalias gs-endpoints="$HOME/scripts/general-endpoint-check.sh"'
    fi
    block+=$'\nalias gs-resource="$HOME/scripts/general-resource-check.sh"'
    block+=$'\nalias gs-backup="$HOME/scripts/general-backup.sh"'
  fi

  replace_managed_block "$BASHRC" "# BEGIN GENERAL PURPOSE TERMUX KIT" "# END GENERAL PURPOSE TERMUX KIT" "$block"
  ok "Updated .bashrc with a component-aware managed block."
}

# Backs up the destination, writes content to a registered temp file, then atomically moves it into place.
write_file_atomic() {
  local dest="$1"
  local mode="$2"
  local content="$3"

  mkdir -p "$(dirname "$dest")"
  backup_file "$dest"

  local tmp
  tmp="$(mktemp)"
  register_cleanup_file "$tmp"
  printf '%s' "$content" > "$tmp"
  chmod "$mode" "$tmp"
  mv "$tmp" "$dest"
}

# Creates runit service files for an enabled component and keeps logs under the kit log directory.
# A "down" file goes in first, so a running service daemon can't start the
# service before both run scripts are written. start_service removes it.
create_service() {
  local name="$1"
  local run_content="$2"
  local log_dir="${TERMUX_HOME}/.termux/logs/${name}"
  local svc_dir="${SERVICE_ROOT}/${name}"

  mkdir -p "$svc_dir/log" "$log_dir"
  : > "${svc_dir}/down"
  write_file_atomic "${svc_dir}/run" 755 "$run_content"
  write_file_atomic "${svc_dir}/log/run" 755 "#!/data/data/com.termux/files/usr/bin/sh
exec svlogd -tt '${log_dir}'
"
}

SERVICE_DAEMON_PIDFILE="${TERMUX_PREFIX}/var/run/service-daemon.pid"

service_daemon_running() {
  local pid
  [[ -r "$SERVICE_DAEMON_PIDFILE" ]] || return 1
  pid="$(cat "$SERVICE_DAEMON_PIDFILE" 2>/dev/null || true)"
  [[ "$pid" =~ ^[0-9]+$ ]] || return 1
  kill -0 "$pid" 2>/dev/null
}

# termux-services starts its daemon (runsvdir) from the login profile of a new
# Termux session, so right after installing it nothing is running yet. Start it
# the same way that profile script does. Returns 1 if it still isn't running.
ensure_service_daemon() {
  service_daemon_running && return 0
  command -v service-daemon >/dev/null 2>&1 || return 1

  info "Starting the termux-services daemon (it normally starts when you open a new Termux session)."
  SVDIR="$SERVICE_ROOT" LOGDIR="${TERMUX_PREFIX}/var/log" service-daemon start >/dev/null 2>&1 || true

  local _
  for _ in $(seq 1 20); do
    service_daemon_running && return 0
    sleep 0.25
  done
  return 1
}

# runsvdir looks for new service directories every 5 seconds, so allow 10.
wait_for_supervise() {
  local name="$1"
  local svc_dir="${SERVICE_ROOT}/${name}"
  local _
  for _ in $(seq 1 40); do
    if [[ -e "${svc_dir}/supervise/ok" ]]; then
      return 0
    fi
    sleep 0.25
  done
  return 1
}

defer_service() {
  local name="$1"
  local message="$2"
  DEFERRED_SERVICES+=("$name")
  warn "${message} Its live check was skipped."
}

service_is_running() {
  [[ "$(service_state "$1")" == run:* ]]
}

# The service's own part of "sv status"; the part after ";" is its log service.
service_state() {
  local state
  state="$(sv status "$1" 2>/dev/null || true)"
  printf '%s' "${state%%;*}"
}

# Enables a service (removes its "down" file) and starts it. A service that is
# already running is restarted: "sv up" would leave it on its old port and
# config. Returns 1 when it
# can't be started from this session yet; the caller then skips its live check.
start_service() {
  local name="$1"
  command -v sv >/dev/null 2>&1 || die "sv command not found; termux-services did not install correctly."

  rm -f "${SERVICE_ROOT}/${name}/down"

  if ! ensure_service_daemon; then
    defer_service "$name" "The termux-services daemon isn't running yet, so ${name} will start when you open a new Termux session."
    return 1
  fi
  if ! wait_for_supervise "$name"; then
    defer_service "$name" "runit hasn't picked up ${name} within 10 seconds; it should start on its own shortly."
    return 1
  fi
  local action="up"
  if service_is_running "${SERVICE_ROOT}/${name}"; then
    action="restart"
  fi
  if ! sv "$action" "${SERVICE_ROOT}/${name}"; then
    die "Failed to ${action} service ${name}. Check ${SERVICE_ROOT}/${name} and runit status."
  fi
  if [[ "$action" == "restart" ]]; then
    RESTARTED_SERVICES+=("$name")
  fi
}

# Waits for a local TCP listener on the configured port. Connects with bash's
# /dev/tcp, so the check doesn't depend on ss being able to list sockets.
verify_tcp_port() {
  local port="$1"
  local label="$2"
  local _
  for _ in $(seq 1 20); do
    if (exec 3<>"/dev/tcp/127.0.0.1/${port}") 2>/dev/null; then
      ok "${label} is accepting connections on port ${port}."
      return 0
    fi
    sleep 0.5
  done
  die "${label} did not appear to bind port ${port}."
}

# Waits for a local HTTP endpoint to respond within HTTP_TIMEOUT before declaring service readiness.
verify_http() {
  local url="$1"
  local label="$2"
  local _
  for _ in $(seq 1 20); do
    if curl -fsS --max-time "$HTTP_TIMEOUT" "$url" >/dev/null 2>&1; then
      ok "${label} responded at ${url}."
      return 0
    fi
    sleep 0.5
  done
  die "${label} did not respond at ${url}."
}

ssh_authorized_keys_present() {
  local authorized_keys="${TERMUX_HOME}/.ssh/authorized_keys"
  [[ -f "$authorized_keys" ]] || return 1
  awk '
    /^[[:space:]]*$/ { next }
    /^[[:space:]]*#/ { next }
    { found=1 }
    END { exit(found ? 0 : 1) }
  ' "$authorized_keys"
}

# --with-ssh is key login only. Check for a key before anything is installed
# or written, so a missing key costs nothing.
ssh_preflight() {
  [[ "$ENABLE_SSH" -eq 1 ]] || return 0
  ssh_authorized_keys_present && return 0
  die "--with-ssh needs your public key in ${TERMUX_HOME}/.ssh/authorized_keys first (password login is off).
       On your computer, print your public key:  cat ~/.ssh/id_ed25519.pub
       On the phone:  mkdir -p ~/.ssh && nano ~/.ssh/authorized_keys   (paste it, save)
       Then:  chmod 700 ~/.ssh && chmod 600 ~/.ssh/authorized_keys   and run this again."
}

# Skipping SSH setup doesn't stop an sshd service that is already on, and
# runsvdir starts it again with every Termux session. --no-ssh turns it off;
# without the flag the run only says that it is on.
handle_existing_ssh() {
  [[ "$ENABLE_SSH" -eq 0 ]] || return 0
  local svc_dir="${SERVICE_ROOT}/sshd"
  local boot_hook="${BOOT_DIR}/general-purpose-termux-start.sh"
  [[ -d "$svc_dir" ]] || return 0

  if [[ "$SSH_OFF_REQUESTED" -eq 0 ]]; then
    if [[ ! -e "${svc_dir}/down" ]] || service_is_running "$svc_dir"; then
      warn "An SSH service is already on, and this run leaves it on. To turn it off, run this script with --no-ssh."
    fi
    return 0
  fi

  mark_section "ssh-off"
  : > "${svc_dir}/down"
  # A boot hook from an earlier run may still start sshd ("sv up" ignores the
  # down file). This run may not write a new hook, so take the line out here.
  if [[ -f "$boot_hook" ]] && grep -q "^start_service 'sshd'\$" "$boot_hook"; then
    # Written directly, not with write_file_atomic: a rollback after a later
    # failure would put the sshd line back.
    local hook_content
    hook_content="$(grep -v "^start_service 'sshd'\$" "$boot_hook")"
    printf '%s\n' "$hook_content" > "$boot_hook"
  fi
  # The down file only counts when runit starts. A runit that is already
  # running needs the stop command too, also when sshd is down at this moment:
  # after a crash it reads "down, want up" and starts again a second later.
  case "$(service_state "$svc_dir")" in
    run:*|down:*|finish:*)
      # "stop" waits for the process to end; "down" returns at once.
      sv stop "$svc_dir" >/dev/null 2>&1 || true
      # After a crash runit waits a second before it takes the command.
      local state _
      for _ in $(seq 1 12); do
        state="$(service_state "$svc_dir")"
        [[ "$state" == down:* && "$state" != *"want up"* ]] && break
        sleep 0.25
      done
      if [[ "$state" != down:* || "$state" == *"want up"* ]]; then
        die "The SSH service did not stop (${state:-no answer from runit}). Try: sv stop ${svc_dir}"
      fi
      ok "The SSH service is off and stays off after a restart. Turn it on again with --with-ssh."
      ;;
    *)
      ok "The SSH service is set to stay off. runit isn't running it now. Turn it on again with --with-ssh."
      ;;
  esac
  warn_other_sshd
}

# Only the kit's own service is turned off. An sshd started by hand is left
# alone, but the run says that it is there.
warn_other_sshd() {
  command -v pgrep >/dev/null 2>&1 || return 0
  if pgrep -x sshd >/dev/null 2>&1; then
    warn "An sshd process is still running that the service doesn't control: an open connection, or one started by hand. To end it: pkill -x sshd"
  fi
}

# Writes a key-only SSH config (password login off), validates it, and registers the sshd service.
# sshd listens on all interfaces so a computer on the same network can reach it.
setup_ssh() {
  [[ "$ENABLE_SSH" -eq 1 ]] || return 0
  mark_section "ssh"
  ssh_preflight

  local sshd_config="${TERMUX_PREFIX}/etc/ssh/sshd_config"
  local content
  content="Port ${SSH_PORT}
Protocol 2
HostKey ${TERMUX_PREFIX}/etc/ssh/ssh_host_ed25519_key
HostKey ${TERMUX_PREFIX}/etc/ssh/ssh_host_rsa_key
PubkeyAuthentication yes
AuthorizedKeysFile .ssh/authorized_keys
PasswordAuthentication no
KbdInteractiveAuthentication no
PermitRootLogin no
X11Forwarding no
AllowTcpForwarding yes
PrintMotd no
Subsystem sftp ${TERMUX_PREFIX}/libexec/sftp-server
"

  if [[ ! -f "${TERMUX_PREFIX}/etc/ssh/ssh_host_ed25519_key" ]]; then
    run_cmd ssh-keygen -A
  fi

  write_file_atomic "$sshd_config" 600 "$content"
  run_cmd sshd -t -f "$sshd_config"

  create_service "sshd" "#!/data/data/com.termux/files/usr/bin/sh
exec 2>&1
exec ${TERMUX_PREFIX}/bin/sshd -D -e -f '${sshd_config}'
"
  if start_service "sshd"; then
    verify_tcp_port "$SSH_PORT" "sshd"
  fi
}

# Writes the managed nginx example site/config, validates it, and registers the nginx service.
setup_nginx() {
  [[ "$ENABLE_NGINX" -eq 1 ]] || return 0
  mark_section "nginx"

  local www_dir="${TERMUX_HOME}/www/general-purpose"
  local nginx_conf="${TERMUX_PREFIX}/etc/nginx/nginx.conf"

  mkdir -p "$www_dir"
  write_file_atomic "${www_dir}/index.html" 644 "<!doctype html>
<html>
<head><meta charset=\"utf-8\"><title>General Purpose Termux Kit</title></head>
<body><h1>General Purpose Termux Kit</h1><p>nginx is running.</p></body>
</html>
"

  write_file_atomic "$nginx_conf" 644 "worker_processes  1;

events {
    worker_connections  64;
}

http {
    include       ${TERMUX_PREFIX}/etc/nginx/mime.types;
    default_type  application/octet-stream;
    sendfile      on;
    keepalive_timeout  65;

    server {
        listen       127.0.0.1:${NGINX_PORT};
        server_name  localhost;
        root         ${www_dir};
        index        index.html;

        location / {
            try_files \$uri \$uri/ =404;
        }
    }
}
"

  run_cmd nginx -t -c "$nginx_conf"

  create_service "nginx" "#!/data/data/com.termux/files/usr/bin/sh
exec 2>&1
exec ${TERMUX_PREFIX}/bin/nginx -c '${nginx_conf}' -g 'daemon off;'
"
  if start_service "nginx"; then
    verify_http "http://127.0.0.1:${NGINX_PORT}/" "nginx"
  fi
}

# Creates the demo Node API, fails on npm/dependency errors, and registers the service only after setup succeeds.
setup_node_api() {
  [[ "$ENABLE_NODE_API" -eq 1 ]] || return 0
  mark_section "node-api"

  local app_dir="${TERMUX_HOME}/apps/general-node-api"
  mkdir -p "$app_dir"

  write_file_atomic "${app_dir}/package.json" 644 "{
  \"name\": \"general-purpose-termux-node-api\",
  \"version\": \"1.0.0\",
  \"private\": true,
  \"type\": \"commonjs\",
  \"scripts\": {
    \"start\": \"node index.js\"
  },
  \"dependencies\": {
    \"fastify\": \"^5.12.10\"
  }
}
"

  write_file_atomic "${app_dir}/index.js" 644 "'use strict';

const fastify = require('fastify')({ logger: false });
const port = Number(process.env.NODE_API_PORT || ${NODE_API_PORT});

fastify.get('/', async () => ({
  ok: true,
  service: 'general-purpose-termux-node-api'
}));

fastify.get('/health', async () => ({
  ok: true,
  uptime: process.uptime()
}));

fastify.listen({ host: '127.0.0.1', port }, (err, address) => {
  if (err) {
    console.error(err);
    process.exit(1);
  }
  console.log(\`Node API listening at \${address}\`);
});
"

  command -v npm >/dev/null 2>&1 || die "npm is missing. Install it with: pkg install npm   then run this again."
  (cd "$app_dir" && run_cmd npm install --omit=dev)

  create_service "node-api" "#!/data/data/com.termux/files/usr/bin/sh
exec 2>&1
cd '${app_dir}'
export NODE_API_PORT='${NODE_API_PORT}'
exec ${TERMUX_PREFIX}/bin/node index.js
"
  if start_service "node-api"; then
    verify_http "http://127.0.0.1:${NODE_API_PORT}/health" "Node API"
  fi
}

enabled_services_list() {
  local -a svcs=()
  [[ "$ENABLE_SSH" -eq 1 ]] && svcs+=("sshd")
  [[ "$ENABLE_NGINX" -eq 1 ]] && svcs+=("nginx")
  [[ "$ENABLE_NODE_API" -eq 1 ]] && svcs+=("node-api")
  printf '%s\n' "${svcs[@]:-}"
}

# Renders runtime helper scripts with current ports, service list, and endpoint modes.
generate_monitoring_scripts() {
  [[ "$ENABLE_MONITORING" -eq 1 ]] || return 0
  mark_section "monitoring-scripts"

  mkdir -p "$SCRIPTS_DIR"

  local managed_services=""
  local svc
  while IFS= read -r svc; do
    [[ -n "$svc" ]] || continue
    managed_services+=" $svc"
  done < <(enabled_services_list)
  managed_services="${managed_services# }"

  local check_nginx="no"
  local check_node_api="no"
  # auto, not yes: a service you switch off later is skipped, not reported as a failure.
  [[ "$ENABLE_NGINX" -eq 1 ]] && check_nginx="auto"
  [[ "$ENABLE_NODE_API" -eq 1 ]] && check_node_api="auto"

  local status_content='#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'"'"'\n\t'"'"'

SERVICE_ROOT="${SERVICE_ROOT:-__SERVICE_ROOT__}"
MANAGED_SERVICES_DEFAULT="${MANAGED_SERVICES_DEFAULT:-__MANAGED_SERVICES__}"
MANAGED_SERVICES="${MANAGED_SERVICES:-$MANAGED_SERVICES_DEFAULT}"

usage() {
  cat <<'"'"'USAGE'"'"'
general-status.sh

Shows the state of the kit'"'"'s services, listening ports, disk space and memory.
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
    printf '"'"'[FAIL] Unknown option: %s\n\n'"'"' "$1" >&2
    usage >&2
    exit 2
    ;;
esac

print_section() {
  printf '"'"'\n== %s ==\n'"'"' "$1"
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
  done < <(printf '"'"'%s\n'"'"' "$MANAGED_SERVICES" | tr '"'"'[:space:]'"'"' '"'"'\n'"'"')
}

print_service_status() {
  print_section "Managed service status"

  local -a SERVICES=()
  load_services

  if [[ "${#SERVICES[@]}" -eq 0 ]]; then
    printf '"'"'[INFO] No managed services configured for this check.\n'"'"'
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
          printf '"'"'[WARN] sv status returned nonzero for %s\n'"'"' "$svc"
        fi
      else
        printf '"'"'[WARN] sv command not available; cannot inspect %s\n'"'"' "$svc"
      fi
    fi
  done

  if [[ "$found" -eq 0 ]]; then
    printf '"'"'[INFO] No managed service directories found under %s.\n'"'"' "$SERVICE_ROOT"
  fi
}

print_ports() {
  print_section "Listening ports"

  if has_command ss; then
    ss -lntu || printf '"'"'[WARN] ss command returned nonzero.\n'"'"'
  elif has_command netstat; then
    netstat -lntu || printf '"'"'[WARN] netstat command returned nonzero.\n'"'"'
  else
    printf '"'"'[WARN] Neither ss nor netstat is available.\n'"'"'
  fi
}

print_disk() {
  print_section "Disk usage"

  if has_command df; then
    df -h "${HOME:-.}" || df -h || printf '"'"'[WARN] df command returned nonzero.\n'"'"'
  else
    printf '"'"'[WARN] df command not available.\n'"'"'
  fi
}

print_memory() {
  print_section "Memory snapshot"

  if has_command free; then
    free -h || printf '"'"'[WARN] free command returned nonzero.\n'"'"'
  elif [[ -r /proc/meminfo ]]; then
    head -n 8 /proc/meminfo || printf '"'"'[WARN] Could not read /proc/meminfo.\n'"'"'
  else
    printf '"'"'[WARN] No memory information source available.\n'"'"'
  fi
}

printf '"'"'[INFO] General Purpose Termux status check\n'"'"'
print_service_status
print_ports
print_disk
print_memory
printf '"'"'\n[PASS] Status check completed.\n'"'"'
'
  status_content="${status_content//__SERVICE_ROOT__/$SERVICE_ROOT}"
  status_content="${status_content//__MANAGED_SERVICES__/$managed_services}"
  write_file_atomic "${SCRIPTS_DIR}/general-status.sh" 755 "$status_content"

  local smoke_content='#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'"'"'\n\t'"'"'

HTTP_TIMEOUT="${HTTP_TIMEOUT:-__HTTP_TIMEOUT__}"
NGINX_PORT="${NGINX_PORT:-__NGINX_PORT__}"
NODE_API_PORT="${NODE_API_PORT:-__NODE_API_PORT__}"
SERVICE_ROOT="${SERVICE_ROOT:-__SERVICE_ROOT__}"
REQUIRED_TOOLS_DEFAULT="${REQUIRED_TOOLS_DEFAULT:-bash curl git python node go tar gzip}"
REQUIRED_TOOLS="${REQUIRED_TOOLS:-$REQUIRED_TOOLS_DEFAULT}"
CHECK_NGINX="${CHECK_NGINX:-__CHECK_NGINX__}"
CHECK_NODE_API="${CHECK_NODE_API:-__CHECK_NODE_API__}"

usage() {
  cat <<'"'"'USAGE'"'"'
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
    printf '"'"'[FAIL] Unknown option: %s\n\n'"'"' "$1" >&2
    usage >&2
    exit 2
    ;;
esac

failures=0

pass() { printf '"'"'[PASS] %s\n'"'"' "$1"; }
fail() { printf '"'"'[FAIL] %s\n'"'"' "$1"; failures=$((failures + 1)); }
info() { printf '"'"'[INFO] %s\n'"'"' "$1"; }
warn() { printf '"'"'[WARN] %s\n'"'"' "$1"; }

load_required_tools() {
  TOOLS=()
  local item
  while IFS= read -r item; do
    [[ -n "$item" ]] || continue
    TOOLS+=("$item")
  done < <(printf '"'"'%s\n'"'"' "$REQUIRED_TOOLS" | tr '"'"'[:space:]'"'"' '"'"'\n'"'"')
}

has_command() {
  command -v "$1" >/dev/null 2>&1
}

has_service_dir() {
  [[ -d "${SERVICE_ROOT}/$1" ]]
}

# A "down" file means the service was switched off on purpose, for example with
# the bootstrap'"'"'s --no-ssh or with sv-disable.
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

  if sv status "${SERVICE_ROOT}/${svc}" | grep -q '"'"'^run:'"'"'; then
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

printf '"'"'[INFO] General Purpose Termux smoke test\n'"'"'
check_tools
check_service "sshd"
check_service "nginx"
check_service "node-api"
check_endpoint_if_expected "nginx" "$CHECK_NGINX" "http://127.0.0.1:${NGINX_PORT}/"
check_endpoint_if_expected "node-api" "$CHECK_NODE_API" "http://127.0.0.1:${NODE_API_PORT}/health"

if [[ "$failures" -eq 0 ]]; then
  printf '"'"'[PASS] General Purpose Termux smoke test passed.\n'"'"'
else
  printf '"'"'[FAIL] Smoke test failures: %s\n'"'"' "$failures"
  exit 1
fi
'
  smoke_content="${smoke_content//__HTTP_TIMEOUT__/$HTTP_TIMEOUT}"
  smoke_content="${smoke_content//__NGINX_PORT__/$NGINX_PORT}"
  smoke_content="${smoke_content//__NODE_API_PORT__/$NODE_API_PORT}"
  smoke_content="${smoke_content//__SERVICE_ROOT__/$SERVICE_ROOT}"
  smoke_content="${smoke_content//__CHECK_NGINX__/$check_nginx}"
  smoke_content="${smoke_content//__CHECK_NODE_API__/$check_node_api}"
  write_file_atomic "${SCRIPTS_DIR}/general-smoke-test.sh" 755 "$smoke_content"

  local resource_content='#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'"'"'\n\t'"'"'

DISK_WARN_PERCENT="${DISK_WARN_PERCENT:-90}"
MEM_WARN_AVAILABLE_PERCENT="${MEM_WARN_AVAILABLE_PERCENT:-10}"
NOTIFY_TITLE="${NOTIFY_TITLE:-General Termux resource warning}"

usage() {
  cat <<'"'"'USAGE'"'"'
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
    printf '"'"'[FAIL] Unknown option: %s\n\n'"'"' "$1" >&2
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
    printf '"'"'[WARN] df command not available; disk check skipped.\n'"'"'
    return 0
  fi

  used="$(df -P "$target" 2>/dev/null | awk '"'"'NR==2 {gsub("%","",$5); print $5}'"'"')"
  if [[ -z "$used" || ! "$used" =~ ^[0-9]+$ ]]; then
    printf '"'"'[WARN] Could not parse disk usage for %s.\n'"'"' "$target"
    return 0
  fi

  if (( used > DISK_WARN_PERCENT )); then
    printf '"'"'[WARN] Disk usage is high: %s%% used at %s.\n'"'"' "$used" "$target"
    notify_warn "Disk usage is high: ${used}% used."
  else
    printf '"'"'[PASS] Disk usage OK: %s%% used at %s.\n'"'"' "$used" "$target"
  fi
}

check_memory() {
  local total available percent

  if has_command free; then
    total="$(free -k | awk '"'"'/^Mem:/ {print $2}'"'"')"
    available="$(free -k | awk '"'"'/^Mem:/ {print $7}'"'"')"
  elif [[ -r /proc/meminfo ]]; then
    total="$(awk '"'"'/^MemTotal:/ {print $2}'"'"' /proc/meminfo)"
    available="$(awk '"'"'/^MemAvailable:/ {print $2}'"'"' /proc/meminfo)"
  else
    printf '"'"'[WARN] No memory information source available; memory check skipped.\n'"'"'
    return 0
  fi

  if [[ -z "${total:-}" || -z "${available:-}" || "$total" -le 0 ]]; then
    printf '"'"'[WARN] Could not parse memory availability.\n'"'"'
    return 0
  fi

  percent=$(( available * 100 / total ))
  if (( percent < MEM_WARN_AVAILABLE_PERCENT )); then
    printf '"'"'[WARN] Available memory is low: %s%% available.\n'"'"' "$percent"
    notify_warn "Available memory is low: ${percent}%."
  else
    printf '"'"'[PASS] Memory availability OK: %s%% available.\n'"'"' "$percent"
  fi
}

printf '"'"'[INFO] General Purpose Termux resource check\n'"'"'
check_disk
check_memory
printf '"'"'[PASS] Resource check completed.\n'"'"'
'
  write_file_atomic "${SCRIPTS_DIR}/general-resource-check.sh" 755 "$resource_content"

  local endpoint_content='#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'"'"'\n\t'"'"'

HTTP_TIMEOUT="${HTTP_TIMEOUT:-__HTTP_TIMEOUT__}"
NGINX_PORT="${NGINX_PORT:-__NGINX_PORT__}"
NODE_API_PORT="${NODE_API_PORT:-__NODE_API_PORT__}"
CHECK_NGINX="${CHECK_NGINX:-__CHECK_NGINX__}"
CHECK_NODE_API="${CHECK_NODE_API:-__CHECK_NODE_API__}"
SERVICE_ROOT="${SERVICE_ROOT:-__SERVICE_ROOT__}"

usage() {
  cat <<'"'"'USAGE'"'"'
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
    printf '"'"'[FAIL] Unknown option: %s\n\n'"'"' "$1" >&2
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
      printf '"'"'[WARN] Unknown check mode for %s: %s\n'"'"' "$component" "$mode"
      return 1
      ;;
  esac
}

check_url() {
  local label="$1"
  local url="$2"
  checks=$((checks + 1))

  if curl -fsS --max-time "$HTTP_TIMEOUT" "$url" >/dev/null; then
    printf '"'"'[PASS] %s endpoint reachable: %s\n'"'"' "$label" "$url"
  else
    printf '"'"'[FAIL] %s endpoint not reachable: %s\n'"'"' "$label" "$url"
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
  printf '"'"'[INFO] No HTTP endpoints are enabled or detected for this check.\n'"'"'
  exit 0
fi

if [[ "$failures" -eq 0 ]]; then
  printf '"'"'[PASS] Endpoint checks passed.\n'"'"'
else
  printf '"'"'[FAIL] Endpoint check failures: %s\n'"'"' "$failures"
  exit 1
fi
'
  endpoint_content="${endpoint_content//__HTTP_TIMEOUT__/$HTTP_TIMEOUT}"
  endpoint_content="${endpoint_content//__NGINX_PORT__/$NGINX_PORT}"
  endpoint_content="${endpoint_content//__NODE_API_PORT__/$NODE_API_PORT}"
  endpoint_content="${endpoint_content//__SERVICE_ROOT__/$SERVICE_ROOT}"
  endpoint_content="${endpoint_content//__CHECK_NGINX__/$check_nginx}"
  endpoint_content="${endpoint_content//__CHECK_NODE_API__/$check_node_api}"
  write_file_atomic "${SCRIPTS_DIR}/general-endpoint-check.sh" 755 "$endpoint_content"

  local backup_content
  backup_content="$(cat <<'GENERAL_BACKUP_SCRIPT'
#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'
umask 077

BACKUP_PREFIX="${BACKUP_PREFIX:-general-purpose-termux}"
TERMUX_HOME="${TERMUX_HOME:-__TERMUX_HOME__}"
TERMUX_PREFIX="${TERMUX_PREFIX:-__TERMUX_PREFIX__}"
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
GENERAL_BACKUP_SCRIPT
)"
  backup_content+=$'\n'
  backup_content="${backup_content//__TERMUX_HOME__/$TERMUX_HOME}"
  backup_content="${backup_content//__TERMUX_PREFIX__/$TERMUX_PREFIX}"
  write_file_atomic "${SCRIPTS_DIR}/general-backup.sh" 755 "$backup_content"

  ok "Generated monitoring and backup scripts under ${SCRIPTS_DIR}."
}
# Creates a Termux:Boot hook that starts the termux-services daemon, then the
# services this run enabled.
generate_boot_hook() {
  [[ "$FOUNDATION_ONLY" -eq 0 ]] || return 0
  services_needed || return 0

  mark_section "boot-hook"
  mkdir -p "$BOOT_DIR"

  local service_lines=""
  local svc
  while IFS= read -r svc; do
    [[ -n "$svc" ]] || continue
    service_lines+="start_service '${svc}'\n"
  done < <(enabled_services_list)

  write_file_atomic "${BOOT_DIR}/general-purpose-termux-start.sh" 755 "#!/data/data/com.termux/files/usr/bin/sh

sleep 8

if command -v termux-wake-lock >/dev/null 2>&1; then
  termux-wake-lock >/dev/null 2>&1 || true
fi

# Termux:Boot doesn't run your login profile, so start the termux-services
# daemon here. Without it no service can run.
export PREFIX=\"\${PREFIX:-${TERMUX_PREFIX}}\"
if [ -f '${TERMUX_PREFIX}/etc/profile.d/start-services.sh' ]; then
  . '${TERMUX_PREFIX}/etc/profile.d/start-services.sh'
fi

start_service() {
  svc=\"\$1\"
  if command -v sv >/dev/null 2>&1 && [ -d '${SERVICE_ROOT}/'\${svc} ]; then
    i=0
    while [ ! -e '${SERVICE_ROOT}/'\${svc}/supervise/ok ] && [ \"\$i\" -lt 20 ]; do
      sleep 0.5
      i=\$((i + 1))
    done
    sv up '${SERVICE_ROOT}/'\${svc} >/dev/null 2>&1 || true
  fi
}

$(printf '%b' "$service_lines")
"
  ok "Generated Termux:Boot hook with enabled services only."
}

# Prints enabled services accurately, including an explicit none state for foundation-only runs.
summary_services() {
  local any=0
  local svc
  while IFS= read -r svc; do
    [[ -n "$svc" ]] || continue
    printf '  - %s\n' "$svc"
    any=1
  done < <(enabled_services_list)

  if [[ "$any" -eq 0 ]]; then
    printf '  none\n'
  fi
}

# Prints only commands that correspond to generated scripts or enabled services.
summary_useful_commands() {
  local printed=0

  if [[ "$ENABLE_SSH" -eq 1 ]]; then
    printf '  sv status %s/sshd\n' "$SERVICE_ROOT"
    printed=1
  fi
  if [[ "$ENABLE_NGINX" -eq 1 ]]; then
    printf '  sv status %s/nginx\n' "$SERVICE_ROOT"
    printed=1
  fi
  if [[ "$ENABLE_NODE_API" -eq 1 ]]; then
    printf '  sv status %s/node-api\n' "$SERVICE_ROOT"
    printed=1
  fi
  if [[ "$ENABLE_MONITORING" -eq 1 ]]; then
    printf '  %s/general-status.sh\n' "$SCRIPTS_DIR"
    printf '  %s/general-smoke-test.sh\n' "$SCRIPTS_DIR"
    if [[ "$ENABLE_NGINX" -eq 1 || "$ENABLE_NODE_API" -eq 1 ]]; then
      printf '  %s/general-endpoint-check.sh\n' "$SCRIPTS_DIR"
    fi
    printf '  %s/general-resource-check.sh\n' "$SCRIPTS_DIR"
    printf '  %s/general-backup.sh\n' "$SCRIPTS_DIR"
    printed=1
  fi

  printf '  tail -f %s\n' "$LOG_FILE"
  if [[ "$printed" -eq 0 ]]; then
    printf '  # No managed services or monitoring scripts were enabled in this run.\n'
  fi
}

summary_boot_hook_line() {
  if [[ "$FOUNDATION_ONLY" -eq 0 ]] && services_needed; then
    printf '  boot hook:     %s/general-purpose-termux-start.sh\n' "$BOOT_DIR"
  else
    printf '  boot hook:     not generated in this run\n'
  fi
}

# Prints beginner-safe next steps and Android/Termux caveats without claiming uptime guarantees.
final_summary() {
  {
    printf '\n'
    printf '============================================================\n'
    printf 'General Purpose Termux Kit bootstrap complete\n'
    printf '============================================================\n'
    printf '\n'
    printf 'Enabled services:\n'
    summary_services
    printf '\n'
    printf 'Useful commands:\n'
    summary_useful_commands
    printf '\n'
    if [[ "${#DEFERRED_SERVICES[@]}" -gt 0 ]]; then
      printf 'Services this run could not start or check yet:\n'
      printf '  %s\n' "${DEFERRED_SERVICES[@]}"
      printf '  Open a new Termux session (swipe in from the left edge, tap NEW SESSION) and\n'
      printf '  they start on their own. Then check them with the sv status lines above.\n'
      printf '\n'
    fi
    if [[ "$ENABLE_SSH" -eq 1 ]]; then
      printf 'SSH (key login only, listens on your network):\n'
      printf '  ssh -p %s <phone-wifi-ip>\n' "$SSH_PORT"
      printf '\n'
    fi
    printf 'Runtime paths:\n'
    printf '  bootstrap log: %s\n' "$LOG_FILE"
    printf '  state file:    %s\n' "$STATE_FILE"
    printf '  backups:       %s\n' "$BACKUP_ROOT"
    if [[ "$ENABLE_MONITORING" -eq 1 ]]; then
      printf '  scripts:       %s\n' "$SCRIPTS_DIR"
    else
      printf '  scripts:       monitoring scripts not generated in this run\n'
    fi
    summary_boot_hook_line
    printf '\n'
    printf 'Android reality check:\n'
    printf '  Termux can supervise services, but Android can still stop apps, kill background\n'
    printf '  work, lose network, or run out of battery. This is a lightweight Android service\n'
    printf '  environment, not a VPS or uptime guarantee.\n'
  } | tee -a "$LOG_FILE"
}

# Coordinates validation, dry-run exit, real-run setup, traps, provisioning steps, and final summary.
main() {
  parse_args "$@"
  validate_config

  if [[ "$DRY_RUN" -eq 1 ]]; then
    print_dry_run
    exit 0
  fi

  require_termux_or_fail
  ssh_preflight
  init_logging
  trap on_error ERR INT
  trap cleanup_temp_files EXIT

  info "Starting General Purpose Termux Kit bootstrap."
  info "Log file: ${LOG_FILE}"

  install_packages
  configure_termux_properties
  configure_bashrc
  handle_existing_ssh
  setup_ssh
  setup_nginx
  setup_node_api
  generate_monitoring_scripts
  generate_boot_hook
  write_state_json
  final_summary
}

main "$@"
