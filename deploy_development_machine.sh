#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")"

export APP_ENV=development
export CONTAINER_PREFIX=development_

if docker info >/dev/null 2>&1; then
    DC=(docker compose)
    DOCKER=(docker)
else
    DC=(sudo env APP_ENV=development CONTAINER_PREFIX=development_ docker compose)
    DOCKER=(sudo docker)
fi

if [ ! -f .env ]; then
    for volume in romdynamics-phase1_phase1_mongo_data romdynamics-phase1_phase1_admin_mongo_data; do
        if "${DOCKER[@]}" volume inspect "$volume" >/dev/null 2>&1; then
            echo "ERROR: .env is missing but the database volume $volume already exists." >&2
            echo "Restore the original .env (MONGO_PASSWORD and ADMIN_MONGO_PASSWORD) before deploying." >&2
            echo "Creating default credentials here would make development_02_courses fail authentication." >&2
            exit 1
        fi
    done
    echo "Creating .env from .env.example"
    install -m 600 .env.example .env
fi

echo "==> Building Flutter web apps"
./01_student_landing_webapp/build.sh
./02_admin_landing_webapp/build.sh

echo "==> Building images and starting the stack"
if "${DC[@]}" up --help 2>/dev/null | grep -q -- '--wait'; then
    "${DC[@]}" up -d --build --wait --wait-timeout 180 --remove-orphans
else
    "${DC[@]}" up -d --build --remove-orphans
fi
"${DC[@]}" ps
