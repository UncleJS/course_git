#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 UncleJS
#
# restart.sh — stop + start the course pod with a health wait.
# See scripts/README.md for full documentation.

set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "${SCRIPT_DIR}/common.sh"
cd "$REPO_ROOT"

usage() {
    cat <<'EOF'
Usage: scripts/restart.sh [options]

Stops the pod, starts it again, and waits for Forgejo to answer. Equivalent
to scripts/stop.sh followed by scripts/start.sh. If the Actions runner was
running before, it is started again afterwards.

Options:
  --no-wait        Don't wait for the health endpoint after starting.
  --timeout <s>    Seconds to wait for Forgejo health (default 90).
  -h, --help       Show this help.
EOF
}

START_ARGS=()
while [ $# -gt 0 ]; do
    case "$1" in
        --no-wait)  START_ARGS+=("--no-wait") ;;
        --timeout)  shift; require_uint "--timeout" "${1:-}"; START_ARGS+=("--timeout" "$1") ;;
        -h|--help)  usage; exit 0 ;;
        *) die "Unknown option: $1 (see --help)" ;;
    esac
    shift
done

require_podman
require_user_systemd

RUNNER_WAS_ACTIVE=0
service_active "$RUNNER_UNIT" && RUNNER_WAS_ACTIVE=1

"${SCRIPT_DIR}/stop.sh" --quiet
rc=0
COURSE_GIT_NO_RUNNER_HINT=1 "${SCRIPT_DIR}/start.sh" "${START_ARGS[@]}" || rc=$?

if [ "$RUNNER_WAS_ACTIVE" = "1" ]; then
    info "Starting ${RUNNER_UNIT} again (it was running before) ..."
    if systemctl --user start "${RUNNER_UNIT}.service"; then
        ok "Runner started"
    else
        warn "Could not start ${RUNNER_UNIT}: journalctl --user -u ${RUNNER_UNIT} -e"
        rc=1
    fi
elif runner_installed; then
    if service_active "$RUNNER_UNIT"; then
        info "Runner : running"
    else
        info "Runner : installed, not running (Module 13: systemctl --user start ${RUNNER_UNIT})"
    fi
fi
exit "$rc"
