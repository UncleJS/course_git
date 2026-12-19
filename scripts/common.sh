#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 UncleJS
#
# common.sh — shared names and helpers sourced by every course lab script.
# Source it, don't run it: running it directly only prints this note.
# See scripts/README.md for full documentation.

set -euo pipefail

# ---------------------------------------------------------------------------
# Paths
# ---------------------------------------------------------------------------
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ENV_FILE="${REPO_ROOT}/.env"
ENV_EXAMPLE="${REPO_ROOT}/.env.example"
QUADLET_SRC="${REPO_ROOT}/quadlet"
QUADLET_DEST="${HOME}/.config/containers/systemd"
RUNNER_BUILD_DIR="${REPO_ROOT}/containers/runner"

# Repo-local state (gitignored): what install/build pulled or built, and
# whether install.sh turned on lingering. uninstall.sh uses it to remove
# only what the lab added, and --purge --remove-quadlets deletes it.
STATE_DIR="${REPO_ROOT}/.state"
IMAGES_STATE="${STATE_DIR}/images"
LINGER_MARKER="${STATE_DIR}/linger-enabled-by-install"
PAUSE_MARKER="${STATE_DIR}/pause-image-created-by-lab"

# ---------------------------------------------------------------------------
# Shared names. Everything the repo creates is named course-git-* and/or
# carries the label below, so uninstall.sh can find all of it.
# ---------------------------------------------------------------------------
PROJECT_PREFIX="course-git"
PROJECT_LABEL="io.unclejs.project=course-git"

POD_NAME="course-git-pod"
FORGEJO_CONTAINER="course-git-forgejo"
RUNNER_CONTAINER="course-git-runner"
CONTAINERS=("$FORGEJO_CONTAINER" "$RUNNER_CONTAINER")
VOLUMES=("course-git-forgejo-data" "course-git-runner-data")
FORGEJO_VOLUME="course-git-forgejo-data"
RUNNER_BUILT_IMAGE="localhost/course-git-runner:latest"

# Quadlet unit files in quadlet/. The runner set is installed only with
# install.sh --with-runner (or once it is already installed).
CORE_UNIT_FILES=("course-git-pod.pod" "course-git-forgejo-data.volume" "course-git-forgejo.container")
RUNNER_UNIT_FILES=("course-git-runner-data.volume" "course-git-runner.build" "course-git-runner.container")
ALL_UNIT_FILES=("${CORE_UNIT_FILES[@]}" "${RUNNER_UNIT_FILES[@]}")

# systemd services Quadlet generates from those files (without ".service").
# NB: a .pod file becomes "<name>-pod", a .volume "<name>-volume", a .build
# "<name>-build".
POD_UNIT="course-git-pod-pod"
FORGEJO_UNIT="course-git-forgejo"
RUNNER_UNIT="course-git-runner"
RUNNER_BUILD_UNIT="course-git-runner-build"
VOLUME_UNITS=("course-git-forgejo-data-volume" "course-git-runner-data-volume")
ALL_SERVICES=("$RUNNER_UNIT" "$FORGEJO_UNIT" "$POD_UNIT" "$RUNNER_BUILD_UNIT" "${VOLUME_UNITS[@]}")

# Defaults, used when .env is missing or a key is unset.
DEFAULT_FORGEJO_HTTP_PORT=1920
DEFAULT_FORGEJO_SSH_PORT=1921
DEFAULT_FORGEJO_IMAGE="codeberg.org/forgejo/forgejo:13"
DEFAULT_RUNNER_IMAGE="data.forgejo.org/forgejo/runner:9"

MIN_PODMAN_MAJOR=5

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

# Running this file directly does nothing useful: say so and stop.
if [ "${BASH_SOURCE[0]}" = "$0" ]; then
    cat <<'EOF'
Usage: . scripts/common.sh   (sourced by the other scripts)

common.sh holds the shared names (pod, services, images, volumes, ports)
and helpers for the course lab scripts. It is not a command.
Run scripts/install.sh, start.sh, stop.sh, restart.sh, build.sh,
rebuild.sh or uninstall.sh instead (each supports -h/--help).
EOF
    exit 0
fi

# The repo path is written into the Quadlet units (EnvironmentFile=, File=).
# systemd treats whitespace, %, quotes and backslashes there specially, so
# refuse such paths early instead of installing broken units.
case "$REPO_ROOT" in
    *[[:space:]]*|*%*|*\"*|*\\*)
        die "The repo path '${REPO_ROOT}' contains a space, %, \" or \\, which systemd unit files cannot use safely. Move or clone the repo to a plain path (e.g. ~/course_git) and run the script from there." ;;
esac

# confirm "Question?" — returns 0 on yes. Honors ASSUME_YES=1 (--yes flags).
# Without a terminal to ask on, the answer is "no".
confirm() {
    if [ "${ASSUME_YES:-0}" = "1" ]; then return 0; fi
    local reply=""
    printf '%s[ ?? ]%s  %s [y/N] ' "$C_WARN" "$C_OFF" "$1"
    read -r reply || true
    case "$reply" in y|Y|yes|YES) return 0 ;; *) return 1 ;; esac
}

# is_uint VALUE — true if VALUE is a non-empty string of digits.
is_uint() { case "${1:-}" in ''|*[!0-9]*) return 1 ;; *) return 0 ;; esac; }

# require_uint NAME VALUE — die unless VALUE is a positive integer.
require_uint() {
    is_uint "$2" && [ "$2" -gt 0 ] || die "$1 must be a positive whole number (got '${2}')."
}

# ---------------------------------------------------------------------------
# Prerequisites
# ---------------------------------------------------------------------------
require_podman() {
    command -v podman >/dev/null 2>&1 \
        || die "podman not found. Install rootless podman (>= ${MIN_PODMAN_MAJOR}.0) first."
    local version major
    version="$(podman --version 2>/dev/null | awk '{print $NF}')"
    major="${version%%.*}"
    is_uint "$major" || die "Could not read the podman version from 'podman --version' (got '${version}')."
    [ "$major" -ge "$MIN_PODMAN_MAJOR" ] \
        || die "podman ${version} is too old: the course needs podman >= ${MIN_PODMAN_MAJOR}.0 (Quadlet .pod/.build units)."
    if [ "$(id -u)" = "0" ]; then
        die "Run the course scripts as your regular user, not as root: the lab is rootless."
    fi
}

require_user_systemd() {
    systemctl --user show-environment >/dev/null 2>&1 \
        || die "No systemd user session ('systemctl --user show-environment' failed). Log in as a regular user (not via 'sudo su')."
}

# require_cmd CMD HINT — die with HINT when CMD is not on PATH.
require_cmd() {
    command -v "$1" >/dev/null 2>&1 || die "'$1' not found on the host. $2"
}

# ---------------------------------------------------------------------------
# .env handling
# ---------------------------------------------------------------------------
# Read one key from .env. NOTE: .env is written in podman env-file syntax
# (everything after '=' is the value, verbatim, no quoting) — so we PARSE the
# keys we need instead of shell-sourcing the file. Prints nothing when the
# file or key is missing.
env_get() {
    [ -f "$ENV_FILE" ] || return 0
    # tr: tolerate a .env saved with Windows (CRLF) line endings.
    sed -n "s/^[[:space:]]*$1=//p" "$ENV_FILE" | tr -d '\r' | tail -n 1
}

# load_env [--optional]
# Load the values the scripts need (ports, image names). Without .env, or
# with an invalid port in it, this dies, unless --optional is given: then
# the defaults are used instead (stop.sh and uninstall.sh must work even
# when .env was deleted or broken).
load_env() {
    local optional=0
    [ "${1:-}" = "--optional" ] && optional=1
    if [ ! -f "$ENV_FILE" ]; then
        [ "$optional" = "1" ] \
            || die ".env not found at ${ENV_FILE}. Run scripts/install.sh first."
        info ".env not found; using the default names, ports and images."
    fi
    FORGEJO_HTTP_PORT="$(env_get FORGEJO_HTTP_PORT)"; : "${FORGEJO_HTTP_PORT:=$DEFAULT_FORGEJO_HTTP_PORT}"
    FORGEJO_SSH_PORT="$(env_get FORGEJO_SSH_PORT)";   : "${FORGEJO_SSH_PORT:=$DEFAULT_FORGEJO_SSH_PORT}"
    FORGEJO_IMAGE="$(env_get FORGEJO_IMAGE)";         : "${FORGEJO_IMAGE:=$DEFAULT_FORGEJO_IMAGE}"
    RUNNER_IMAGE="$(env_get RUNNER_IMAGE)";           : "${RUNNER_IMAGE:=$DEFAULT_RUNNER_IMAGE}"
    if [ "$optional" = "1" ]; then
        if ! is_uint "$FORGEJO_HTTP_PORT"; then
            warn "FORGEJO_HTTP_PORT in .env is not a number ('${FORGEJO_HTTP_PORT}'); using ${DEFAULT_FORGEJO_HTTP_PORT}."
            FORGEJO_HTTP_PORT="$DEFAULT_FORGEJO_HTTP_PORT"
        fi
        if ! is_uint "$FORGEJO_SSH_PORT"; then
            warn "FORGEJO_SSH_PORT in .env is not a number ('${FORGEJO_SSH_PORT}'); using ${DEFAULT_FORGEJO_SSH_PORT}."
            FORGEJO_SSH_PORT="$DEFAULT_FORGEJO_SSH_PORT"
        fi
        return 0
    fi
    require_uint FORGEJO_HTTP_PORT "$FORGEJO_HTTP_PORT"
    require_uint FORGEJO_SSH_PORT "$FORGEJO_SSH_PORT"
}

# random_secret — a random alphanumeric string of up to 64 characters
# (48 random bytes, base64-encoded = 64 characters, minus any "/" and "+").
random_secret() {
    head -c 48 /dev/urandom | base64 | tr -d '\n/+='
}

# Create .env from .env.example if it is missing. For a brand-new forge
# (no data volume yet) a random Forgejo SECRET_KEY is appended. Also adds
# settings that later course versions need to an existing .env.
ensure_env_file() {
    if [ ! -f "$ENV_FILE" ]; then
        cp "$ENV_EXAMPLE" "$ENV_FILE"
        chmod 600 "$ENV_FILE"
        ok "Created ${ENV_FILE} from .env.example"
        if podman volume exists "$FORGEJO_VOLUME" 2>/dev/null; then
            warn "Volume ${FORGEJO_VOLUME} already holds a forge: no new SECRET_KEY written,"
            warn "the forge keeps the key stored in its own app.ini."
        else
            {
                printf '\n# Generated by scripts/install.sh on %s. Keep it secret; never change it\n' \
                    "$(date -u '+%Y-%m-%d %H:%M:%S')"
                printf '# on a forge that already has data.\n'
                printf 'FORGEJO__security__SECRET_KEY=%s\n' "$(random_secret)"
            } >> "$ENV_FILE"
            ok "Generated a random FORGEJO__security__SECRET_KEY in .env"
        fi
    fi
    # Git LFS (Module 15) needs the LFS server; older .env files lack it.
    if ! grep -q '^[[:space:]]*FORGEJO__server__LFS_START_SERVER=' "$ENV_FILE"; then
        chmod 600 "$ENV_FILE"
        printf '\n# Added by scripts/install.sh: serve Git LFS objects (Module 15).\nFORGEJO__server__LFS_START_SERVER=true\n' >> "$ENV_FILE"
        ok "Added FORGEJO__server__LFS_START_SERVER=true to .env (Git LFS, Module 15)"
    fi
}

# ---------------------------------------------------------------------------
# Quadlet helpers
# ---------------------------------------------------------------------------
# Escape a value for the replacement side of a sed s|...|...| command.
sed_escape() {
    printf '%s' "$1" | sed -e 's/[\\&|]/\\&/g'
}

# Substitute @TOKENS@ in a quadlet template and write the result to stdout.
render_unit() {
    local src="$1"
    sed -e "s|@FORGEJO_HTTP_PORT@|$(sed_escape "$FORGEJO_HTTP_PORT")|g" \
        -e "s|@FORGEJO_SSH_PORT@|$(sed_escape "$FORGEJO_SSH_PORT")|g" \
        -e "s|@FORGEJO_IMAGE@|$(sed_escape "$FORGEJO_IMAGE")|g" \
        -e "s|@RUNNER_IMAGE@|$(sed_escape "$RUNNER_IMAGE")|g" \
        -e "s|@ENV_FILE@|$(sed_escape "$ENV_FILE")|g" \
        -e "s|@REPO_ROOT@|$(sed_escape "$REPO_ROOT")|g" \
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

# True once the runner units have been installed (install.sh --with-runner).
# The .build unit is the marker: older course versions installed
# course-git-runner.container on every install, so that file alone says
# nothing about whether the runner was asked for.
runner_installed() { [ -f "${QUADLET_DEST}/course-git-runner.build" ]; }

# remove_legacy_runner_unit — an older install.sh always installed
# course-git-runner.container (without the .build unit). Unless the runner is
# being installed now, stop and remove that leftover unit. The caller
# daemon-reloads (install_units does).
remove_legacy_runner_unit() {
    local legacy="${QUADLET_DEST}/course-git-runner.container"
    [ -f "$legacy" ] && ! runner_installed || return 0
    warn "Found ${legacy} from an older course version (runner not requested)."
    if service_active "$RUNNER_UNIT"; then
        systemctl --user stop "${RUNNER_UNIT}.service" || warn "Could not stop ${RUNNER_UNIT}.service"
    fi
    rm -f "$legacy"
    ok "Removed the old runner unit; install with --with-runner to get the runner back."
}

# installed_unit_files — the repo's unit files currently installed.
installed_unit_files() {
    local unit
    for unit in "${ALL_UNIT_FILES[@]}"; do
        [ -f "${QUADLET_DEST}/${unit}" ] && echo "$unit"
    done
    return 0
}

# validate_unit_dir DIR — run the Quadlet generator in -dryrun mode on DIR
# only (QUADLET_UNIT_DIRS), so unrelated units of yours can neither fail
# nor clutter the check. Prints the generator's output on failure.
validate_unit_dir() {
    local dir="$1" qb out rc=0
    qb="$(quadlet_bin)" || die "Quadlet generator not found (expected /usr/libexec/podman/quadlet). Is podman >= ${MIN_PODMAN_MAJOR}.0 fully installed?"
    out="$(QUADLET_UNIT_DIRS="$dir" "$qb" -dryrun -user 2>&1)" || rc=$?
    # Generator messages are prefixed "quadlet-generator[pid]:"; the rest of
    # the output is the generated units, which may contain any words.
    if [ "$rc" -ne 0 ] || grep -E '^quadlet-generator' <<<"$out" | grep -iE 'error|unsupported|converting|failed' >/dev/null; then
        printf '%s\n' "$out" >&2
        return 1
    fi
    return 0
}

# make_check_dir — a temporary directory inside the repo (gitignored) for
# rendering/validating units. Callers remove it.
make_check_dir() { mktemp -d "${REPO_ROOT}/.quadlet-dryrun.XXXXXX"; }

# install_units FILE... — render the given templates, validate them with the
# generator, and only if that passes copy them into QUADLET_DEST and
# daemon-reload. Dies (installing nothing) when validation fails.
install_units() {
    local tmp unit
    tmp="$(make_check_dir)"
    for unit in "$@"; do
        render_unit "${QUADLET_SRC}/${unit}" > "${tmp}/${unit}"
    done
    if ! validate_unit_dir "$tmp"; then
        rm -rf "$tmp"
        die "Quadlet validation failed for the rendered units (output above). Nothing was installed."
    fi
    ok "Quadlet -dryrun validation passed"
    mkdir -p "$QUADLET_DEST"
    for unit in "$@"; do
        install -m 0644 "${tmp}/${unit}" "${QUADLET_DEST}/${unit}"
        ok "Installed ${QUADLET_DEST}/${unit}"
    done
    rm -rf "$tmp"
    daemon_reload
    ok "systemd user daemon reloaded"
}

# validate_installed_units — validate the repo's installed unit copies.
validate_installed_units() {
    local tmp unit rc=0
    tmp="$(make_check_dir)"
    while IFS= read -r unit; do
        cp "${QUADLET_DEST}/${unit}" "${tmp}/${unit}"
    done < <(installed_unit_files)
    validate_unit_dir "$tmp" || rc=1
    rm -rf "$tmp"
    return "$rc"
}

daemon_reload()  { systemctl --user daemon-reload; }
unit_exists()    { systemctl --user cat "$1.service" >/dev/null 2>&1; }
service_active() { systemctl --user is-active --quiet "$1.service"; }

# ---------------------------------------------------------------------------
# State: images the lab pulled or built
# ---------------------------------------------------------------------------
# lab_evidence — true if the lab is (partly) installed already: course-git
# unit files, volumes, containers or pods exist. Used to recognise a lab
# installed by an older course version, which kept no .state/ records.
lab_evidence() {
    local f
    for f in "${QUADLET_DEST}/${PROJECT_PREFIX}-"*; do
        [ -e "$f" ] && return 0
    done
    grep "^${PROJECT_PREFIX}-" <<<"$(podman volume ls --format '{{.Name}}' 2>/dev/null)" >/dev/null && return 0
    grep "^${PROJECT_PREFIX}-" <<<"$(podman ps -a --format '{{.Names}}' 2>/dev/null)" >/dev/null && return 0
    grep "^${PROJECT_PREFIX}-" <<<"$(podman pod ls --format '{{.Name}}' 2>/dev/null)" >/dev/null && return 0
    return 1
}

# pause_images — the local pod infra images podman builds on first pod use.
pause_images() {
    podman images --format '{{.Repository}}:{{.Tag}}' 2>/dev/null \
        | grep '^localhost/podman-pause:' || true
}

# ensure_state — create .state/ and the (possibly empty) images list. Once
# the list exists, uninstall.sh removes only the images recorded in it.
# Created for the first time:
#  - over a lab from an older course version (lab_evidence): the current
#    Forgejo/runner images, if present, were most likely pulled by that
#    lab, so they are recorded;
#  - on a fresh host without any localhost/podman-pause image: the lab's
#    pod will make podman build one, so a marker says the lab created it.
ensure_state() {
    [ -f "$IMAGES_STATE" ] && return 0
    local image
    mkdir -p "$STATE_DIR"
    : > "$IMAGES_STATE"
    if lab_evidence; then
        for image in "${FORGEJO_IMAGE:-}" "${RUNNER_IMAGE:-}"; do
            if [ -n "$image" ] && podman image exists "$image"; then
                printf '%s\n' "$image" >> "$IMAGES_STATE"
                info "Existing lab found: recorded ${image} as pulled by the lab."
            fi
        done
    elif [ -z "$(pause_images)" ]; then
        : > "$PAUSE_MARKER"
    fi
}

# record_image IMAGE — remember that the lab pulled or built IMAGE.
record_image() {
    ensure_state
    grep -qxF -- "$1" "$IMAGES_STATE" || printf '%s\n' "$1" >> "$IMAGES_STATE"
}

# record_if_missing IMAGE — IMAGE is not on the host yet, so whoever fetches
# it next (us, or systemd/Quadlet when a service starts) does so for the lab.
record_if_missing() {
    podman image exists "$1" || record_image "$1"
}

# recorded_images — print the recorded images, one per line.
recorded_images() {
    [ -f "$IMAGES_STATE" ] || return 0
    grep -v '^[[:space:]]*$' "$IMAGES_STATE" || true
}

# ---------------------------------------------------------------------------
# Images
# ---------------------------------------------------------------------------
# pull_image IMAGE [always] — pull IMAGE unless it is present (or "always").
# Records IMAGE only when it was not on the host before, so images that
# other projects already had are never removed by uninstall.sh.
pull_image() {
    local image="$1" policy="${2:-missing}"
    if [ "$policy" != "always" ] && podman image exists "$image"; then
        info "Image present: ${image} (use --pull-always to refresh)"
        return 0
    fi
    record_if_missing "$image"
    info "Pulling ${image} ..."
    podman pull "$image"
}

# build_runner_image [always] — build localhost/course-git-runner:latest with
# the same Containerfile, base image and labels as quadlet/course-git-runner.build.
build_runner_image() {
    local pull="missing"
    [ "${1:-}" = "always" ] && pull="always"
    info "Building ${RUNNER_BUILT_IMAGE} (base ${RUNNER_IMAGE}) ..."
    record_if_missing "$RUNNER_IMAGE"
    record_image "$RUNNER_BUILT_IMAGE"
    podman build \
        --pull="$pull" \
        --tag "$RUNNER_BUILT_IMAGE" \
        --label "$PROJECT_LABEL" \
        --build-arg "RUNNER_IMAGE=${RUNNER_IMAGE}" \
        --file "${RUNNER_BUILD_DIR}/Containerfile" \
        "$RUNNER_BUILD_DIR"
    ok "Built ${RUNNER_BUILT_IMAGE}"
}

# check_runner_registration — read-only look at the runner's registration in
# its volume (via podman unshare, as the files belong to the container user).
# Older course versions registered against http://localhost:3000; warn when
# the recorded address is not the current Forgejo URL.
check_runner_registration() {
    local vol="course-git-runner-data" mp addr want
    podman volume exists "$vol" 2>/dev/null || return 0
    mp="$(podman volume inspect --format '{{.Mountpoint}}' "$vol" 2>/dev/null)" || return 0
    addr="$(podman unshare cat "${mp}/.runner" 2>/dev/null \
                | sed -n 's/.*"address"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1 || true)"
    [ -n "$addr" ] || return 0
    want="$(forgejo_url)"
    if [ "${addr%/}" != "$want" ]; then
        warn "The runner is registered against ${addr}, but Forgejo is now at ${want}."
        warn "Register it again (see scripts/README.md, 'Runner registered against an old address')."
    fi
}

# ---------------------------------------------------------------------------
# Forgejo
# ---------------------------------------------------------------------------
forgejo_url() { echo "http://localhost:${FORGEJO_HTTP_PORT}"; }

# Wait until Forgejo's health endpoint answers, or time out. Ports are bound
# to 127.0.0.1, so poll that address directly.
wait_for_forgejo() {
    local timeout="${1:-90}" waited=0
    local health="http://127.0.0.1:${FORGEJO_HTTP_PORT}/api/healthz"
    require_uint "--timeout" "$timeout"
    require_cmd curl "The health wait needs curl on the host; install it or use --no-wait."
    info "Waiting up to ${timeout}s for Forgejo at ${health} ..."
    while [ "$waited" -lt "$timeout" ]; do
        if curl -fsS --max-time 2 "$health" >/dev/null 2>&1; then
            ok "Forgejo is up: $(forgejo_url)"
            return 0
        fi
        sleep 2; waited=$((waited + 2))
    done
    warn "Forgejo did not answer within ${timeout}s. Check: journalctl --user -u ${FORGEJO_UNIT} -e"
    return 1
}
