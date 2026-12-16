#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")"

export APP_ENV=development
export CONTAINER_PREFIX=development_

if [ ! -f .env ]; then
    echo "Creating .env from .env.example"
    cp .env.example .env
fi

if docker info >/dev/null 2>&1; then
    DC=(docker compose)
else
    DC=(sudo env APP_ENV=development CONTAINER_PREFIX=development_ docker compose)
fi

echo "==> Building images and starting the stack"
if "${DC[@]}" up --help 2>/dev/null | grep -q -- '--wait'; then
    "${DC[@]}" up -d --build --wait --wait-timeout 180
else
    "${DC[@]}" up -d --build
fi
"${DC[@]}" ps