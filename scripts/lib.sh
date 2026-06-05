#!/usr/bin/env bash
# lib.sh — shared helpers sourced by every course management script.
# Not executable on purpose: source it, don't run it.

set -euo pipefail

# ---------------------------------------------------------------------------
# Paths & constants
# ---------------------------------------------------------------------------
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ENV_FILE="${REPO_ROOT}/.env"
ENV_EXAMPLE="${REPO_ROOT}/.env.example"
QUADLET_SRC="${REPO_ROOT}/quadlet"
QUADLET_DEST="${HOME}/.config/containers/systemd"

# NB: Quadlet generates "<name>-pod.service" from a .pod file
POD_UNIT="course-git-pod-pod"
FORGEJO_UNIT="course-git-forgejo"
RUNNER_UNIT="course-git-runner"

UNIT_FILES=("course-git-pod.pod" "course-git-forgejo.container" "course-git-runner.container")
VOLUMES=("course-git-forgejo-data" "course-git-runner-data")

# ---------------------------------------------------------------------------
# Output helpers (colors only when stdout is a TTY)
# ---------------------------------------------------------------------------
if [ -t 1 ]; then
    C_INFO=$'\033[1;34m'; C_OK=$'\033[1;32m'; C_WARN=$'\033[1;33m'; C_ERR=$'\033[1;31m'; C_OFF=$'\033[0m'
else
    C_INFO=""; C_OK=""; C_WARN=""; C_ERR=""; C_OFF=""
fi

info()  { printf '%s[info]%s  %s\n' "$C_INFO" "$C_OFF" "$*"; }
ok()    { printf '%s[ ok ]%s  %s\n' "$C_OK"   "$C_OFF" "$*"; }
warn()  { printf '%s[warn]%s  %s\n' "$C_WARN" "$C_OFF" "$*" >&2; }
die()   { printf '%s[fail]%s  %s\n' "$C_ERR"  "$C_OFF" "$*" >&2; exit 1; }

# confirm "Question?" — returns 0 on yes. Honors ASSUME_YES=1 (--yes flags).
confirm() {
    if [ "${ASSUME_YES:-0}" = "1" ]; then return 0; fi
    local reply
    printf '%s[ ?? ]%s  %s [y/N] ' "$C_WARN" "$C_OFF" "$1"
    read -r reply
    case "$reply" in y|Y|yes|YES) return 0 ;; *) return 1 ;; esac
}

# ---------------------------------------------------------------------------
# Environment / prerequisites
# ---------------------------------------------------------------------------
require_podman() {
    command -v podman >/dev/null 2>&1 || die "podman not found. Install podman (>= 4.4) first."
}

require_user_systemd() {
    systemctl --user show-environment >/dev/null 2>&1 \
        || die "No systemd user session. Log in as a regular user (not via 'sudo su')."
}

# Read one key from .env. NOTE: .env is written in podman env-file syntax
# (everything after '=' is the value, verbatim, no quoting) — so we PARSE the
# keys we need instead of shell-sourcing the file.
env_get() {
    sed -n "s/^[[:space:]]*$1=//p" "$ENV_FILE" | tail -1
}

# Load the handful of values the scripts need (ports, image names).
load_env() {
    [ -f "$ENV_FILE" ] || die ".env not found at ${ENV_FILE}. Run scripts/install.sh first."
    FORGEJO_HTTP_PORT="$(env_get FORGEJO_HTTP_PORT)"; : "${FORGEJO_HTTP_PORT:=1920}"
    FORGEJO_SSH_PORT="$(env_get FORGEJO_SSH_PORT)";   : "${FORGEJO_SSH_PORT:=1921}"
    FORGEJO_IMAGE="$(env_get FORGEJO_IMAGE)";         : "${FORGEJO_IMAGE:=codeberg.org/forgejo/forgejo:13}"
    RUNNER_IMAGE="$(env_get RUNNER_IMAGE)";           : "${RUNNER_IMAGE:=data.forgejo.org/forgejo/runner:9}"
}

ensure_env_file() {
    if [ ! -f "$ENV_FILE" ]; then
        cp "$ENV_EXAMPLE" "$ENV_FILE"
        ok "Created ${ENV_FILE} from .env.example — review it before going to production-like use."
    fi
}

# ---------------------------------------------------------------------------
# Quadlet helpers
# ---------------------------------------------------------------------------
# Substitute @TOKENS@ in a quadlet template and write the result to stdout.
render_unit() {
    local src="$1"
    sed -e "s|@FORGEJO_HTTP_PORT@|${FORGEJO_HTTP_PORT}|g" \
        -e "s|@FORGEJO_SSH_PORT@|${FORGEJO_SSH_PORT}|g" \
        -e "s|@FORGEJO_IMAGE@|${FORGEJO_IMAGE}|g" \
        -e "s|@RUNNER_IMAGE@|${RUNNER_IMAGE}|g" \
        -e "s|@ENV_FILE@|${ENV_FILE}|g" \
        "$src"
}

# Locate the quadlet generator binary for -dryrun validation (path varies).
quadlet_bin() {
    local candidate
    for candidate in /usr/libexec/podman/quadlet /usr/lib/podman/quadlet; do
        [ -x "$candidate" ] && { echo "$candidate"; return 0; }
    done
    return 1
}

daemon_reload() { systemctl --user daemon-reload; }

unit_exists()  { systemctl --user cat "$1.service" >/dev/null 2>&1; }

forgejo_url()  { echo "http://localhost:${FORGEJO_HTTP_PORT}"; }

# Wait until Forgejo's health endpoint answers, or time out.
wait_for_forgejo() {
    local timeout="${1:-90}" waited=0
    info "Waiting up to ${timeout}s for Forgejo at $(forgejo_url)/api/healthz ..."
    while [ "$waited" -lt "$timeout" ]; do
        if curl -fsS --max-time 2 "$(forgejo_url)/api/healthz" >/dev/null 2>&1; then
            ok "Forgejo is up: $(forgejo_url)"
            return 0
        fi
        sleep 2; waited=$((waited + 2))
    done
    warn "Forgejo did not answer within ${timeout}s. Check: journalctl --user -u ${FORGEJO_UNIT} -e"
    return 1
}
