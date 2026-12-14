#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT/flutter_app"
flutter build web --release --no-web-resources-cdn
rm -rf "$ROOT/public"
mkdir -p "$ROOT/public"
cp -a build/web/. "$ROOT/public"
printf 'Built Flutter web output into %s\n' "$ROOT/public"
