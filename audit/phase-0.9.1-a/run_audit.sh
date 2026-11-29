#!/bin/sh
# Phase 0.9.1-A adversarial audit on a disposable PostgreSQL database.
#   sh audit/phase-0.9.1-a/run_audit.sh [database-name]
set -e
DB=${1:-audit091}; HERE=$(cd "$(dirname "$0")" && pwd); ROOT=$(cd "$HERE/../.." && pwd); M="$ROOT/supabase/migrations"
psql -q -c "drop database if exists $DB" -c "create database $DB"
psql -q -v ON_ERROR_STOP=1 -d "$DB" -f "$ROOT/supabase/tests/stub_supabase_schemas.sql"
for f in "$M"/*.sql; do psql -q -v ON_ERROR_STOP=1 -d "$DB" -f "$f" >/dev/null; done
echo "##### migrations applied ($DB)"
psql -q -v ON_ERROR_STOP=1 -d "$DB" \
  -c "grant all on all tables in schema public to anon, authenticated" \
  -c "grant execute on all functions in schema public to anon, authenticated" \
  -c "grant select, insert, update, delete on storage.objects to anon, authenticated"
psql -v ON_ERROR_STOP=1 -d "$DB" -f "$HERE/adversarial_storage.sql" 2>&1
