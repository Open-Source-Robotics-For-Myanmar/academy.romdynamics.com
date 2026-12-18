#!/usr/bin/env bash
# One-command staging setup. This is the only staging deploy entry point.
#
# - generates .env from the development defaults (no manual copying)
# - starts the development MongoDB databases alongside staging, seeded from staging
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
export MONGO_DB="${MONGO_DB:-romdynamics}"
export MONGO_USER="${MONGO_USER:-romdynamics}"
export MONGO_PASSWORD="${MONGO_PASSWORD:-dev-password-change-me}"
export ADMIN_MONGO_DB="${ADMIN_MONGO_DB:-romdynamics_admin}"
export ADMIN_MONGO_USER="${ADMIN_MONGO_USER:-romdynamics_admin}"
export ADMIN_MONGO_PASSWORD="${ADMIN_MONGO_PASSWORD:-change-me}"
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

wait_mongo() {
    local container="$1" user="$2" password="$3"
    for _ in $(seq 1 90); do
        if "${DOCKER[@]}" exec "$container" mongosh --quiet \
            -u "$user" -p "$password" --authenticationDatabase admin \
            --eval 'db.adminCommand({ping:1}).ok' 2>/dev/null | grep -q 1; then
            return
        fi
        sleep 1
    done
    echo "ERROR: $container did not become ready in time." >&2
    return 1
}

admin_ok() {
    "${DOCKER[@]}" exec "$1" mongosh --quiet \
        -u "$ADMIN_MONGO_USER" -p "$ADMIN_MONGO_PASSWORD" --authenticationDatabase admin \
        --eval "db.getSiblingDB('$ADMIN_MONGO_DB').getCollection('admins').countDocuments({})" \
        2>/dev/null | grep -qv '^0$'
}

provision_admin() {
    local network="$1" host="$2"
    "${DOCKER[@]}" run --rm --network "$network" \
        -v "$(pwd)/00_api_services_containers/shared/db.py:/app/db.py:ro" \
        -e "ADMIN_DATABASE_URL=mongodb://${ADMIN_MONGO_USER}:${ADMIN_MONGO_PASSWORD}@${host}:27017/${ADMIN_MONGO_DB}?authSource=admin" \
        -e "ADMIN_EMAIL=${ADMIN_EMAIL}" \
        -e "ADMIN_PASSWORD=${ADMIN_PASSWORD}" \
        romrobotics/academy:11_admin_authentication \
        sh -c 'printf "%s\n" "$ADMIN_PASSWORD" | python -m app.provision'
}

ensure_admin_db() {
    local compose="$1" service="$2" container="$3" volume="$4" network="$5"
    if [ "$service" = "13_admin_mongo_database" ] && [ "$container" = "staging_13_admin_mongo_database" ]; then
        # The staging stack deployment will run the service's own init_db(),
        # which creates the indexes and bootstraps the env admin account.
        return
    fi
    if admin_ok "$container"; then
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
    wait_mongo "$container" "$ADMIN_MONGO_USER" "$ADMIN_MONGO_PASSWORD"
    provision_admin "$network" "$service"
}

# Copy every collection between two MongoDB containers on the same network.
copy_db() {
    local network="$1" src="$2" dst="$3" user="$4" password="$5" db="$6"
    "${DOCKER[@]}" run --rm -i --network "$network" \
        romrobotics/academy:01_mongo_database mongosh --quiet <<JS
const source = connect("mongodb://${user}:${password}@${src}:27017/${db}?authSource=admin");
const target = connect("mongodb://${user}:${password}@${dst}:27017/${db}?authSource=admin");
let total = 0;
for (const name of source.getCollectionNames()) {
    if (name.startsWith("system.")) continue;
    const docs = source.getCollection(name).find().toArray();
    target.getCollection(name).deleteMany({});
    if (docs.length) target.getCollection(name).insertMany(docs);
    total += docs.length;
}
print("Copied " + total + " documents from ${src} to ${dst}");
JS
}

# One-time cleanup of the old PostgreSQL containers from a previous deploy.
# The new Compose services have different names, so Compose cannot remove them.
remove_legacy_containers() {
    local name
    for name in \
        staging_01_postgres_sql_database staging_13_admin_postgres_sql_database \
        development_01_postgres_sql_database development_13_admin_postgres_sql_database; do
        if "${DOCKER[@]}" container inspect "$name" >/dev/null 2>&1; then
            echo "==> Removing legacy container $name"
            "${DOCKER[@]}" rm -f "$name" >/dev/null
        fi
    done
}
remove_legacy_containers

echo "==> Starting staging databases"
"${DC[@]}" up -d --build 01_mongo_database 13_admin_mongo_database
wait_mongo staging_01_mongo_database "$MONGO_USER" "$MONGO_PASSWORD"
wait_mongo staging_13_admin_mongo_database "$ADMIN_MONGO_USER" "$ADMIN_MONGO_PASSWORD"
"${DC[@]}" build 11_admin_authentication

ensure_admin_db "docker compose" 13_admin_mongo_database \
    staging_13_admin_mongo_database romdynamics-phase1_phase1_admin_mongo_data \
    "$STAGING_NETWORK"

echo "==> Starting development databases"
DEV_DC_CMD="${DEV_DC[*]}"
"${DEV_DC[@]}" up -d --build
wait_mongo development_01_mongo_database "$MONGO_USER" "$MONGO_PASSWORD"
wait_mongo development_13_admin_mongo_database "$ADMIN_MONGO_USER" "$ADMIN_MONGO_PASSWORD"
"${DEV_DC[@]}" up -d --wait --wait-timeout 180

# The development databases live in a separate Compose network. Connect the
# staging databases there temporarily so the isolated mongosh copy job can
# read the staging source and write the development target.
"${DOCKER[@]}" network connect "$DEV_NETWORK" staging_01_mongo_database 2>/dev/null || true
"${DOCKER[@]}" network connect "$DEV_NETWORK" staging_13_admin_mongo_database 2>/dev/null || true

ensure_admin_db "$DEV_DC_CMD" 13_admin_mongo_database \
    development_13_admin_mongo_database romdynamics-phase1-dev-db_phase1_admin_mongo_data \
    "$DEV_NETWORK"

echo "==> Copying database contents into the development databases"
dev_courses=$("${DOCKER[@]}" exec development_01_mongo_database mongosh --quiet \
    -u "$MONGO_USER" -p "$MONGO_PASSWORD" --authenticationDatabase admin \
    --eval "db.getSiblingDB('$MONGO_DB').getCollection('courses').countDocuments({})" \
    2>/dev/null || echo 0)
if [ "${dev_courses//[[:space:]]/}" = "0" ]; then
    copy_db "$DEV_NETWORK" staging_01_mongo_database development_01_mongo_database \
        "$MONGO_USER" "$MONGO_PASSWORD" "$MONGO_DB"
    echo "Copied courses into development_01_mongo_database."
else
    echo "Development catalogue already has data; left as-is."
fi
if admin_ok staging_13_admin_mongo_database; then
    copy_db "$DEV_NETWORK" staging_13_admin_mongo_database development_13_admin_mongo_database \
        "$ADMIN_MONGO_USER" "$ADMIN_MONGO_PASSWORD" "$ADMIN_MONGO_DB"
    provision_admin "$DEV_NETWORK" 13_admin_mongo_database >/dev/null
    echo "Copied admin data into development_13_admin_mongo_database."
fi

echo "==> Deploying the full staging stack"
"${DC[@]}" up -d --build --wait --wait-timeout 180

echo "==> Staging services"
"${DC[@]}" ps
echo "==> Development databases"
"${DEV_DC[@]}" ps
