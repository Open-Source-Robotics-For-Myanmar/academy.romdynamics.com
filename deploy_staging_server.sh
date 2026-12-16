#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")"

export APP_ENV=staging
export STAGING_DOMAIN=studentportal.bynrobotics.com
export CONTAINER_PREFIX=staging_
trap 'status=$?; echo "ERROR: staging deployment failed (exit ${status})." >&2; exit "$status"' ERR

if [ ! -f .env ]; then
    echo "Creating .env from .env.example"
    cp .env.example .env
fi

echo "==> Checking Docker access"
if docker info >/dev/null 2>&1; then
    DC=(docker compose)
    echo "Using Docker without sudo."
else
    DC=(sudo env APP_ENV=staging STAGING_DOMAIN=studentportal.bynrobotics.com CONTAINER_PREFIX=staging_ docker compose)
    echo "Using Docker with sudo."
fi

echo "==> Building and starting staging at http://${STAGING_DOMAIN} (HTTP, no SSL)"
"${DC[@]}" up -d --build --wait --wait-timeout 180

echo "==> Deployment succeeded. Service status:"
"${DC[@]}" ps
