#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 UncleJS
#
# install.sh — install the course lab stack (Quadlet units, images).
# See scripts/README.md for full documentation.

set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "${SCRIPT_DIR}/common.sh"
cd "$REPO_ROOT"

usage() {
    cat <<'EOF'
Usage: scripts/install.sh [options]

Install the course-git lab environment:
  1. verify rootless podman >= 5.0 and a systemd user session
  2. create repo-local .env from .env.example (if missing), with a random
     Forgejo SECRET_KEY for a new forge
  3. render the quadlet templates (@TOKENS@ -> .env values), validate them
     with the Quadlet generator (-dryrun; install fails if they don't
     validate), install them into ~/.config/containers/systemd/ and
     daemon-reload. Named volumes are Quadlet .volume units: systemd
     creates them on first start.
  4. pull the Forgejo image (skipped when already present)
  5. with --with-runner: pull the runner base image and build the course
     runner image (localhost/course-git-runner:latest)

Images the lab pulls or builds (not ones already on the host) are recorded
in the repo-local, gitignored .state/images, so uninstall.sh removes only
those.

Options:
  --with-runner   Also install the Forgejo Actions runner units and build
                  its image (Module 13). Once installed, later runs keep the
                  runner units up to date even without this flag.
  --no-pull       Skip pulling and building images (units only). Missing
                  images are pulled/built when the services first start.
  --linger        Enable systemd lingering so the pod survives logout. If
                  this turns it on, a marker in .state/ lets
                  uninstall.sh --remove-quadlets turn it off again.
  -h, --help      Show this help.
EOF
}

WITH_RUNNER=0 NO_PULL=0 LINGER=0
while [ $# -gt 0 ]; do
    case "$1" in
        --with-runner) WITH_RUNNER=1 ;;
        --no-pull)     NO_PULL=1 ;;
        --linger)      LINGER=1 ;;
        -h|--help)     usage; exit 0 ;;
        *) die "Unknown option: $1 (see --help)" ;;
    esac
    shift
done

require_podman
require_user_systemd
command -v curl >/dev/null 2>&1 \
    || warn "curl not found on the host: start.sh's health wait needs it (or use start.sh --no-wait)."

# Runner units: on request, or keep them current if already installed.
if [ "$WITH_RUNNER" = "0" ] && runner_installed; then
    info "Runner units already installed; updating them too."
    WITH_RUNNER=1
fi
# An older course version installed the runner .container unit every time;
# drop it unless the runner is wanted (install_units daemon-reloads below).
[ "$WITH_RUNNER" = "1" ] || remove_legacy_runner_unit

# -- .env --------------------------------------------------------------------
ensure_env_file
load_env
ensure_state

# -- Quadlet units (render -> validate -> install -> daemon-reload) -----------
UNITS=("${CORE_UNIT_FILES[@]}")
[ "$WITH_RUNNER" = "1" ] && UNITS+=("${RUNNER_UNIT_FILES[@]}")
install_units "${UNITS[@]}"

# -- Images --------------------------------------------------------------------
if [ "$NO_PULL" = "0" ]; then
    pull_image "$FORGEJO_IMAGE"
    if [ "$WITH_RUNNER" = "1" ]; then
        pull_image "$RUNNER_IMAGE"
        build_runner_image
    fi
else
    info "--no-pull: skipping image pulls and builds"
    # systemd fetches missing images on first start: they are the lab's too.
    record_if_missing "$FORGEJO_IMAGE"
    if [ "$WITH_RUNNER" = "1" ]; then
        record_if_missing "$RUNNER_IMAGE"
        record_image "$RUNNER_BUILT_IMAGE"
    fi
fi

check_runner_registration

# -- Lingering -------------------------------------------------------------------
if [ "$LINGER" = "1" ]; then
    if [ "$(loginctl show-user "$(id -un)" -p Linger --value 2>/dev/null || true)" = "yes" ]; then
        info "Lingering was already enabled for $(id -un); left as it is."
    else
        loginctl enable-linger "$(id -un)"
        : > "$LINGER_MARKER"
        ok "Lingering enabled: user services keep running after logout"
    fi
fi

echo
ok "Install complete."
info "Next: scripts/start.sh   then open $(forgejo_url)"
if [ "$WITH_RUNNER" = "1" ]; then
    info "Runner (Module 13): register it, then systemctl --user start ${RUNNER_UNIT}"
fi
