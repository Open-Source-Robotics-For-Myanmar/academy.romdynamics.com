#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")"

export APP_ENV=staging
export STAGING_DOMAIN=studentportal.bynrobotics.com
trap 'status=$?; echo "ERROR: staging undeploy failed (exit ${status})." >&2; exit "$status"' ERR

usage() {
    cat <<'EOF'
Usage: ./undeploy_staging_server.sh [options]

Stops and removes the staging stack (containers + Compose network).
The MongoDB data volume is kept by default.

Options:
  --volumes    Also delete the MongoDB/admin/backup volumes (all data).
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
    DC=(sudo env APP_ENV=staging STAGING_DOMAIN=studentportal.bynrobotics.com CONTAINER_PREFIX=staging_ docker compose)
    echo "Using Docker with sudo."
fi

down_args=(down)
if [ "$remove_images" -eq 1 ]; then
    down_args+=(--rmi local)
fi
if [ "$purge_data" -eq 1 ]; then
    echo "WARNING: --volumes deletes phase1_mongo_data, phase1_admin_mongo_data and phase1_admin_backups." >&2
    if [ -t 0 ]; then
        read -r -p "Type DELETE to confirm: " confirm
        [ "$confirm" = "DELETE" ] || { echo "Aborted."; exit 1; }
    else
        echo "Non-interactive shell: set CONFIRM_DELETE_DATA=1 to confirm." >&2
        [ "${CONFIRM_DELETE_DATA:-}" = "1" ] || exit 1
    fi
    down_args+=(--volumes)
fi

echo "==> Stopping and removing staging containers"
"${DC[@]}" "${down_args[@]}"

# Legacy PostgreSQL containers from before the MongoDB migration are not part
# of the current Compose project, so remove them explicitly when present.
for legacy in staging_01_postgres_sql_database staging_13_admin_postgres_sql_database; do
    if docker container inspect "$legacy" >/dev/null 2>&1; then
        echo "==> Removing legacy container $legacy"
        sudo docker rm -f "$legacy" >/dev/null 2>&1 || docker rm -f "$legacy" >/dev/null 2>&1 || true
    fi
done

echo "==> Undeploy complete. Remaining containers:"
"${DC[@]}" ps -a
