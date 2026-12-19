#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 UncleJS
#
# uninstall.sh — remove what the course lab created; optionally its data
# (--purge) and its Quadlet units (--remove-quadlets).
# See scripts/README.md for full documentation.

set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "${SCRIPT_DIR}/common.sh"
cd "$REPO_ROOT"

usage() {
    cat <<'EOF'
Usage: scripts/uninstall.sh [options]

Removes everything the lab needed to build and run:
  1. stops the runner, Forgejo, pod, build and volume services and clears
     their failed state (systemctl --user reset-failed)
  2. removes the containers (incl. leftover build containers) and the pod
  3. removes the built runner image (localhost/course-git-runner) and its
     intermediate/dangling layers, then the Forgejo and runner base images
     the lab pulled (recorded in .state/images; with no records, only for
     a lab installed by an older course version). Images that were already
     on the host, or that another container or Quadlet unit still uses,
     are kept and reported (this does not make the script fail). A full
     uninstall also removes the pod infra image localhost/podman-pause if
     the lab's install created it
  4. removes any network or Podman secret named course-git-* (the lab
     normally creates none)
  5. checks for leftovers and exits non-zero only if something remains
     that should be gone

KEPT by default (and reported):
  - the named volumes (all forge data)   -> remove with --purge
  - the Quadlet units in ~/.config/containers/systemd/
                                          -> remove with --remove-quadlets
  - the repo-local .env (part of the checkout, not under $HOME)
  - the repo-local .state/ records (removed by --purge --remove-quadlets)

Options (can be combined):
  --purge            ALSO delete the named volumes. DESTROYS every Forgejo
                     repository, user and setting, and the runner
                     registration. Asks for confirmation unless --yes.
  --remove-quadlets  ALSO remove the repo's units from
                     ~/.config/containers/systemd/ and daemon-reload.
  -y, --yes          Skip confirmation prompts (for scripting).
  -h, --help         Show this help.

uninstall.sh --purge --remove-quadlets removes everything the lab added to
Podman storage, systemd and $HOME, plus the repo-local .state/ records.
Images that were already on the host before install, or that other
containers or Quadlet units still use, are kept and reported. Lingering is
turned off only if install.sh --linger turned it on.
EOF
}

PURGE=0 REMOVE_QUADLETS=0
while [ $# -gt 0 ]; do
    case "$1" in
        --purge)           PURGE=1 ;;
        --remove-quadlets) REMOVE_QUADLETS=1 ;;
        -y|--yes)          ASSUME_YES=1 ;;
        -h|--help)         usage; exit 0 ;;
        *) die "Unknown option: $1 (see --help)" ;;
    esac
    shift
done

require_podman
require_user_systemd
load_env --optional

if [ "$PURGE" = "1" ]; then
    warn "--purge DELETES the named volumes: ${VOLUMES[*]}"
    warn "This destroys every repository, user and setting on your local forge."
    if ! confirm "Delete the volumes and ALL forge data?"; then
        info "Not confirmed: volumes will be kept."
        PURGE=0
    fi
fi
if [ "$PURGE" = "1" ] && [ "$REMOVE_QUADLETS" = "1" ]; then
    FULL_UNINSTALL=1
fi

# Was the lab installed by an older course version, without .state/
# records? Decided now, before anything is removed.
LEGACY_LAB=0
if [ ! -f "$IMAGES_STATE" ] && lab_evidence; then
    LEGACY_LAB=1
fi
FULL_UNINSTALL=0   # set after the --purge confirmation below

# Images kept on purpose because something else still uses them. Any other
# image that should be gone but is still there counts as a leftover.
IN_USE_IMAGES=()

is_in_use() {
    local s
    for s in "${IN_USE_IMAGES[@]}"; do [ "$s" = "$1" ] && return 0; done
    return 1
}

# rm_image IMAGE — remove IMAGE (never forced), reporting the real error if
# podman refuses. "In use" refusals are recorded as kept on purpose.
rm_image() {
    local image="$1" out
    podman image exists "$image" || { info "Image ${image} not present"; return 0; }
    if out="$(podman rmi "$image" 2>&1)"; then
        ok "Removed image ${image}"
    elif grep -iE 'in use|used by' <<<"$out" >/dev/null; then
        warn "Kept image ${image}: still in use (${out})"
        IN_USE_IMAGES+=("$image")
    else
        warn "Could not remove image ${image}: ${out}"
    fi
}

# -- 1. Stop services ----------------------------------------------------------
info "Stopping services (if running) ..."
for unit in "${ALL_SERVICES[@]}"; do
    if unit_exists "$unit"; then
        systemctl --user stop "${unit}.service" 2>/dev/null || warn "Could not stop ${unit}.service"
    fi
done

# -- 2. Containers and pod -----------------------------------------------------
for ctr in "${CONTAINERS[@]}"; do
    podman rm -f --ignore "$ctr" >/dev/null
done
while IFS= read -r id; do
    [ -n "$id" ] && podman rm -f --ignore "$id" >/dev/null
done < <(podman ps -a -q --filter "label=${PROJECT_LABEL}")
podman pod rm -f --ignore "$POD_NAME" >/dev/null
# Build (buildah) containers left behind by an interrupted runner build: they
# are not Podman containers, so only `podman ps --external` shows them.
# Consider only truly external ones (not in `podman ps -a`), and only those
# that are clearly the lab's: named course-git-*, or working on the built
# runner image. (A container on the runner *base* image may belong to
# another project's build, so it is left alone.)
PODMAN_IDS="$(podman ps -a -q --no-trunc 2>/dev/null || true)"
while IFS=$'\t' read -r id name image; do
    [ -n "$id" ] || continue
    grep -qxF -- "$id" <<<"$PODMAN_IDS" && continue
    case "$name" in "${PROJECT_PREFIX}-"*) ;; *)
        [ "$image" = "$RUNNER_BUILT_IMAGE" ] || continue ;;
    esac
    if podman rm -f "$id" >/dev/null 2>&1; then
        ok "Removed build container ${name}"
    else
        warn "Could not remove build container ${name} (${id})"
    fi
done < <(podman ps -a --external --no-trunc --format '{{.ID}}\t{{.Names}}\t{{.Image}}' 2>/dev/null || true)
ok "Pod and containers removed"

for unit in "${ALL_SERVICES[@]}"; do
    systemctl --user reset-failed "${unit}.service" >/dev/null 2>&1 || true
done
ok "Cleared failed state of the course-git services"

# -- 3. Images -------------------------------------------------------------------
# Which images are the lab's? install.sh/build.sh/start.sh record every image
# that was pulled or built for the lab in .state/images; images that were
# already on the host are never recorded, so they are never removed. The
# records are kept (absent images are simply skipped), so images systemd
# pulls again later are still known; only a full uninstall drops them.
CANDIDATES=("$RUNNER_BUILT_IMAGE")   # always the lab's; removed before its base
if [ -f "$IMAGES_STATE" ]; then
    while IFS= read -r image; do CANDIDATES+=("$image"); done < <(recorded_images)
    for image in "$FORGEJO_IMAGE" "$RUNNER_IMAGE"; do
        if podman image exists "$image" && ! grep -qxF -- "$image" "$IMAGES_STATE"; then
            info "Kept image ${image}: it was already on the host before the lab was installed."
        fi
    done
elif [ "$LEGACY_LAB" = "1" ]; then
    info "Lab from an older course version (no .state/images): treating the current images as the lab's."
    CANDIDATES+=("$FORGEJO_IMAGE" "$RUNNER_IMAGE")
else
    info "No record of images pulled by the lab (.state/images): base images are left alone."
fi
# The pod infra image (localhost/podman-pause:*): only on a full uninstall,
# and only if install.sh found none on the host (it then came from the lab).
if [ "$FULL_UNINSTALL" = "1" ] && [ -f "$PAUSE_MARKER" ]; then
    while IFS= read -r image; do
        [ -n "$image" ] && CANDIDATES+=("$image")
    done < <(pause_images)
elif [ -f "$PAUSE_MARKER" ] && [ -n "$(pause_images)" ]; then
    info "Kept the pod infra image(s) $(pause_images | tr '\n' ' ')(shared by all pods; removed only by a full uninstall, and only if the lab created them)."
fi

# image_users IMAGE — names of things outside the lab that still need IMAGE:
# containers created from it, and other Quadlet units naming it, in every
# folder the user's Quadlet generator reads (read-only lookup).
image_users() {
    local image="$1" users f dir yaml refs
    users="$(podman ps -a --filter "ancestor=${image}" --format '{{.Names}}' \
                | grep -v "^${PROJECT_PREFIX}-" | tr '\n' ' ' || true)"
    while IFS= read -r -d '' f; do
        case "$(basename "$f")" in "${PROJECT_PREFIX}-"*) continue ;; esac
        refs="$(sed -n 's/^[[:space:]]*Image[[:space:]]*=[[:space:]]*//p' "$f" | tr -d '\r' | sed 's/[[:space:]]*$//')"
        if [ "${f##*.}" = "kube" ]; then
            # Best effort: the image: lines of the referenced Kubernetes YAML.
            dir="$(dirname "$f")"
            while IFS= read -r yaml; do
                [ -n "$yaml" ] || continue
                case "$yaml" in /*) ;; *) yaml="${dir}/${yaml}" ;; esac
                [ -r "$yaml" ] || continue
                refs+=$'\n'"$(sed -n 's/^[[:space:]-]*image:[[:space:]]*["'"'"']\{0,1\}\([^"'"'"'[:space:]]*\).*/\1/p' "$yaml")"
            done < <(sed -n 's/^[[:space:]]*Yaml[[:space:]]*=[[:space:]]*//p' "$f" | tr -d '\r' | sed 's/[[:space:]]*$//')
        fi
        if grep -xF -- "$image" <<<"$refs" >/dev/null; then
            users+="unit:${f} "
        fi
    done < <(find "${QUADLET_DEST}" "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/containers/systemd" \
                  /etc/containers/systemd/users \
                  -type f \( -name '*.container' -o -name '*.image' -o -name '*.build' -o -name '*.kube' \) \
                  -print0 2>/dev/null || true)
    printf '%s' "$users"
}

declare -A SEEN_IMAGE=()
for image in "${CANDIDATES[@]}"; do
    [ -n "$image" ] && [ -z "${SEEN_IMAGE[$image]:-}" ] || continue
    SEEN_IMAGE[$image]=1
    podman image exists "$image" || { info "Image ${image} not present"; continue; }
    users="$(image_users "$image")"
    if [ -n "${users// /}" ]; then
        warn "Kept image ${image}: still used by ${users}"
        IN_USE_IMAGES+=("$image")
    else
        rm_image "$image"
    fi
done

# Intermediate and dangling layers of the runner build carry the project
# label. Leave them alone while the runner image itself is still there (they
# are its parents). No -f: a layer something else still uses stays.
if ! podman image exists "$RUNNER_BUILT_IMAGE"; then
    for _pass in 1 2 3; do
        mapfile -t layers < <(podman images -a -q --filter "label=${PROJECT_LABEL}" | sort -u)
        [ "${#layers[@]}" -gt 0 ] || break
        for id in "${layers[@]}"; do
            podman rmi "$id" >/dev/null 2>&1 || true
        done
    done
    podman image prune -f --filter "label=${PROJECT_LABEL}" >/dev/null 2>&1 || true
fi

# -- 4. Networks and secrets -----------------------------------------------------
while IFS= read -r net; do
    [ -n "$net" ] || continue
    podman network rm -f "$net" >/dev/null && ok "Removed network ${net}"
done < <(podman network ls --format '{{.Name}}' | grep "^${PROJECT_PREFIX}-" || true)
while IFS= read -r sec; do
    [ -n "$sec" ] || continue
    podman secret rm "$sec" >/dev/null && ok "Removed secret ${sec}"
done < <(podman secret ls --format '{{.Name}}' | grep "^${PROJECT_PREFIX}-" || true)

# -- 5. Volumes (opt-in, destructive) -------------------------------------------
if [ "$PURGE" = "1" ]; then
    for vol in "${VOLUMES[@]}"; do
        if podman volume exists "$vol"; then
            podman volume rm -f "$vol" >/dev/null && ok "Deleted volume ${vol}"
        else
            info "Volume ${vol} did not exist"
        fi
    done
    while IFS= read -r vol; do
        [ -n "$vol" ] && podman volume rm -f "$vol" >/dev/null && ok "Deleted volume ${vol}"
    done < <(podman volume ls -q --filter "label=${PROJECT_LABEL}")
else
    kept="$(podman volume ls --format '{{.Name}}' | grep "^${PROJECT_PREFIX}-" | tr '\n' ' ' || true)"
    info "Volumes kept: ${kept:-none present} (use --purge to delete the data)."
fi

# -- 6. Quadlet units (opt-in) ---------------------------------------------------
if [ "$REMOVE_QUADLETS" = "1" ]; then
    removed=0
    for unit in "${ALL_UNIT_FILES[@]}"; do
        if [ -f "${QUADLET_DEST}/${unit}" ]; then
            rm -f "${QUADLET_DEST}/${unit}"
            ok "Removed ${QUADLET_DEST}/${unit}"
            removed=1
        fi
    done
    if [ "$removed" = "1" ]; then
        daemon_reload
        ok "systemd user daemon reloaded"
    fi
    for unit in "${ALL_SERVICES[@]}"; do
        systemctl --user reset-failed "${unit}.service" >/dev/null 2>&1 || true
    done
else
    kept="$(installed_unit_files | tr '\n' ' ')"
    if [ -n "$kept" ]; then
        info "Quadlet units kept in ${QUADLET_DEST}: ${kept}"
        info "The pod would start again at your next login; use --remove-quadlets to remove them."
    fi
fi

# -- 7. Lingering ----------------------------------------------------------------
# Lingering is a per-user setting other services may rely on: undo it only
# if install.sh --linger turned it on (it left a marker), and only together
# with --remove-quadlets. Otherwise just report it.
LINGER_NOW="$(loginctl show-user "$(id -un)" -p Linger --value 2>/dev/null || true)"
if [ -f "$LINGER_MARKER" ] && [ "$REMOVE_QUADLETS" = "1" ]; then
    if [ "$LINGER_NOW" = "yes" ]; then
        if loginctl disable-linger "$(id -un)"; then
            ok "Lingering disabled (install.sh --linger had enabled it)"
        else
            warn "Could not disable lingering: loginctl disable-linger $(id -un)"
        fi
    fi
    rm -f "$LINGER_MARKER"
elif [ "$LINGER_NOW" = "yes" ]; then
    if [ -f "$LINGER_MARKER" ]; then
        info "Lingering is enabled (by install.sh --linger); --remove-quadlets turns it off again."
    else
        info "Lingering is enabled for $(id -un), but not by install.sh; left as it is."
    fi
fi

# -- 7b. Repo-local state -----------------------------------------------------------
# Only a full uninstall (--purge --remove-quadlets) drops .state/; otherwise
# its records are still needed by a later uninstall.sh run.
if [ "$FULL_UNINSTALL" = "1" ]; then
    if [ -d "$STATE_DIR" ]; then
        rm -rf "$STATE_DIR"
        ok "Removed ${STATE_DIR}"
    fi
fi

# -- 8. Leftover check -----------------------------------------------------------
echo
info "Checking for leftovers ..."
LEFTOVERS=()

while IFS= read -r line; do
    [ -n "$line" ] && LEFTOVERS+=("container: ${line}")
done < <(podman ps -a --external --format '{{.Names}} {{.Image}}' \
            | awk -v p="${PROJECT_PREFIX}-" -v img="$RUNNER_BUILT_IMAGE" \
                  'index($1, p) == 1 || $2 == img' || true)
while IFS= read -r line; do
    [ -n "$line" ] && LEFTOVERS+=("pod: ${line}")
done < <(podman pod ls --format '{{.Name}}' | grep "^${PROJECT_PREFIX}-" || true)
while IFS= read -r line; do
    [ -n "$line" ] && ! is_in_use "$line" && LEFTOVERS+=("image: ${line}")
done < <(podman images --format '{{.Repository}}:{{.Tag}}' | grep -E "^(localhost/)?${PROJECT_PREFIX}-" || true)
if ! is_in_use "$RUNNER_BUILT_IMAGE"; then
    while IFS= read -r line; do
        [ -n "$line" ] && LEFTOVERS+=("image layer (label ${PROJECT_LABEL}): ${line}")
    done < <(podman images -a -q --filter "label=${PROJECT_LABEL}" | sort -u)
fi
for image in "${CANDIDATES[@]}"; do
    if podman image exists "$image" && ! is_in_use "$image"; then
        LEFTOVERS+=("image: ${image}")
    fi
done
while IFS= read -r line; do
    [ -n "$line" ] && LEFTOVERS+=("network: ${line}")
done < <(podman network ls --format '{{.Name}}' | grep "^${PROJECT_PREFIX}-" || true)
while IFS= read -r line; do
    [ -n "$line" ] && LEFTOVERS+=("secret: ${line}")
done < <(podman secret ls --format '{{.Name}}' | grep "^${PROJECT_PREFIX}-" || true)
if [ "$PURGE" = "1" ]; then
    while IFS= read -r line; do
        [ -n "$line" ] && LEFTOVERS+=("volume: ${line}")
    done < <(podman volume ls --format '{{.Name}}' | grep "^${PROJECT_PREFIX}-" || true)
fi
if [ "$REMOVE_QUADLETS" = "1" ]; then
    for f in "${QUADLET_DEST}/${PROJECT_PREFIX}-"*; do
        [ -e "$f" ] && LEFTOVERS+=("unit file: ${f}")
    done
fi
# Services still running or failed (inactive, loaded units are fine when the
# units are kept on purpose).
while IFS= read -r line; do
    [ -n "$line" ] && LEFTOVERS+=("systemd unit: ${line}")
done < <(systemctl --user list-units --all --plain --no-legend "${PROJECT_PREFIX}-*" 2>/dev/null \
            | awk '$3 != "inactive" {print $1" ("$2"/"$3"/"$4")"}' || true)

if [ "${#IN_USE_IMAGES[@]}" -gt 0 ]; then
    warn "Images kept because something else still uses them: ${IN_USE_IMAGES[*]}"
fi

if [ "${#LEFTOVERS[@]}" -gt 0 ]; then
    warn "Leftovers found that should have been removed:"
    for l in "${LEFTOVERS[@]}"; do warn "  - ${l}"; done
    exit 1
fi

echo
ok "Uninstall complete: no leftovers."
kept="$(podman volume ls --format '{{.Name}}' | grep "^${PROJECT_PREFIX}-" | tr '\n' ' ' || true)"
[ -z "$kept" ] || info "Kept: named volumes (forge data): ${kept}- remove with --purge."
kept="$(installed_unit_files | tr '\n' ' ')"
[ -z "$kept" ] || info "Kept: Quadlet units in ${QUADLET_DEST}: ${kept}- remove with --remove-quadlets."
[ ! -d "$STATE_DIR" ] || info "Kept: ${STATE_DIR} (records for a later uninstall; removed by --purge --remove-quadlets)."
info "Reinstall any time with scripts/install.sh."
