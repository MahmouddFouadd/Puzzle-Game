#!/bin/sh
# Phase 0.9.1-B — asset guard checks (UPDATE namespace, reference protection, cleanup queue) on a
# scratch database with real role switching.
#   sh supabase/tests/run_guard_checks.sh [database-name]
set -e
DB=${1:-guard}; HERE=$(cd "$(dirname "$0")" && pwd); M="$HERE/../migrations"
psql -q -c "drop database if exists $DB" -c "create database $DB"
psql -q -v ON_ERROR_STOP=1 -d "$DB" -f "$HERE/stub_supabase_schemas.sql"
for f in "$M"/*.sql; do
  if ! psql -q -v ON_ERROR_STOP=1 -d "$DB" -f "$f" >/dev/null 2>"$DB.mig.err"; then
    cat "$DB.mig.err" >&2; echo "migration failed: $f" >&2; exit 1
  fi
done
rm -f "$DB.mig.err"
echo "##### migrations applied (0041, 0042, 0043 included)"
psql -q -v ON_ERROR_STOP=1 -d "$DB" \
  -c "grant all on all tables in schema public to anon, authenticated" \
  -c "grant execute on all functions in schema public to anon, authenticated" \
  -c "grant select, insert, update, delete on storage.objects to anon, authenticated"
if ! output=$(psql -q -v ON_ERROR_STOP=1 -d "$DB" -f "$HERE/detective_asset_guard.sql" 2>&1); then
  printf '%s\n' "$output" | sed 's/^psql:[^ ]* //'
  echo "asset guard checks failed with a database error." >&2
  exit 1
fi
printf '%s\n' "$output" | grep -v '^$' | sed 's/^psql:[^ ]* //'
echo "##### asset guard checks passed"
