#!/usr/bin/env bash
# start.sh — start the course pod and wait for Forgejo to answer.
# See scripts/README.md for full documentation.

. "$(dirname "$0")/lib.sh"

usage() {
    cat <<'EOF'
Usage: scripts/start.sh [options]

Starts the course-git pod via systemd. The Forgejo container is pulled up
with the pod; the Actions runner stays down unless you start it yourself
(Module 13).

Options:
  --no-wait        Return immediately; don't wait for the health endpoint.
  --timeout <s>    Seconds to wait for Forgejo health (default 90).
  -h, --help       Show this help.
EOF
}

NO_WAIT=0 TIMEOUT=90
while [ $# -gt 0 ]; do
    case "$1" in
        --no-wait)  NO_WAIT=1 ;;
        --timeout)  shift; TIMEOUT="${1:?--timeout needs a value}" ;;
        -h|--help)  usage; exit 0 ;;
        *) die "Unknown option: $1 (see --help)" ;;
    esac
    shift
done

require_podman
require_user_systemd
load_env

unit_exists "$POD_UNIT" || die "Units not installed. Run scripts/install.sh first."

info "Starting ${POD_UNIT} ..."
systemctl --user start "${POD_UNIT}"

if [ "$NO_WAIT" = "1" ]; then
    ok "Start requested (--no-wait). Forge will be at $(forgejo_url) shortly."
    exit 0
fi

wait_for_forgejo "$TIMEOUT"

echo
ok "Lab environment is running."
info "Web UI : $(forgejo_url)"
info "SSH    : ssh://git@localhost:${FORGEJO_SSH_PORT}"
info "Logs   : journalctl --user -u ${FORGEJO_UNIT} -f"
