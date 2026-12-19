#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 UncleJS
#
# stop.sh — stop the course pod. All data persists in named volumes.
# See scripts/README.md for full documentation.

set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "${SCRIPT_DIR}/common.sh"
cd "$REPO_ROOT"

usage() {
    cat <<'EOF'
Usage: scripts/stop.sh [options]

Stops the course-git pod (and every container in it, including the runner if
it was started). Nothing is removed: named volumes keep all Forgejo data, and
scripts/start.sh brings everything back exactly as it was. Works without
.env, and is a no-op when nothing is installed or running.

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

if ! unit_exists "$POD_UNIT"; then
    [ "$QUIET" = "1" ] || info "Units not installed; nothing to stop."
    exit 0
fi

# Runner first (it Requires= Forgejo), then the pod, which takes Forgejo down.
if unit_exists "$RUNNER_UNIT"; then
    systemctl --user stop "${RUNNER_UNIT}.service" || warn "Could not stop ${RUNNER_UNIT}"
fi
systemctl --user stop "${POD_UNIT}.service" || die "Could not stop ${POD_UNIT}: see journalctl --user -u ${POD_UNIT} -e"

if [ "$QUIET" = "0" ]; then
    ok "Pod stopped. Data persists in named volumes: ${VOLUMES[*]}"
    info "Bring it back with scripts/start.sh"
fi
