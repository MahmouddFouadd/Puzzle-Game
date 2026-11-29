-- Phase 0.9.1-A adversarial audit — executes every claim against real PostgreSQL roles.
-- Scratch database only; never applied to staging/production. Untracked audit artifact.
\pset tuples_only on
\pset format aligned
\set ON_ERROR_STOP on

-- ---------------- fixtures ----------------
insert into auth.users (id, email) values
  ('00000000-0000-4000-8000-0000000000a1', 'audit-admin@test.local'),
  ('00000000-0000-4000-8000-0000000000b2', 'audit-player@test.local'),
  ('00000000-0000-4000-8000-0000000000c3', 'audit-editor@test.local'),
  ('00000000-0000-4000-8000-0000000000d4', 'audit-super@test.local')
on conflict (id) do nothing;
insert into user_roles (user_id, role) values
  ('00000000-0000-4000-8000-0000000000a1', 'ADMIN'),
  ('00000000-0000-4000-8000-0000000000c3', 'CONTENT_EDITOR'),
  ('00000000-0000-4000-8000-0000000000d4', 'SUPER_ADMIN')
on conflict do nothing;

-- two real cases, so "another case's folder" is a real folder
insert into detective_cases (id, slug, title, title_ar, status, created_by, case_type, difficulty)
values
  ('11111111-1111-4111-8111-111111111111', 'audit-case-a', 'Case A', 'قضية أ', 'DRAFT', '00000000-0000-4000-8000-0000000000a1', 'FULL', 2),
  ('22222222-2222-4222-8222-222222222222', 'audit-case-b', 'Case B', 'قضية ب', 'DRAFT', '00000000-0000-4000-8000-0000000000a1', 'FULL', 2)
on conflict (id) do nothing;

create table audit_results (id serial primary key, role text, op text, target text, expected text, actual text, finding text);
grant insert, select on audit_results to authenticated, anon;
grant usage on sequence audit_results_id_seq to authenticated, anon;

-- SECURITY INVOKER: every attempt below runs with the caller's privileges, so RLS decides.
create or replace function public.audit_insert(bucket text, objname text) returns text
language plpgsql as $$
begin
  begin
    insert into storage.objects (bucket_id, name) values (bucket, objname);
    return 'ALLOWED';
  exception when insufficient_privilege then return 'DENIED';
  end;
end $$;

create or replace function public.audit_rename(bucket text, from_name text, to_name text) returns text
language plpgsql as $$
declare n int;
begin
  begin
    update storage.objects set name = to_name where bucket_id = bucket and name = from_name;
    get diagnostics n = row_count;
    if n = 0 then return 'NO_ROWS'; end if;
    return 'ALLOWED';
  exception when insufficient_privilege then return 'DENIED';
  end;
end $$;

create or replace function public.audit_delete(bucket text, objname text) returns text
language plpgsql as $$
declare n int;
begin
  delete from storage.objects where bucket_id = bucket and (objname is null or name = objname);
  get diagnostics n = row_count;
  return n::text || ' rows';
end $$;

-- VOLATILE on purpose: a STABLE function sees the snapshot from before the enclosing statement,
-- which hides rows written by other calls in the same INSERT ... VALUES list.
create or replace function public.audit_visible(bucket text) returns text
language plpgsql volatile as $$
declare n int;
begin
  select count(*) into n from storage.objects where bucket_id = bucket;
  return n::text;
end $$;

\echo '################ 1. ANONYMOUS (role anon, no JWT claim) ################'
set role anon;
insert into audit_results (role, op, target, expected, actual) values
  ('anon', 'insert case asset', 'cases/1111/cover/x.png', 'DENIED', public.audit_insert('detective-case-assets', 'cases/11111111-1111-4111-8111-111111111111/cover/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa.png')),
  ('anon', 'insert stray key', 'stray.png', 'DENIED', public.audit_insert('detective-case-assets', 'stray.png')),
  ('anon', 'insert other bucket', 'story-originals/content/x.png', 'DENIED', public.audit_insert('story-originals', 'content/x.png')),
  ('anon', 'select (list)', 'detective-case-assets', '0', public.audit_visible('detective-case-assets')),
  ('anon', 'delete all', 'detective-case-assets', '0 rows', public.audit_delete('detective-case-assets', null)),
  ('anon', 'rename', 'any', 'NO_ROWS', public.audit_rename('detective-case-assets', 'nope.png', 'stray.png'));
reset role;

\echo '################ 2. ADMIN seeds two case folders ################'
set role authenticated;
select set_config('app.uid', '00000000-0000-4000-8000-0000000000a1', false);
insert into audit_results (role, op, target, expected, actual, finding) values
  ('admin', 'insert case A cover', 'cases/1111/cover/h1.png', 'ALLOWED', public.audit_insert('detective-case-assets', 'cases/11111111-1111-4111-8111-111111111111/cover/' || repeat('a', 64) || '.png'), null),
  ('admin', 'insert case B cover', 'cases/2222/cover/h2.png', 'ALLOWED', public.audit_insert('detective-case-assets', 'cases/22222222-2222-4222-8222-222222222222/cover/' || repeat('b', 64) || '.png'), null),
  ('admin', 'insert other bucket', 'story-originals/content/h.png', 'ALLOWED', public.audit_insert('story-originals', 'content/' || repeat('c', 64) || '.png'), 'X-1'),
  ('admin', 'select (list)', 'detective-case-assets', '2', public.audit_visible('detective-case-assets'), null);
reset role;

\echo '################ 3. AUTHENTICATED PLAYER ################'
set role authenticated;
select set_config('app.uid', '00000000-0000-4000-8000-0000000000b2', false);
insert into audit_results (role, op, target, expected, actual) values
  ('player', 'insert into own-case-looking folder', 'cases/1111/cover/p.png', 'DENIED', public.audit_insert('detective-case-assets', 'cases/11111111-1111-4111-8111-111111111111/cover/' || repeat('d', 64) || '.png')),
  ('player', 'insert into another case folder', 'cases/2222/cover/p.png', 'DENIED', public.audit_insert('detective-case-assets', 'cases/22222222-2222-4222-8222-222222222222/cover/' || repeat('e', 64) || '.png')),
  ('player', 'select (list)', 'detective-case-assets', '0', public.audit_visible('detective-case-assets')),
  ('player', 'delete all', 'detective-case-assets', '0 rows', public.audit_delete('detective-case-assets', null)),
  ('player', 'rename admin object', 'cases/1111/cover/h1.png', 'NO_ROWS', public.audit_rename('detective-case-assets', 'cases/11111111-1111-4111-8111-111111111111/cover/' || repeat('a', 64) || '.png', 'stolen.png'));
reset role;

\echo '################ 4. CONTENT EDITOR (story.manage) — path matrix ################'
set role authenticated;
select set_config('app.uid', '00000000-0000-4000-8000-0000000000c3', false);
insert into audit_results (role, op, target, expected, actual, finding) values
  ('editor', 'insert', 'cases/A/cover/<sha>.png',            'ALLOWED', public.audit_insert('detective-case-assets', 'cases/11111111-1111-4111-8111-111111111111/cover/' || repeat('1', 64) || '.png'), null),
  ('editor', 'insert', 'cases/A/scene/<sha>.jpg',            'ALLOWED', public.audit_insert('detective-case-assets', 'cases/11111111-1111-4111-8111-111111111111/scene/' || repeat('2', 64) || '.jpg'), null),
  ('editor', 'insert', 'cases/A/evidence/<sha>.webp',        'ALLOWED', public.audit_insert('detective-case-assets', 'cases/11111111-1111-4111-8111-111111111111/evidence/' || repeat('3', 64) || '.webp'), null),
  ('editor', 'insert', 'cases/A/suspect/<sha>.png',          'ALLOWED', public.audit_insert('detective-case-assets', 'cases/11111111-1111-4111-8111-111111111111/suspect/' || repeat('4', 64) || '.png'), null),
  ('editor', 'insert', 'ANOTHER CASE cases/B/cover',          'ALLOWED', public.audit_insert('detective-case-assets', 'cases/22222222-2222-4222-8222-222222222222/cover/' || repeat('5', 64) || '.png'), 'F-2'),
  ('editor', 'insert', 'stray.png (no namespace)',            'DENIED',  public.audit_insert('detective-case-assets', 'stray.png'), null),
  ('editor', 'insert', 'cases/A/cover/x.svg',                 'DENIED',  public.audit_insert('detective-case-assets', 'cases/11111111-1111-4111-8111-111111111111/cover/x.svg'), null),
  ('editor', 'insert', 'cases/A/cover/x.html',                'DENIED',  public.audit_insert('detective-case-assets', 'cases/11111111-1111-4111-8111-111111111111/cover/x.html'), null),
  ('editor', 'insert', 'cases/A/cover/x.htm',                 'DENIED',  public.audit_insert('detective-case-assets', 'cases/11111111-1111-4111-8111-111111111111/cover/x.htm'), null),
  ('editor', 'insert', 'cases/A/cover/x (no extension)',      'DENIED',  public.audit_insert('detective-case-assets', 'cases/11111111-1111-4111-8111-111111111111/cover/x'), null),
  ('editor', 'insert', 'traversal ../../x.png',               'DENIED',  public.audit_insert('detective-case-assets', 'cases/11111111-1111-4111-8111-111111111111/cover/../../x.png'), null),
  ('editor', 'insert', 'encoded traversal %2e%2e%2f',         'DENIED',  public.audit_insert('detective-case-assets', 'cases/11111111-1111-4111-8111-111111111111/cover/%2e%2e%2fx.png'), null),
  ('editor', 'insert', 'cases/A/cover/.png (dot file)',       'DENIED',  public.audit_insert('detective-case-assets', 'cases/11111111-1111-4111-8111-111111111111/cover/.png'), null),
  ('editor', 'insert', 'cases/A/cover/x.PNG (upper ext)',     'ALLOWED', public.audit_insert('detective-case-assets', 'cases/11111111-1111-4111-8111-111111111111/cover/x.PNG'), 'O-1'),
  ('editor', 'insert', 'cases/not-a-uuid/cover/x.png',        'DENIED',  public.audit_insert('detective-case-assets', 'cases/not-a-uuid/cover/x.png'), null),
  ('editor', 'insert', 'cases/A/avatar/x.png (bad kind)',     'DENIED',  public.audit_insert('detective-case-assets', 'cases/11111111-1111-4111-8111-111111111111/avatar/x.png'), null),
  ('editor', 'insert', 'CASES/A/cover/x.png (upper root)',    'DENIED',  public.audit_insert('detective-case-assets', 'CASES/11111111-1111-4111-8111-111111111111/cover/x.png'), null),
  ('editor', 'insert', 'cases/A/cover/x y.png (space)',       'DENIED',  public.audit_insert('detective-case-assets', 'cases/11111111-1111-4111-8111-111111111111/cover/x y.png'), null),
  ('editor', 'insert', 'cases/A/cover/x.png<newline>',        'DENIED',  public.audit_insert('detective-case-assets', 'cases/11111111-1111-4111-8111-111111111111/cover/x.png' || chr(10)), null),
  ('editor', 'insert', 'cases/A/cover/x.png?x=1 (query)',     'DENIED',  public.audit_insert('detective-case-assets', 'cases/11111111-1111-4111-8111-111111111111/cover/x.png?x=1'), null),
  ('editor', 'insert', 'cases/A/cover//x.png (empty seg)',    'DENIED',  public.audit_insert('detective-case-assets', 'cases/11111111-1111-4111-8111-111111111111/cover//x.png'), null),
  ('editor', 'insert', 'cases/A/cover/x.png/ (trailing /)',   'DENIED',  public.audit_insert('detective-case-assets', 'cases/11111111-1111-4111-8111-111111111111/cover/x.png/'), null),
  ('editor', 'insert', 'cases/A/cover/x.png.exe (double ext)','DENIED',  public.audit_insert('detective-case-assets', 'cases/11111111-1111-4111-8111-111111111111/cover/x.png.exe'), null),
  ('editor', 'insert', 'story-originals/x.png',               'DENIED',  public.audit_insert('detective-case-assets', 'story-originals/x.png'), null),
  ('editor', 'insert', 'cases/A/cover/UPPERHEX.png',          'ALLOWED',  public.audit_insert('detective-case-assets', 'cases/11111111-1111-4111-8111-111111111111/cover/' || repeat('A', 64) || '.png'), 'O-2'),
  ('editor', 'insert', 'cases/A/cover/x.php.png (polyglot name)','ALLOWED', public.audit_insert('detective-case-assets', 'cases/11111111-1111-4111-8111-111111111111/cover/x.php.png'), 'O-3'),
  ('editor', 'select (list)', 'detective-case-assets',         '10',       public.audit_visible('detective-case-assets'), 'F-3');
reset role;

\echo '################ 5. CONTENT EDITOR — rename / delete (namespace bypass?) ################'
set role authenticated;
select set_config('app.uid', '00000000-0000-4000-8000-0000000000c3', false);
insert into audit_results (role, op, target, expected, actual, finding) values
  ('editor', 'rename', 'cases/A/cover/h1.png -> stray.png',  'ALLOWED', public.audit_rename('detective-case-assets', 'cases/11111111-1111-4111-8111-111111111111/cover/' || repeat('a', 64) || '.png', 'stray.png'), 'F-1'),
  ('editor', 'rename', 'stray.png -> stray.svg',             'ALLOWED', public.audit_rename('detective-case-assets', 'stray.png', 'stray.svg'), 'F-1'),
  ('editor', 'delete', 'case B object (not their case)',      '1 rows',  public.audit_delete('detective-case-assets', 'cases/22222222-2222-4222-8222-222222222222/cover/' || repeat('b', 64) || '.png'), 'F-3'),
  ('editor', 'delete', 'stray.svg',                          '1 rows',  public.audit_delete('detective-case-assets', 'stray.svg'), null),
  ('editor', 'select (list) after deletes', 'detective-case-assets', '8', public.audit_visible('detective-case-assets'), null);
reset role;

\echo '################ 6. ADMIN and SUPER ADMIN ################'
set role authenticated;
select set_config('app.uid', '00000000-0000-4000-8000-0000000000a1', false);
insert into audit_results (role, op, target, expected, actual) values
  ('admin', 'select (list)', 'detective-case-assets', '8', public.audit_visible('detective-case-assets')),
  ('admin', 'delete all in bucket', 'detective-case-assets', '8 rows', public.audit_delete('detective-case-assets', null));
reset role;
set role authenticated;
select set_config('app.uid', '00000000-0000-4000-8000-0000000000d4', false);
insert into audit_results (role, op, target, expected, actual) values
  ('super', 'insert case asset', 'cases/A/cover/s.png', 'ALLOWED', public.audit_insert('detective-case-assets', 'cases/11111111-1111-4111-8111-111111111111/cover/' || repeat('f', 64) || '.png')),
  ('super', 'delete all in bucket', 'detective-case-assets', '1 rows', public.audit_delete('detective-case-assets', null));
reset role;

\echo '################ 7. RESULT MATRIX ################'
select role, op, target, expected, actual, coalesce(finding, '-') as finding,
       case when expected = actual then 'MATCH' else 'MISMATCH' end as verdict
from audit_results order by id;

do $$
declare bad int; r record;
begin
  select count(*) into bad from audit_results where expected <> actual;
  if bad > 0 then
    for r in select * from audit_results where expected <> actual loop
      raise warning 'MISMATCH % / % / % expected % got %', r.role, r.op, r.target, r.expected, r.actual;
    end loop;
    raise exception 'AUDIT FAILED: % expectations not met', bad;
  end if;
  raise notice 'AUDIT: all % executed expectations matched', (select count(*) from audit_results);
end $$;

\echo '################ 8. EFFECTIVE POLICY INVENTORY ################'
select polname, cmd, roles, qual, with_check
from (
  select policyname as polname, cmd, array_to_string(roles, ',') as roles,
         coalesce(qual, '-') as qual, coalesce(with_check, '-') as with_check
  from pg_policies where schemaname = 'storage' and tablename = 'objects'
    and policyname like 'detective_case_assets_%'
) p order by cmd, polname;

\echo '################ 9. BUCKET CONFIGURATION ################'
select id, public, file_size_limit, array_to_string(allowed_mime_types, ',') as mime
from storage.buckets order by id;

\echo '################ 11. ALL storage.objects policies (both buckets) ################'
select policyname, cmd, array_to_string(roles, ',') as roles, coalesce(qual, '-') as qual, coalesce(with_check, '-') as with_check
from pg_policies where schemaname = 'storage' and tablename = 'objects' order by policyname;

\echo '################ 10. AUDIT PASSED ################'
