#!/usr/bin/env bash
# build.sh — refresh images and validate the installed Quadlet units.
# See scripts/README.md for full documentation.

. "$(dirname "$0")/lib.sh"

usage() {
    cat <<'EOF'
Usage: scripts/build.sh [options]

"Build" for this stack means: pull/refresh the container images referenced in
.env and validate that the installed Quadlet units generate cleanly. (All
images are upstream; nothing is built from a Containerfile.)

Options:
  --pull-always   Pull images even if the same tag is already present
                  (picks up re-tagged upstream updates).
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
for unit in "${UNIT_FILES[@]}"; do
    [ -f "${QUADLET_DEST}/${unit}" ] || die "${unit} not installed. Run scripts/install.sh first."
done

if QB="$(quadlet_bin)"; then
    info "Validating Quadlet units (${QB} -dryrun -user) ..."
    if QOUT="$("$QB" -dryrun -user 2>&1)"; then
        ok "Quadlet validation passed"
    else
        printf '%s\n' "$QOUT" >&2
        die "Quadlet validation failed (full output above)"
    fi
else
    warn "quadlet binary not found; skipping -dryrun validation"
fi

[ "$CHECK_ONLY" = "1" ] && { ok "Check-only run complete."; exit 0; }

# -- Pull images -------------------------------------------------------------------
PULL_ARGS=()
[ "$PULL_ALWAYS" = "1" ] && PULL_ARGS+=("--policy" "always")

for image in "$FORGEJO_IMAGE" "$RUNNER_IMAGE"; do
    if [ "$PULL_ALWAYS" = "0" ] && podman image exists "$image"; then
        info "Image present: ${image} (use --pull-always to refresh)"
    else
        info "Pulling ${image} ..."
        podman pull "${PULL_ARGS[@]}" "$image"
    fi
done

ok "Build complete. If the stack is running, apply updates with scripts/rebuild.sh."
