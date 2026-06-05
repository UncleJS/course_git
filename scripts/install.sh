#!/usr/bin/env bash
# install.sh — install the course lab stack (Quadlet units, volumes, images).
# See scripts/README.md for full documentation.

. "$(dirname "$0")/lib.sh"

usage() {
    cat <<'EOF'
Usage: scripts/install.sh [options]

Install the course-git lab environment:
  1. verify podman + systemd user session
  2. create repo-local .env from .env.example (if missing)
  3. render quadlet templates (@TOKENS@ -> .env values) into
     ~/.config/containers/systemd/ and daemon-reload
  4. create named volumes
  5. pull container images

Options:
  --with-runner   Also pull the Forgejo Actions runner image (Module 13).
  --no-pull       Skip pulling images (units/volumes only).
  --linger        Enable systemd lingering so the pod survives logout.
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

# -- .env --------------------------------------------------------------------
ensure_env_file
load_env

# -- Quadlet units -------------------------------------------------------------
mkdir -p "$QUADLET_DEST"
for unit in "${UNIT_FILES[@]}"; do
    render_unit "${QUADLET_SRC}/${unit}" > "${QUADLET_DEST}/${unit}"
    ok "Installed ${QUADLET_DEST}/${unit}"
done
daemon_reload
ok "systemd user daemon reloaded"

# -- Validate generated units --------------------------------------------------
if QB="$(quadlet_bin)"; then
    if "$QB" -dryrun -user >/dev/null 2>&1; then
        ok "Quadlet -dryrun validation passed"
    else
        warn "Quadlet -dryrun reported problems; inspect with: $QB -dryrun -user"
    fi
else
    warn "quadlet binary not found for -dryrun validation; skipping"
fi

# -- Named volumes -------------------------------------------------------------
for vol in "${VOLUMES[@]}"; do
    if podman volume exists "$vol"; then
        info "Volume ${vol} already exists"
    else
        podman volume create "$vol" >/dev/null
        ok "Created named volume ${vol}"
    fi
done

# -- Images --------------------------------------------------------------------
if [ "$NO_PULL" = "0" ]; then
    info "Pulling ${FORGEJO_IMAGE} ..."
    podman pull "$FORGEJO_IMAGE"
    if [ "$WITH_RUNNER" = "1" ]; then
        info "Pulling ${RUNNER_IMAGE} ..."
        podman pull "$RUNNER_IMAGE"
    fi
else
    info "--no-pull: skipping image pulls"
fi

# -- Lingering -------------------------------------------------------------------
if [ "$LINGER" = "1" ]; then
    loginctl enable-linger "$USER"
    ok "Lingering enabled: user services keep running after logout"
fi

echo
ok "Install complete."
info "Next: scripts/start.sh   then open $(forgejo_url)"
