#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")"

if [ ! -f .env ]; then
    echo "Creating .env from .env.example"
    cp .env.example .env
fi

if docker info >/dev/null 2>&1; then
    DC=(docker compose)
else
    DC=(sudo docker compose)
fi

echo "==> Building images and starting the stack"
"${DC[@]}" up -d --build
"${DC[@]}" ps