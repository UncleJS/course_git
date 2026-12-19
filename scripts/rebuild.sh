#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 UncleJS
#
# rebuild.sh — re-render the units, build (validate / refresh images /
# rebuild the runner image), then restart the stack.
# See scripts/README.md for full documentation.

set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "${SCRIPT_DIR}/common.sh"
cd "$REPO_ROOT"

usage() {
    cat <<'EOF'
Usage: scripts/rebuild.sh [options]

Re-renders the Quadlet units from quadlet/ + .env (so config changes take
effect), validates and installs them and reloads systemd, then runs
build.sh and restarts the pod so containers come back on the refreshed
images/config. A runner that was running is started again. Data in named
volumes is untouched.

Options:
  --pull-always   Forwarded to build.sh: always pull images.
  --no-restart    Re-render units + build, but leave the running stack alone.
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

unit_exists "$POD_UNIT" || [ -f "${QUADLET_DEST}/${CORE_UNIT_FILES[0]}" ] \
    || die "Units not installed. Run scripts/install.sh first."

# Re-render units first, so .env/template changes land in the installed
# copies before build.sh validates them and builds.
UNITS=("${CORE_UNIT_FILES[@]}")
if runner_installed; then
    UNITS+=("${RUNNER_UNIT_FILES[@]}")
else
    remove_legacy_runner_unit
fi
install_units "${UNITS[@]}"

"${SCRIPT_DIR}/build.sh" "${BUILD_ARGS[@]}"
check_runner_registration

if [ "$NO_RESTART" = "1" ]; then
    info "--no-restart: done. Apply later with scripts/restart.sh."
    exit 0
fi

"${SCRIPT_DIR}/restart.sh"
