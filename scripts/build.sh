#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 UncleJS
#
# build.sh — validate the installed Quadlet units, refresh the pulled images
# and (re)build the course runner image.
# See scripts/README.md for full documentation.

set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "${SCRIPT_DIR}/common.sh"
cd "$REPO_ROOT"

usage() {
    cat <<'EOF'
Usage: scripts/build.sh [options]

"Build" for this stack means:
  1. validate that the installed course-git Quadlet units generate cleanly
  2. pull the Forgejo image if missing (or always, with --pull-always)
  3. if the runner is installed (install.sh --with-runner): pull its base
     image the same way and build localhost/course-git-runner:latest from
     containers/runner/Containerfile

New images are used once the stack restarts (scripts/rebuild.sh does both).

Options:
  --pull-always   Pull images even if the same tag is already present
                  (picks up re-tagged upstream updates); the runner build
                  also re-pulls its base image.
  --check-only    Validate units only; do not touch images.
  -h, --help      Show this help.
EOF
}

PULL_ALWAYS=0 CHECK_ONLY=0
while [ $# -gt 0 ]; do
    case "$1" in
        --pull-always) PULL_ALWAYS=1 ;;
        --check-only)  CHECK_ONLY=1 ;;
        -h|--help)     usage; exit 0 ;;
        *) die "Unknown option: $1 (see --help)" ;;
    esac
    shift
done

require_podman
require_user_systemd
load_env

# -- Validate installed units ----------------------------------------------------
for unit in "${CORE_UNIT_FILES[@]}"; do
    [ -f "${QUADLET_DEST}/${unit}" ] || die "${unit} not installed. Run scripts/install.sh first."
done

info "Validating the installed course-git Quadlet units (-dryrun) ..."
validate_installed_units || die "Quadlet validation failed (output above)"
ok "Quadlet validation passed"

[ "$CHECK_ONLY" = "1" ] && { ok "Check-only run complete."; exit 0; }

# -- Images -------------------------------------------------------------------------
POLICY="missing"
[ "$PULL_ALWAYS" = "1" ] && POLICY="always"

pull_image "$FORGEJO_IMAGE" "$POLICY"
if runner_installed; then
    pull_image "$RUNNER_IMAGE" "$POLICY"
    build_runner_image "$POLICY"
else
    info "Runner not installed; skipping the runner image (install.sh --with-runner adds it)."
fi

ok "Build complete. If the stack is running, apply updates with scripts/rebuild.sh."
