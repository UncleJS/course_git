#!/usr/bin/env bash
# stop.sh — stop the course pod. All data persists in named volumes.
# See scripts/README.md for full documentation.

. "$(dirname "$0")/lib.sh"

usage() {
    cat <<'EOF'
Usage: scripts/stop.sh [options]

Stops the course-git pod (and every container in it, including the runner if
it was started). Nothing is removed: named volumes keep all Forgejo data, and
scripts/start.sh brings everything back exactly as it was.

Options:
  --quiet      Suppress informational output (errors still print).
  -h, --help   Show this help.
EOF
}

QUIET=0
while [ $# -gt 0 ]; do
    case "$1" in
        --quiet)   QUIET=1 ;;
        -h|--help) usage; exit 0 ;;
        *) die "Unknown option: $1 (see --help)" ;;
    esac
    shift
done

require_podman
require_user_systemd
load_env

unit_exists "$POD_UNIT" || die "Units not installed. Nothing to stop."

systemctl --user stop "${POD_UNIT}" 2>/dev/null || true

if [ "$QUIET" = "0" ]; then
    ok "Pod stopped. Data persists in named volumes: ${VOLUMES[*]}"
    info "Bring it back with scripts/start.sh"
fi
