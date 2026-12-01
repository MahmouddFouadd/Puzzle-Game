#!/bin/sh
# Phase 0.9.1 — Detective Studio asset uploader: Storage policy checks on a scratch database.
#
# Why a separate database: this suite switches roles (`set role authenticated` / `anon`) so RLS is
# really enforced, and it needs Supabase's default client grants on storage.objects. Running it on
# its own scratch database keeps it from interfering with the other SQL suites.
#
#   sh supabase/tests/run_asset_checks.sh [database-name]
set -e
DB=${1:-assets}; HERE=$(cd "$(dirname "$0")" && pwd); M="$HERE/../migrations"

psql -q -c "drop database if exists $DB" -c "create database $DB"
psql -q -v ON_ERROR_STOP=1 -d "$DB" -f "$HERE/stub_supabase_schemas.sql"
# Migrations 0064 and 0065 reference this authored-by UUID. Keep the fixture
# confined to the disposable test database; production FKs remain unchanged.
psql -q -v ON_ERROR_STOP=1 -d "$DB" -c \
  "insert into auth.users (id, email) values ('e4c4f81c-c8ed-4e43-8447-d1394951cb3d', 'migration-fixture@test.local') on conflict (id) do nothing"
for f in "$M"/*.sql; do
  if ! psql -q -v ON_ERROR_STOP=1 -d "$DB" -f "$f" >/dev/null 2>"$DB.mig.err"; then
    cat "$DB.mig.err" >&2
    echo "migration failed: $f" >&2
    exit 1
  fi
done
rm -f "$DB.mig.err"
echo "##### migrations applied"

# Supabase grants ALL on public tables to anon/authenticated, grants EXECUTE on the public schema's
# functions, and gives authenticated SELECT/INSERT/UPDATE/DELETE on storage.objects. Reproduce that,
# otherwise the policy checks below would be vacuous (missing grants hide RLS problems).
psql -q -v ON_ERROR_STOP=1 -d "$DB" \
  -c "grant all on all tables in schema public to anon, authenticated" \
  -c "grant execute on all functions in schema public to anon, authenticated" \
  -c "grant select, insert, update, delete on storage.objects to anon, authenticated"

if ! output=$(psql -q -v ON_ERROR_STOP=1 -d "$DB" -f "$HERE/detective_asset_policies.sql" 2>&1); then
  printf '%s\n' "$output" | sed 's/^psql:[^ ]* //'
  echo "detective asset policy checks failed with a database error." >&2
  exit 1
fi
printf '%s\n' "$output" | grep -v '^$' | sed 's/^psql:[^ ]* //'
case "$output" in
  *'FAIL '*) echo "detective asset policy checks reported a failed assertion." >&2; exit 1 ;;
esac
echo "##### detective asset policy checks passed"
