#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")"

export APP_ENV=development
export CONTAINER_PREFIX=development_
trap 'status=$?; echo "ERROR: development undeploy failed (exit ${status})." >&2; exit "$status"' ERR

usage() {
    cat <<'EOF'
Usage: ./undeploy_development_machine.sh [options]

Stops and removes the development stack (containers + Compose network).
Named volumes are kept by default.

Options:
  --volumes    Also delete the PostgreSQL/admin/backup volumes (all data).
  --images     Also remove the locally built images.
  -h, --help   Show this help.
EOF
}

purge_data=0
remove_images=0
for arg in "$@"; do
    case "$arg" in
        --volumes) purge_data=1 ;;
        --images) remove_images=1 ;;
        -h|--help) usage; exit 0 ;;
        *) echo "Unknown option: $arg" >&2; usage >&2; exit 2 ;;
    esac
done

echo "==> Checking Docker access"
if docker info >/dev/null 2>&1; then
    DC=(docker compose)
    echo "Using Docker without sudo."
else
    DC=(sudo env APP_ENV=development CONTAINER_PREFIX=development_ docker compose)
    echo "Using Docker with sudo."
fi

down_args=(down)
if [ "$remove_images" -eq 1 ]; then
    down_args+=(--rmi local)
fi
if [ "$purge_data" -eq 1 ]; then
    echo "WARNING: --volumes deletes phase1_postgres_data, phase1_admin_postgres_data and phase1_admin_backups." >&2
    if [ -t 0 ]; then
        read -r -p "Type DELETE to confirm: " confirm
        [ "$confirm" = "DELETE" ] || { echo "Aborted."; exit 1; }
    else
        echo "Non-interactive shell: set CONFIRM_DELETE_DATA=1 to confirm." >&2
        [ "${CONFIRM_DELETE_DATA:-}" = "1" ] || exit 1
    fi
    down_args+=(--volumes)
fi

echo "==> Stopping and removing development containers"
"${DC[@]}" "${down_args[@]}"

echo "==> Undeploy complete. Remaining containers:"
"${DC[@]}" ps -a
