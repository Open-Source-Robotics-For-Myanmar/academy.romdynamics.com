#!/bin/sh
set -eu
umask 077
case "${1:-backup}" in
  backup)
    mkdir -p /backups
    target="/backups/academy-$(date -u +%Y%m%dT%H%M%SZ)-$$.dump"
    trap 'rm -f "$target.partial"' EXIT
    pg_dump --format=custom --file="$target.partial"
    mv "$target.partial" "$target"
    printf 'Backup saved: %s\n' "$target"
    ;;
  restore)
    [ "${CONFIRM_RESTORE:-}" = yes ] || { echo 'Set CONFIRM_RESTORE=yes to replace the target database contents.' >&2; exit 1; }
    [ -n "${2:-}" ] && [ -f "$2" ] || { echo 'Supply an existing dump path.' >&2; exit 1; }
    pg_restore --clean --if-exists --no-owner --exit-on-error --single-transaction --dbname="$PGDATABASE" "$2"
    ;;
  *) echo 'Usage: academy-backup backup | restore /backups/file.dump' >&2; exit 1 ;;
esac
