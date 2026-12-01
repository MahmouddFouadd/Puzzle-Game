#!/bin/sh
# Applies all migrations to a scratch Postgres database and runs every SQL test in order.
# Usage (as a Postgres superuser):  sh supabase/tests/run_all.sh <database-name>
set -e
DB=${1:-t}; HERE=$(cd "$(dirname "$0")" && pwd); M="$HERE/../migrations"
psql -q -c "drop database if exists $DB" -c "create database $DB"
psql -q -v ON_ERROR_STOP=1 -d "$DB" -f "$HERE/stub_supabase_schemas.sql"
# Migrations 0064 and 0065 contain published Detective content authored by this
# deterministic fixture user. Seed it before migrations create the FK-bearing
# application tables; this is test data only and does not relax the FK in any
# environment.
psql -q -v ON_ERROR_STOP=1 -d "$DB" -c \
  "insert into auth.users (id, email) values ('e4c4f81c-c8ed-4e43-8447-d1394951cb3d', 'migration-fixture@test.local') on conflict (id) do nothing"
for f in "$M"/*.sql; do psql -q -v ON_ERROR_STOP=1 -d "$DB" -f "$f"; done
for f in lifecycle_and_security rules_overrides rules_frozen_when_published rooms_lifecycle game_engine content_import_security player_hosted_rooms voice_chat_policies detective_content_gates; do
  echo "##### $f"
  if ! output=$(psql -q -v ON_ERROR_STOP=1 -d "$DB" -f "$HERE/$f.sql" 2>&1); then
    printf '%s\n' "$output" | grep -v '^$' | sed 's/^psql:[^ ]*:[0-9]*: //'
    echo "SQL suite $f failed with a database error." >&2
    exit 1
  fi
  printf '%s\n' "$output" | grep -v '^$' | sed 's/^psql:[^ ]*:[0-9]*: //'
  case "$output" in
    *'FAIL '*) echo "SQL suite $f reported a failed assertion." >&2; exit 1 ;;
  esac
done
