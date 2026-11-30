#!/bin/sh
# Replays 0052_detective_question_options_rebalancing.sql on a database rebuilt
# from every migration and proves the result matches production.
#
# The migration is data-only: it rewrites options/answer_key for 96 production
# question ids. A clean rebuild contains none of those rows, so "applying it to
# an empty database" cannot show whether the body is correct. This script
# therefore rebuilds the schema, seeds those 96 ids with a three-option stub
# (the pre-repair shape), replays the migration twice, and checks:
#
#   * the first run updates all 96 rows, the second run updates 0 (idempotent),
#   * the resulting question state hashes to the production hash,
#   * 83 rows end up with four options and 13 with the true/false pair,
#   * no question has two options with the same id,
#   * every answer key points at an option that exists,
#   * every option carries English and Arabic text.
#
# Usage (as a Postgres superuser):  sh supabase/tests/run_0052_replay.sh <database-name>
# Exit status 0 means every check passed.
set -e
DB=${1:-t52}
HERE=$(cd "$(dirname "$0")" && pwd)
M="$HERE/../migrations"
MIG="$M/0052_detective_question_options_rebalancing.sql"
CASE='00000000-0000-0000-0000-000000005200'
VER='00000000-0000-0000-0000-000000005201'
USER='00000000-0000-0000-0000-0000000000f1'

# Recorded from production (read-only export, 2026-11-30): md5 over
# id||'~'||options||'~'||answer_key for every row this migration targets.
PRODUCTION_HASH=5b0de376719cfd6ebccea401299ae7be
EXPECTED_ROWS=96
EXPECTED_FOUR=83
EXPECTED_BOOL=13

psql -q -c "drop database if exists $DB" -c "create database $DB"
psql -q -v ON_ERROR_STOP=1 -d "$DB" -f "$HERE/stub_supabase_schemas.sql"
for f in "$M"/*.sql; do psql -q -v ON_ERROR_STOP=1 -d "$DB" -f "$f"; done

ids=$(grep -oE "\('[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}'::uuid" "$MIG" \
  | sed "s/^('//; s/'::uuid$//" \
  | grep -v '^00000000-0000-0000-0000-000000000000$')
count=$(printf '%s\n' "$ids" | wc -l | tr -d ' ')
if [ "$count" != "$EXPECTED_ROWS" ]; then
  echo "FAIL migration carries $count ids, expected $EXPECTED_ROWS" >&2
  exit 1
fi
values=$(printf "%s\n" "$ids" | sed "s/^/('/" | sed "s/$/'::uuid)/" | paste -sd, -)

psql -q -v ON_ERROR_STOP=1 -d "$DB" <<SQL
insert into auth.users (id, email) values ('$USER', 'replay@example.test');
insert into public.detective_cases (id, slug, title, title_ar, status, created_by)
values ('$CASE', 'migration-0052-replay', 'Replay', 'إعادة', 'DRAFT', '$USER');
insert into public.detective_case_versions (id, case_id, version_number, status, created_by)
values ('$VER', '$CASE', 1, 'DRAFT', '$USER');
insert into public.detective_questions (id, version_id, question_type, prompt, prompt_ar, options, answer_key)
select v.id, '$VER', 'MULTIPLE_CHOICE', 'replay', 'إعادة',
       '[{"id":"a","text":"x","text_ar":"x"},{"id":"b","text":"y","text_ar":"y"},{"id":"c","text":"z","text_ar":"z"}]'::jsonb,
       '{"option_id":"a"}'::jsonb
from (values $values) v(id);
SQL

first=$(psql -v ON_ERROR_STOP=1 -d "$DB" -f "$MIG" 2>&1)
second=$(psql -v ON_ERROR_STOP=1 -d "$DB" -f "$MIG" 2>&1)
tag1=$(printf '%s\n' "$first" | grep -oE 'UPDATE [0-9]+' | head -1)
tag2=$(printf '%s\n' "$second" | grep -oE 'UPDATE [0-9]+' | head -1)
echo "first run:  ${tag1:-no UPDATE reported}"
echo "second run: ${tag2:-no UPDATE reported}"
if [ "$tag1" != "UPDATE $EXPECTED_ROWS" ]; then
  echo "FAIL first run should update $EXPECTED_ROWS rows" >&2
  exit 1
fi
if [ "$tag2" != "UPDATE 0" ]; then
  echo "FAIL second run should be a no-op" >&2
  exit 1
fi

psql -q -v ON_ERROR_STOP=1 -d "$DB" <<SQL
do \$\$
declare
  n int;
  h text;
  fails int := 0;
  v_ver uuid := '$VER';
begin
  select count(*) into n from public.detective_questions where version_id = v_ver;
  if n <> $EXPECTED_ROWS then
    raise notice 'FAIL replay seeded % row(s), expected $EXPECTED_ROWS', n; fails := fails + 1;
  else
    raise notice 'PASS all $EXPECTED_ROWS target rows exist after replay';
  end if;

  select md5(string_agg(id::text || '~' || options::text || '~' || answer_key::text, '|' order by id))
    into h from public.detective_questions where version_id = v_ver;
  if h <> '$PRODUCTION_HASH' then
    raise notice 'FAIL replayed question state does not match production (hash %)', h; fails := fails + 1;
  else
    raise notice 'PASS replayed question state matches production hash';
  end if;

  select count(*) into n from public.detective_questions
   where version_id = v_ver and jsonb_array_length(options) = 4;
  if n <> $EXPECTED_FOUR then
    raise notice 'FAIL % four-option rows, expected $EXPECTED_FOUR', n; fails := fails + 1;
  else
    raise notice 'PASS $EXPECTED_FOUR four-option rows restored';
  end if;

  select count(*) into n from public.detective_questions
   where version_id = v_ver and jsonb_array_length(options) = 2 and answer_key ? 'value';
  if n <> $EXPECTED_BOOL then
    raise notice 'FAIL % true/false rows, expected $EXPECTED_BOOL', n; fails := fails + 1;
  else
    raise notice 'PASS $EXPECTED_BOOL true/false option pairs restored';
  end if;

  select count(*) into n from (
    select q.id
      from public.detective_questions q, jsonb_array_elements(q.options) o
     where q.version_id = v_ver
     group by q.id, o.value->>'id'
    having count(*) > 1
  ) d;
  if n > 0 then
    raise notice 'FAIL % question(s) have duplicate option ids', n; fails := fails + 1;
  else
    raise notice 'PASS no question has duplicate option ids';
  end if;

  select count(*) into n
    from public.detective_questions q
   where q.version_id = v_ver
     and not exists (
       select 1 from jsonb_array_elements(q.options) o
        where o.value->>'id' = coalesce(q.answer_key->>'option_id', q.answer_key->>'value'));
  if n > 0 then
    raise notice 'FAIL % answer key(s) point at an option that does not exist', n; fails := fails + 1;
  else
    raise notice 'PASS every answer key resolves to an existing option';
  end if;

  select count(*) into n
    from public.detective_questions q
   where q.version_id = v_ver
     and exists (
       select 1 from jsonb_array_elements(q.options) o
        where coalesce(o.value->>'text', '') = '' or coalesce(o.value->>'text_ar', '') = '');
  if n > 0 then
    raise notice 'FAIL % question(s) have an option missing English or Arabic text', n; fails := fails + 1;
  else
    raise notice 'PASS every option carries English and Arabic text';
  end if;

  if fails > 0 then
    raise exception '0052 replay: % check(s) failed', fails;
  end if;
  raise notice '0052 replay: all checks passed';
end \$\$;
SQL
