#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT="$ROOT/flutter_app"
IMAGE="${ANDROID_TOOLBOX_IMAGE:-romrobotics/android_app_builder:ubuntu22.04}"

if docker info >/dev/null 2>&1; then
    DOCKER=(docker)
else
    DOCKER=(sudo -E docker)
fi

# Flutter SDK lives in the toolbox image; no host SDK is required.
"${DOCKER[@]}" run --rm -i --network host \
    -e TOOLBOX_IN_CONTAINER=1 \
    -e TZ=UTC \
    -v "$PROJECT:/workspace" \
    -v toolbox-pub:/home/mr_robot/.pub-cache \
    "$IMAGE" bash -lc '
        cd /workspace
        flutter pub get
        flutter build web --release --no-web-resources-cdn
    '

rm -rf "$ROOT/public"
mkdir -p "$ROOT/public"
cp -a "$PROJECT/build/web/." "$ROOT/public"
printf 'Built Flutter web output into %s\n' "$ROOT/public"
