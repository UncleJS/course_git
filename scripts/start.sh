#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 UncleJS
#
# start.sh — start the course pod and wait for Forgejo to answer.
# See scripts/README.md for full documentation.

set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "${SCRIPT_DIR}/common.sh"
cd "$REPO_ROOT"

usage() {
    cat <<'EOF'
Usage: scripts/start.sh [options]

Starts the course-git pod via systemd. The Forgejo container is pulled up
with the pod; the Actions runner stays down unless you start it yourself
(Module 13: systemctl --user start course-git-runner).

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
require_uint "--timeout" "$TIMEOUT"

require_podman
require_user_systemd
load_env
[ "$NO_WAIT" = "1" ] || require_cmd curl "The health wait needs curl on the host; install it or use --no-wait."

unit_exists "$POD_UNIT" || die "Units not installed. Run scripts/install.sh first."

# Images missing now are pulled/built by systemd on start: record them as
# the lab's so uninstall.sh may remove them later (only if a record exists).
if [ -f "$IMAGES_STATE" ]; then
    record_if_missing "$FORGEJO_IMAGE"
    if runner_installed; then
        record_if_missing "$RUNNER_IMAGE"
        record_if_missing "$RUNNER_BUILT_IMAGE"
    fi
fi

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
# restart.sh sets COURSE_GIT_NO_RUNNER_HINT=1: it restarts the runner itself
# and reports its state afterwards.
if [ "${COURSE_GIT_NO_RUNNER_HINT:-0}" != "1" ] && runner_installed && ! service_active "$RUNNER_UNIT"; then
    info "Runner : installed, not running (Module 13: systemctl --user start ${RUNNER_UNIT})"
fi
