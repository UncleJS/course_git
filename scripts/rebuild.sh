#!/usr/bin/env bash
# rebuild.sh — build (refresh images / validate units) then restart the stack.
# See scripts/README.md for full documentation.

. "$(dirname "$0")/lib.sh"

usage() {
    cat <<'EOF'
Usage: scripts/rebuild.sh [options]

Runs build.sh, re-renders the Quadlet units from quadlet/ + .env (so config
changes take effect), then restarts the pod so containers come back on the
refreshed images/config. Data in named volumes is untouched.

Options:
  --pull-always   Forwarded to build.sh: always pull images.
  --no-restart    Build + re-render units, but leave the running stack alone.
  -h, --help      Show this help.
EOF
}

BUILD_ARGS=() NO_RESTART=0
while [ $# -gt 0 ]; do
    case "$1" in
        --pull-always) BUILD_ARGS+=("--pull-always") ;;
        --no-restart)  NO_RESTART=1 ;;
        -h|--help)     usage; exit 0 ;;
        *) die "Unknown option: $1 (see --help)" ;;
    esac
    shift
done

require_podman
require_user_systemd
load_env

"$(dirname "$0")/build.sh" "${BUILD_ARGS[@]}"

# Re-render units so .env/template changes land in the installed copies.
for unit in "${UNIT_FILES[@]}"; do
    render_unit "${QUADLET_SRC}/${unit}" > "${QUADLET_DEST}/${unit}"
done
daemon_reload
ok "Quadlet units re-rendered and daemon reloaded"

if [ "$NO_RESTART" = "1" ]; then
    info "--no-restart: done. Apply later with scripts/restart.sh."
    exit 0
fi

"$(dirname "$0")/restart.sh"
