#!/bin/sh
# Migration-level security checks on a scratch database.
#
# Why a separate database: the behavioural suites begin with
# `grant all on all tables in schema public to authenticated`, which re-grants
# TRUNCATE and therefore hides what 0039 actually did. This runner applies the
# migrations, reproduces Supabase's default client grants, re-applies 0039, and
# only then asserts — so nothing the fixtures do can mask a migration failure.
#
#   sh supabase/tests/run_migration_checks.sh [database-name]
set -e
DB=${1:-mig}; HERE=$(cd "$(dirname "$0")" && pwd); M="$HERE/../migrations"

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

# Supabase grants ALL on public tables to anon/authenticated by default. Replicate
# that, otherwise there is no TRUNCATE grant for 0039 to revoke and the check is vacuous.
psql -q -v ON_ERROR_STOP=1 -d "$DB" -c "grant all on all tables in schema public to anon, authenticated"

PRE=$(psql -tA -d "$DB" -c "select count(*) from information_schema.role_table_grants
  where table_schema='public' and privilege_type='TRUNCATE' and grantee in ('anon','authenticated')")
if [ "$PRE" -le 0 ]; then
  echo "harness error: expected TRUNCATE grants before 0039, found none" >&2
  exit 1
fi
echo "##### precondition: $PRE TRUNCATE grants present before 0039"

psql -q -v ON_ERROR_STOP=1 -d "$DB" -f "$M/0039_revoke_truncate_public.sql"
echo "##### 0039 re-applied"

if ! output=$(psql -q -v ON_ERROR_STOP=1 -d "$DB" -f "$HERE/migration_privileges.sql" 2>&1); then
  printf '%s\n' "$output" | sed 's/^psql:[^ ]* //'
  echo "migration privilege checks failed with a database error." >&2
  exit 1
fi
printf '%s\n' "$output" | grep -v '^$' | sed 's/^psql:[^ ]* //'
case "$output" in
  *'FAIL '*) echo "migration privilege checks reported a failed assertion." >&2; exit 1 ;;
esac
echo "##### migration privilege checks passed"
