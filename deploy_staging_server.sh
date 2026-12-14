#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")"

export APP_ENV=staging
export STAGING_DOMAIN=studentportal.bynrobotics.com

if [ ! -f .env ]; then
    echo "Creating .env from .env.example"
    cp .env.example .env
fi

echo "==> Checking Docker access"
if timeout 10s docker info >/dev/null 2>&1; then
    DC=(docker compose)
else
    DC=(sudo env APP_ENV=staging STAGING_DOMAIN=studentportal.bynrobotics.com docker compose)
fi

echo "==> Validating staging configuration (HTTP only, no TLS)"
"${DC[@]}" config --quiet

echo "==> Building images and starting staging at http://${STAGING_DOMAIN}"
if "${DC[@]}" up --help 2>/dev/null | grep -q -- '--wait'; then
    "${DC[@]}" --progress plain up -d --build --wait --wait-timeout 180
else
    "${DC[@]}" --progress plain up -d --build
fi
echo "==> Staging services:"
"${DC[@]}" ps
