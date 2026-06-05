#!/usr/bin/env bash
# teardown.sh — remove the course lab stack (units, pod; optionally data).
# See scripts/README.md for full documentation.

. "$(dirname "$0")/lib.sh"

usage() {
    cat <<'EOF'
Usage: scripts/teardown.sh [options]

Full teardown of the lab environment:
  1. stop the pod and all its containers
  2. remove the installed Quadlet unit files + daemon-reload
  3. remove the pod definition

By default your DATA IS KEPT: named volumes and pulled images survive, so a
later install.sh + start.sh restores the forge with all repos intact.

Options:
  --volumes    ALSO delete the named volumes. DESTROYS all Forgejo
               repositories, users, and runner state. Asks for confirmation
               unless --yes is given.
  --images     ALSO remove the pulled container images.
  --all        Shorthand for --volumes --images.
  --yes        Skip all confirmation prompts (for scripting).
  -h, --help   Show this help.
EOF
}

DEL_VOLUMES=0 DEL_IMAGES=0
while [ $# -gt 0 ]; do
    case "$1" in
        --volumes) DEL_VOLUMES=1 ;;
        --images)  DEL_IMAGES=1 ;;
        --all)     DEL_VOLUMES=1; DEL_IMAGES=1 ;;
        --yes)     ASSUME_YES=1 ;;
        -h|--help) usage; exit 0 ;;
        *) die "Unknown option: $1 (see --help)" ;;
    esac
    shift
done

require_podman
require_user_systemd
load_env

# -- 1. Stop everything ------------------------------------------------------
info "Stopping pod (if running) ..."
systemctl --user stop "${POD_UNIT}" 2>/dev/null || true
systemctl --user stop "${RUNNER_UNIT}" 2>/dev/null || true

# -- 2. Remove unit files ------------------------------------------------------
removed=0
for unit in "${UNIT_FILES[@]}"; do
    if [ -f "${QUADLET_DEST}/${unit}" ]; then
        rm -f "${QUADLET_DEST}/${unit}"
        ok "Removed ${QUADLET_DEST}/${unit}"
        removed=1
    fi
done
[ "$removed" = "1" ] && daemon_reload

# -- 3. Remove leftover pod/containers ----------------------------------------
for ctr in course-git-forgejo course-git-runner; do
    podman rm -f "$ctr" >/dev/null 2>&1 || true
done
podman pod rm -f course-git-pod >/dev/null 2>&1 || true
ok "Pod and containers removed"

# -- 4. Volumes (opt-in, destructive) -------------------------------------------
if [ "$DEL_VOLUMES" = "1" ]; then
    warn "About to DELETE named volumes: ${VOLUMES[*]}"
    warn "This destroys every repository, user, and setting on your local forge."
    if confirm "Delete the volumes and ALL forge data?"; then
        for vol in "${VOLUMES[@]}"; do
            podman volume rm "$vol" >/dev/null 2>&1 && ok "Deleted volume ${vol}" \
                || info "Volume ${vol} did not exist"
        done
    else
        info "Volumes kept."
    fi
else
    info "Volumes kept (use --volumes to delete data)."
fi

# -- 5. Images (opt-in) -----------------------------------------------------------
if [ "$DEL_IMAGES" = "1" ]; then
    for image in "$FORGEJO_IMAGE" "$RUNNER_IMAGE"; do
        podman rmi "$image" >/dev/null 2>&1 && ok "Removed image ${image}" \
            || info "Image ${image} not present"
    done
else
    info "Images kept (use --images to remove)."
fi

echo
ok "Teardown complete. Reinstall any time with scripts/install.sh."
