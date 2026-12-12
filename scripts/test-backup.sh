#!/bin/sh
# Exercise backup/restore using two disposable databases, never the application DB.
set -eu
cd "$(dirname "$0")/.."
source_db="backup_test_source_$$"
target_db="backup_test_target_$$"
cleanup() {
  for database in "$source_db" "$target_db"; do
    docker compose exec -T postgres sh -c 'dropdb --if-exists -U "$POSTGRES_USER" "$1"' sh "$database"
  done
}
trap cleanup EXIT
for database in "$source_db" "$target_db"; do
  docker compose exec -T postgres sh -c 'createdb -U "$POSTGRES_USER" "$1"' sh "$database"
done
docker compose exec -T postgres sh -c 'psql -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d "$1"' sh "$source_db" <<'SQL'
CREATE TABLE probe (value text NOT NULL);
INSERT INTO probe VALUES ('backup-roundtrip-ok');
SQL
# An anonymous volume keeps test dumps separate and is removed with the container.
docker compose --profile maintenance run --rm -v /backups \
  -e SOURCE_DB="$source_db" -e TARGET_DB="$target_db" \
  --entrypoint sh backup -eu -c '
    PGDATABASE="$SOURCE_DB" academy-backup backup
    set -- /backups/*.dump
    if PGDATABASE="$TARGET_DB" academy-backup restore "$1"; then
      echo "Restore unexpectedly allowed without confirmation" >&2
      exit 1
    fi
    PGDATABASE="$TARGET_DB" CONFIRM_RESTORE=yes academy-backup restore "$1"
    result=$(PGDATABASE="$TARGET_DB" psql -Atc "SELECT value FROM probe")
    [ "$result" = backup-roundtrip-ok ]
    echo "Backup roundtrip and restore confirmation checks passed"
  '
