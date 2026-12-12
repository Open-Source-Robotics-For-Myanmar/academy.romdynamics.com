#!/bin/sh
set -eu
base="${BASE_URL:-http://localhost:8080}"
curl --fail --silent "$base/" | grep -q 'ROM DYNAMICS'
for service in auth credits lms payments telegram-bot pricing; do
  result=$(curl --fail --silent "$base/api/$service/health")
  printf '%s\n' "$result" | grep -q "\"service\":\"$service\""
  printf '%s\n' "$result" | grep -q '"status":"ok"'
  curl --fail --silent "$base/api/$service/openapi.json" | grep -q '"/health"'
  printf '%s: OK\n' "$service"
done
