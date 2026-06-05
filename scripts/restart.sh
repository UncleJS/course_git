#!/usr/bin/env bash
# restart.sh — stop + start the course pod with a health wait.
# See scripts/README.md for full documentation.

. "$(dirname "$0")/lib.sh"

usage() {
    cat <<'EOF'
Usage: scripts/restart.sh [options]

Stops the pod, starts it again, and waits for Forgejo to answer. Equivalent
to scripts/stop.sh followed by scripts/start.sh.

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
        --timeout)  shift; START_ARGS+=("--timeout" "${1:?--timeout needs a value}") ;;
        -h|--help)  usage; exit 0 ;;
        *) die "Unknown option: $1 (see --help)" ;;
    esac
    shift
done

"$(dirname "$0")/stop.sh" --quiet
"$(dirname "$0")/start.sh" "${START_ARGS[@]}"
