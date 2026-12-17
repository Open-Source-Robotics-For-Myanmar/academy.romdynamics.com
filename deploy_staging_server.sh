#!/usr/bin/env bash
# One-command staging setup. This is the only staging deploy entry point.
#
# - generates .env from the development defaults (no manual copying)
# - makes existing database volumes accept those credentials automatically
# - starts the development databases alongside staging, seeded from staging
# - deploys the full staging stack
set -euo pipefail

cd "$(dirname "$0")"

trap 'status=$?; echo "ERROR: staging deployment failed (exit ${status})." >&2; exit "$status"' ERR

echo "==> Preparing .env"
if [ ! -f .env ]; then
    cp .env.example .env
    echo "Generated .env from .env.example (development defaults)."
fi

# shellcheck disable=SC1091
set -a; . ./.env; set +a
export POSTGRES_DB="${POSTGRES_DB:-romdynamics}"
export POSTGRES_USER="${POSTGRES_USER:-romdynamics}"
export POSTGRES_PASSWORD="${POSTGRES_PASSWORD:-dev-password-change-me}"
export ADMIN_POSTGRES_DB="${ADMIN_POSTGRES_DB:-romdynamics_admin}"
export ADMIN_POSTGRES_USER="${ADMIN_POSTGRES_USER:-romdynamics_admin}"
export ADMIN_POSTGRES_PASSWORD="${ADMIN_POSTGRES_PASSWORD:-change-me}"
export ADMIN_EMAIL="${ADMIN_EMAIL:-romdynamics@gmail.com}"
export ADMIN_PASSWORD="${ADMIN_PASSWORD:-dev-admin-password-change-me}"
export AUTH_SECRET="${AUTH_SECRET:-dev-secret-change-me}"
export ADMIN_AUTH_SECRET="${ADMIN_AUTH_SECRET:-dev-admin-secret-change-me}"
export STAGING_DOMAIN="${STAGING_DOMAIN:-studentportal.romdynamics.com}"
export APP_ENV=staging
export CONTAINER_PREFIX=staging_

STAGING_NETWORK=romdynamics-phase1_default
DEV_NETWORK=romdynamics-phase1-dev-db_default
TMP_DIR=/tmp/opencode/deploy_staging
mkdir -p "$TMP_DIR"

if docker info >/dev/null 2>&1; then
    DOCKER=(docker)
    DC=(docker compose)
    DEV_DC=(docker compose -f compose.dev-databases.yaml)
    echo "Using Docker without sudo."
else
    DOCKER=(sudo docker)
    DC=(sudo -E docker compose)
    DEV_DC=(sudo -E docker compose -f compose.dev-databases.yaml)
    echo "Using Docker with sudo (-E keeps the values exported from .env)."
fi

wait_postgres() {
    local container="$1" user="$2" db="$3"
    for _ in $(seq 1 90); do
        if "${DOCKER[@]}" exec "$container" psql -U "$user" -d "$db" -tAc 'SELECT 1' >/dev/null 2>&1; then
            return
        fi
        sleep 1
    done
    echo "ERROR: $container did not become ready in time." >&2
    return 1
}

# Make a running Postgres accept the password from .env. Local connections in
# the official image are trust-authenticated, so this also fixes old volumes.
sync_password() {
    local container="$1" user="$2" db="$3" password="$4"
    if "${DOCKER[@]}" exec "$container" sh -c \
        'PGPASSWORD="$1" psql -h "$(hostname -i)" -U "$2" -d "$3" -tAc "SELECT 1" >/dev/null 2>&1' \
        _ "$password" "$user" "$db"; then
        return
    fi
    echo "==> Updating password in $container to match .env"
    "${DOCKER[@]}" exec "$container" psql -U "$user" -d "$db" \
        -c "ALTER USER $user WITH PASSWORD '$password';"
}

admin_ok() {
    "${DOCKER[@]}" exec "$1" psql -U "$2" -d "$3" \
        -tAc 'SELECT 1 FROM "11_admin_table" LIMIT 1' >/dev/null 2>&1
}

provision_admin() {
    local network="$1" host="$2"
    "${DOCKER[@]}" run --rm --network "$network" \
        -e "ADMIN_DATABASE_URL=postgresql://${ADMIN_POSTGRES_USER}:${ADMIN_POSTGRES_PASSWORD}@${host}:5432/${ADMIN_POSTGRES_DB}" \
        -e "ADMIN_EMAIL=${ADMIN_EMAIL}" \
        -e "ADMIN_PASSWORD=${ADMIN_PASSWORD}" \
        romrobotics/academy:11_admin_authentication \
        sh -c 'printf "%s\n" "$ADMIN_PASSWORD" | python -m app.provision'
}

ensure_admin_db() {
    local compose="$1" service="$2" container="$3" volume="$4" network="$5" user="$6" db="$7"
    if admin_ok "$container" "$user" "$db"; then
        return
    fi
    echo "==> Initialising/repairing admin database in $container"
    local -a compose_cmd
    read -r -a compose_cmd <<< "$compose"
    if provision_admin "$network" "$service" >/dev/null 2>&1; then
        return
    fi
    echo "==> Admin catalog unreadable; rebuilding $volume from .env"
    "${compose_cmd[@]}" stop "$service" || true
    "${compose_cmd[@]}" rm -f -s "$service" || true
    "${DOCKER[@]}" volume rm "$volume" >/dev/null 2>&1 || true
    "${compose_cmd[@]}" up -d "$service"
    wait_postgres "$container" "$user" "$db"
    sync_password "$container" "$user" "$db" "$ADMIN_POSTGRES_PASSWORD"
    provision_admin "$network" "$service"
}

dump_restore() {
    local src="$1" dst="$2" user="$3" db="$4" dump="$TMP_DIR/${1}.dump"
    "${DOCKER[@]}" exec "$src" pg_dump -U "$user" -d "$db" -Fc > "$dump"
    "${DOCKER[@]}" exec -i "$dst" pg_restore --clean --if-exists --no-owner --no-privileges \
        -U "$user" -d "$db" < "$dump"
}

echo "==> Starting staging databases"
"${DC[@]}" up -d --build 01_postgres_sql_database 13_admin_postgres_sql_database
wait_postgres staging_01_postgres_sql_database "$POSTGRES_USER" "$POSTGRES_DB"
wait_postgres staging_13_admin_postgres_sql_database "$ADMIN_POSTGRES_USER" "$ADMIN_POSTGRES_DB"
sync_password staging_01_postgres_sql_database "$POSTGRES_USER" "$POSTGRES_DB" "$POSTGRES_PASSWORD"
sync_password staging_13_admin_postgres_sql_database "$ADMIN_POSTGRES_USER" "$ADMIN_POSTGRES_DB" "$ADMIN_POSTGRES_PASSWORD"
"${DC[@]}" build 11_admin_authentication

ensure_admin_db "docker compose" 13_admin_postgres_sql_database \
    staging_13_admin_postgres_sql_database romdynamics-phase1_phase1_admin_postgres_data \
    "$STAGING_NETWORK" "$ADMIN_POSTGRES_USER" "$ADMIN_POSTGRES_DB"

echo "==> Starting development databases"
DEV_DC_CMD="${DEV_DC[*]}"
"${DEV_DC[@]}" up -d --build
wait_postgres development_01_postgres_sql_database "$POSTGRES_USER" "$POSTGRES_DB"
wait_postgres development_13_admin_postgres_sql_database "$ADMIN_POSTGRES_USER" "$ADMIN_POSTGRES_DB"
sync_password development_01_postgres_sql_database "$POSTGRES_USER" "$POSTGRES_DB" "$POSTGRES_PASSWORD"
sync_password development_13_admin_postgres_sql_database "$ADMIN_POSTGRES_USER" "$ADMIN_POSTGRES_DB" "$ADMIN_POSTGRES_PASSWORD"
"${DEV_DC[@]}" up -d --wait --wait-timeout 180

ensure_admin_db "$DEV_DC_CMD" 13_admin_postgres_sql_database \
    development_13_admin_postgres_sql_database romdynamics-phase1-dev-db_phase1_admin_postgres_data \
    "$DEV_NETWORK" "$ADMIN_POSTGRES_USER" "$ADMIN_POSTGRES_DB"

echo "==> Copying database contents into the development databases"
dev_courses=$("${DOCKER[@]}" exec development_01_postgres_sql_database psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" \
    -tAc 'SELECT count(*) FROM "02_course_table"' 2>/dev/null || echo 0)
if [ "${dev_courses//[[:space:]]/}" = "0" ]; then
    dump_restore staging_01_postgres_sql_database development_01_postgres_sql_database \
        "$POSTGRES_USER" "$POSTGRES_DB"
    echo "Copied courses into development_01_postgres_sql_database."
else
    echo "Development catalogue already has data; left as-is."
fi
if admin_ok staging_13_admin_postgres_sql_database "$ADMIN_POSTGRES_USER" "$ADMIN_POSTGRES_DB"; then
    dump_restore staging_13_admin_postgres_sql_database development_13_admin_postgres_sql_database \
        "$ADMIN_POSTGRES_USER" "$ADMIN_POSTGRES_DB"
    provision_admin "$DEV_NETWORK" 13_admin_postgres_sql_database >/dev/null
    echo "Copied admin data into development_13_admin_postgres_sql_database."
fi

echo "==> Deploying the full staging stack"
"${DC[@]}" up -d --build --wait --wait-timeout 180

echo "==> Staging services"
"${DC[@]}" ps
echo "==> Development databases"
"${DEV_DC[@]}" ps
