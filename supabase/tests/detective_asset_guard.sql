-- Phase 0.9.1-B — executable checks for migration 0042 (UPDATE namespace guard, reference
-- protection) and 0043 (cleanup queue RLS). Runs against real PostgreSQL roles.
\pset tuples_only on
\pset format aligned
\set ON_ERROR_STOP on

-- ----------------------------- fixtures -------------------------------------
insert into auth.users (id, email) values
  ('00000000-0000-4000-8000-0000000000a1', 'guard-admin@test.local'),
  ('00000000-0000-4000-8000-0000000000b2', 'guard-player@test.local'),
  ('00000000-0000-4000-8000-0000000000c3', 'guard-editor@test.local')
on conflict (id) do nothing;
insert into user_roles (user_id, role) values
  ('00000000-0000-4000-8000-0000000000a1', 'ADMIN'),
  ('00000000-0000-4000-8000-0000000000c3', 'CONTENT_EDITOR')
on conflict do nothing;

create table guard_results (id serial primary key, step text, op text, target text, expected text, actual text);
grant insert, select on guard_results to authenticated, anon;
grant usage on sequence guard_results_id_seq to authenticated, anon;

create or replace function public.guard_upd(bucket text, from_name text, to_name text) returns text
language plpgsql as $$
declare n int;
begin
  update storage.objects set name = to_name where bucket_id = bucket and name = from_name;
  get diagnostics n = row_count;
  if n = 0 then return 'NO_ROWS'; end if;
  return 'ALLOWED';
exception when sqlstate '42501' then return 'DENIED';
           when sqlstate '23503' then return 'BLOCKED';
end $$;

create or replace function public.guard_upd_noop(bucket text, objname text) returns text
language plpgsql as $$
declare n int;
begin
  update storage.objects set name = objname where bucket_id = bucket and name = objname;
  get diagnostics n = row_count;
  return case when n = 0 then 'NO_ROWS' else 'ALLOWED' end;
end $$;

create or replace function public.guard_del(bucket text, objname text) returns text
language plpgsql as $$
declare n int;
begin
  delete from storage.objects where bucket_id = bucket and name = objname;
  get diagnostics n = row_count;
  if n = 0 then return 'NO_ROWS'; end if;
  return 'DELETED';
exception when sqlstate '23503' then return 'IN_USE';
           when sqlstate '42501' then return 'DENIED';
end $$;

create or replace function public.guard_set_cover(p_case uuid, p_ref text) returns text
language plpgsql as $$
begin
  update detective_cases set cover_image_path = p_ref where id = p_case;
  return 'ALLOWED';
exception when sqlstate '23503' then return 'MISSING';
           when sqlstate '42501' then return 'DENIED';
end $$;

create or replace function public.guard_insert_scene(p_version uuid, p_pos int, p_path text) returns text
language plpgsql as $$
begin
  insert into detective_scenes (version_id, position, title, title_ar, image_path)
  values (p_version, p_pos, 's' || p_pos, 'م' || p_pos, p_path);
  return 'ALLOWED';
exception when sqlstate '23503' then return 'MISSING';
           when sqlstate '42501' then return 'DENIED';
end $$;

create or replace function public.guard_queue_insert(p_path text) returns text
language plpgsql as $$
begin
  insert into detective_asset_cleanups (object_path) values (p_path);
  return 'ALLOWED';
exception when sqlstate '42501' then return 'DENIED';
           when unique_violation then return 'ALLOWED';
end $$;

-- VOLATILE on purpose: a STABLE function cannot see rows written earlier in the same statement.
create or replace function public.guard_queue_visible() returns text
language plpgsql volatile as $$
declare n int;
begin
  select count(*) into n from detective_asset_cleanups;
  return n::text;
end $$;

create or replace function public.guard_legacy_visible() returns text
language plpgsql volatile as $$
declare n int;
begin
  select count(*) into n from storage.objects where name = 'legacy/cover.png';
  return n::text;
end $$;

-- objects (created as the migration owner: these stand in for files uploaded through Storage)
insert into storage.objects (bucket_id, name) values
  ('detective-case-assets', 'cases/11111111-1111-4111-8111-111111111111/cover/'                 || repeat('a', 64) || '.png'),
  ('detective-case-assets', 'cases/11111111-1111-4111-8111-111111111111/scene/'                 || repeat('b', 64) || '.png'),
  ('detective-case-assets', 'cases/11111111-1111-4111-8111-111111111111/evidence/'              || repeat('c', 64) || '.png'),
  ('detective-case-assets', 'cases/11111111-1111-4111-8111-111111111111/suspect/'               || repeat('d', 64) || '.png'),
  ('detective-case-assets', 'cases/11111111-1111-4111-8111-111111111111/cover/'                 || repeat('e', 64) || '.png'),
  ('detective-case-assets', 'cases/11111111-1111-4111-8111-111111111111/cover/'                 || repeat('9', 64) || '.png'),
  ('detective-case-assets', 'cases/22222222-2222-4222-8222-222222222222/cover/'                 || repeat('f', 64) || '.png'),
  ('detective-case-assets', 'legacy/cover.png');

insert into detective_cases (id, slug, title, title_ar, status, created_by, cover_image_path) values
  ('11111111-1111-4111-8111-111111111111', 'guard-a', 'Guard A', 'ق أ', 'DRAFT', '00000000-0000-4000-8000-0000000000a1',
   'https://proj.supabase.co/storage/v1/object/public/detective-case-assets/cases/11111111-1111-4111-8111-111111111111/cover/' || repeat('a', 64) || '.png'),
  ('22222222-2222-4222-8222-222222222222', 'guard-b', 'Guard B', 'ق ب', 'DRAFT', '00000000-0000-4000-8000-0000000000a1', null)
on conflict (id) do nothing;

insert into detective_case_versions (id, case_id, version_number, created_by) values
  ('33333333-3333-4333-8333-333333333333', '11111111-1111-4111-8111-111111111111', 1, '00000000-0000-4000-8000-0000000000a1'),
  ('44444444-4444-4444-8444-444444444444', '22222222-2222-4222-8222-222222222222', 1, '00000000-0000-4000-8000-0000000000a1')
on conflict (id) do nothing;

insert into detective_scenes (id, version_id, position, title, title_ar, image_path) values
  ('55555555-5555-4555-8555-555555555555', '33333333-3333-4333-8333-333333333333', 1, 'S1', 'م1',
   'cases/11111111-1111-4111-8111-111111111111/scene/' || repeat('b', 64) || '.png')
on conflict (id) do nothing;

insert into detective_evidence (id, scene_id, evidence_key, internal_title, public_title, public_title_ar,
  x, y, width, height, zoom_image_path) values
  ('66666666-6666-4666-8666-666666666666', '55555555-5555-4555-8555-555555555555', 'clue', 'Clue', 'Clue', 'دليل',
   10, 10, 20, 20,
   'https://proj.supabase.co/storage/v1/object/public/detective-case-assets/cases/11111111-1111-4111-8111-111111111111/evidence/' || repeat('c', 64) || '.png')
on conflict (id) do nothing;

insert into detective_suspects (id, version_id, name, name_ar, portrait_path) values
  ('77777777-7777-4777-8777-777777777777', '33333333-3333-4333-8333-333333333333', 'S', 'س',
   'cases/11111111-1111-4111-8111-111111111111/suspect/' || repeat('d', 64) || '.png')
on conflict (id) do nothing;

-- ----------------------------- A. UPDATE guard ------------------------------
set role authenticated;
select set_config('app.uid', '00000000-0000-4000-8000-0000000000c3', false);
insert into guard_results (step, op, target, expected, actual) values
  ('A1', 'metadata-only update on a namespaced object',   'noop', 'ALLOWED', public.guard_upd_noop('detective-case-assets', 'cases/11111111-1111-4111-8111-111111111111/cover/' || repeat('a', 64) || '.png')),
  ('A2', 'metadata-only update on a legacy object',       'noop', 'ALLOWED', public.guard_upd_noop('detective-case-assets', 'legacy/cover.png')),
  ('A3', 'rename inside same case + kind',                'cover/9.. -> cover/8..', 'ALLOWED', public.guard_upd('detective-case-assets', 'cases/11111111-1111-4111-8111-111111111111/cover/' || repeat('9', 64) || '.png', 'cases/11111111-1111-4111-8111-111111111111/cover/' || repeat('8', 64) || '.png')),
  ('A4', 'rename back',                                   'cover/8.. -> cover/9..', 'ALLOWED', public.guard_upd('detective-case-assets', 'cases/11111111-1111-4111-8111-111111111111/cover/' || repeat('8', 64) || '.png', 'cases/11111111-1111-4111-8111-111111111111/cover/' || repeat('9', 64) || '.png')),
  ('A5', 'rename out of the namespace',                   '-> stray.png', 'DENIED', public.guard_upd('detective-case-assets', 'cases/11111111-1111-4111-8111-111111111111/cover/' || repeat('e', 64) || '.png', 'stray.png')),
  ('A6', 'rename into another case folder',               '-> cases/B', 'DENIED', public.guard_upd('detective-case-assets', 'cases/11111111-1111-4111-8111-111111111111/cover/' || repeat('e', 64) || '.png', 'cases/22222222-2222-4222-8222-222222222222/cover/' || repeat('e', 64) || '.png')),
  ('A7', 'rename to another asset kind',                  'cover -> scene', 'DENIED', public.guard_upd('detective-case-assets', 'cases/11111111-1111-4111-8111-111111111111/cover/' || repeat('e', 64) || '.png', 'cases/11111111-1111-4111-8111-111111111111/scene/' || repeat('e', 64) || '.png')),
  ('A8', 'rename to an unsupported extension',            '-> .svg', 'DENIED', public.guard_upd('detective-case-assets', 'cases/11111111-1111-4111-8111-111111111111/cover/' || repeat('e', 64) || '.png', 'cases/11111111-1111-4111-8111-111111111111/cover/' || repeat('e', 64) || '.svg')),
  ('A9', 'rename to an uppercase extension',              '-> .PNG', 'DENIED', public.guard_upd('detective-case-assets', 'cases/11111111-1111-4111-8111-111111111111/cover/' || repeat('e', 64) || '.png', 'cases/11111111-1111-4111-8111-111111111111/cover/' || repeat('e', 64) || '.PNG')),
  ('A10', 'rename to a double extension',                 '-> x.png.exe', 'DENIED', public.guard_upd('detective-case-assets', 'cases/11111111-1111-4111-8111-111111111111/cover/' || repeat('e', 64) || '.png', 'cases/11111111-1111-4111-8111-111111111111/cover/x.png.exe')),
  ('A11', 'rename a legacy object into the namespace',    'legacy -> cases/', 'DENIED', public.guard_upd('detective-case-assets', 'legacy/cover.png', 'cases/11111111-1111-4111-8111-111111111111/cover/legacy.png')),
  ('A12', 'rename an object that is still referenced',    'cover a -> cover 7', 'DENIED', public.guard_upd('detective-case-assets', 'cases/11111111-1111-4111-8111-111111111111/cover/' || repeat('a', 64) || '.png', 'cases/11111111-1111-4111-8111-111111111111/cover/' || repeat('7', 64) || '.png')),
  ('A13', 'editor still sees the legacy object',          'count', '1', public.guard_legacy_visible());
reset role;

set role authenticated;
select set_config('app.uid', '00000000-0000-4000-8000-0000000000b2', false);
insert into guard_results (step, op, target, expected, actual) values
  ('A14', 'player rename', 'cover e', 'NO_ROWS', public.guard_upd('detective-case-assets', 'cases/11111111-1111-4111-8111-111111111111/cover/' || repeat('e', 64) || '.png', 'cases/11111111-1111-4111-8111-111111111111/cover/' || repeat('6', 64) || '.png'));
reset role;

set role anon;
insert into guard_results (step, op, target, expected, actual) values
  ('A15', 'anonymous rename', 'cover e', 'NO_ROWS', public.guard_upd('detective-case-assets', 'cases/11111111-1111-4111-8111-111111111111/cover/' || repeat('e', 64) || '.png', 'cases/11111111-1111-4111-8111-111111111111/cover/' || repeat('6', 64) || '.png'));
reset role;

-- ----------------------------- B. DELETE guard ------------------------------
set role authenticated;
select set_config('app.uid', '00000000-0000-4000-8000-0000000000c3', false);
insert into guard_results (step, op, target, expected, actual) values
  ('B1', 'delete referenced by case cover (URL)',    'cover a',    'IN_USE',  public.guard_del('detective-case-assets', 'cases/11111111-1111-4111-8111-111111111111/cover/' || repeat('a', 64) || '.png')),
  ('B2', 'delete referenced by scene image (key)',   'scene b',    'IN_USE',  public.guard_del('detective-case-assets', 'cases/11111111-1111-4111-8111-111111111111/scene/' || repeat('b', 64) || '.png')),
  ('B3', 'delete referenced by clue close-up (URL)', 'evidence c', 'IN_USE',  public.guard_del('detective-case-assets', 'cases/11111111-1111-4111-8111-111111111111/evidence/' || repeat('c', 64) || '.png')),
  ('B4', 'delete referenced by suspect portrait',    'suspect d',  'IN_USE',  public.guard_del('detective-case-assets', 'cases/11111111-1111-4111-8111-111111111111/suspect/' || repeat('d', 64) || '.png')),
  ('B5', 'delete an unreferenced object',            'cover e',    'DELETED', public.guard_del('detective-case-assets', 'cases/11111111-1111-4111-8111-111111111111/cover/' || repeat('e', 64) || '.png')),
  ('B6', 'delete an unreferenced legacy object',     'legacy',     'DELETED', public.guard_del('detective-case-assets', 'legacy/cover.png'));
reset role;

set role authenticated;
select set_config('app.uid', '00000000-0000-4000-8000-0000000000b2', false);
insert into guard_results (step, op, target, expected, actual) values
  ('B7', 'player delete', 'cover a', 'NO_ROWS', public.guard_del('detective-case-assets', 'cases/11111111-1111-4111-8111-111111111111/cover/' || repeat('a', 64) || '.png'));
reset role;

set role anon;
insert into guard_results (step, op, target, expected, actual) values
  ('B8', 'anonymous delete', 'cover a', 'NO_ROWS', public.guard_del('detective-case-assets', 'cases/11111111-1111-4111-8111-111111111111/cover/' || repeat('a', 64) || '.png'));
reset role;

-- ----------------------------- C. reference writes --------------------------
set role authenticated;
select set_config('app.uid', '00000000-0000-4000-8000-0000000000c3', false);
insert into guard_results (step, op, target, expected, actual) values
  ('C1', 'point a cover at an existing object',   'cover 9 (URL)',  'ALLOWED', public.guard_set_cover('11111111-1111-4111-8111-111111111111', 'https://proj.supabase.co/storage/v1/object/public/detective-case-assets/cases/11111111-1111-4111-8111-111111111111/cover/' || repeat('9', 64) || '.png')),
  ('C2', 'point a cover at a missing object',     'missing key',    'MISSING', public.guard_set_cover('11111111-1111-4111-8111-111111111111', 'cases/11111111-1111-4111-8111-111111111111/cover/' || repeat('0', 64) || '.png')),
  ('C3', 'manual branded path is left alone',     '/brand-assets/c.png', 'ALLOWED', public.guard_set_cover('11111111-1111-4111-8111-111111111111', '/brand-assets/cover.png')),
  ('C4', 'insert a scene with a missing image',   'missing key',    'MISSING', public.guard_insert_scene('33333333-3333-4333-8333-333333333333', 2, 'cases/11111111-1111-4111-8111-111111111111/scene/' || repeat('0', 64) || '.png')),
  ('C5', 'insert a scene with an existing image', 'scene b',        'ALLOWED', public.guard_insert_scene('33333333-3333-4333-8333-333333333333', 3, 'cases/11111111-1111-4111-8111-111111111111/scene/' || repeat('b', 64) || '.png'));
reset role;

-- the guard is a trigger, not RLS: it also fires for a privileged writer
set role authenticated;
select set_config('app.uid', '00000000-0000-4000-8000-0000000000a1', false);
insert into guard_results (step, op, target, expected, actual) values
  ('C6', 'admin points a cover at a missing object', 'missing key', 'MISSING', public.guard_set_cover('11111111-1111-4111-8111-111111111111', 'cases/11111111-1111-4111-8111-111111111111/cover/' || repeat('0', 64) || '.png'));
reset role;
insert into guard_results (step, op, target, expected, actual) values
  ('C7', 'owner (RLS bypassed) points at a missing object', 'missing key', 'MISSING', public.guard_set_cover('11111111-1111-4111-8111-111111111111', 'cases/11111111-1111-4111-8111-111111111111/cover/' || repeat('0', 64) || '.png'));

-- ----------------------------- D. cleanup queue -----------------------------
set role authenticated;
select set_config('app.uid', '00000000-0000-4000-8000-0000000000c3', false);
insert into guard_results (step, op, target, expected, actual) values
  ('D1', 'editor queues a cleanup', 'cover 9', 'ALLOWED', public.guard_queue_insert('cases/11111111-1111-4111-8111-111111111111/cover/' || repeat('9', 64) || '.png')),
  ('D2', 'editor sees the queue',   'count',   '1',       public.guard_queue_visible());
reset role;

set role authenticated;
select set_config('app.uid', '00000000-0000-4000-8000-0000000000b2', false);
insert into guard_results (step, op, target, expected, actual) values
  ('D3', 'player cannot see the queue', 'count', '0', public.guard_queue_visible());
reset role;

set role anon;
insert into guard_results (step, op, target, expected, actual) values
  ('D4', 'anonymous cannot queue', 'cover 9', 'DENIED', public.guard_queue_insert('cases/11111111-1111-4111-8111-111111111111/cover/' || repeat('9', 64) || '.png'));
reset role;

-- ----------------------------- report ---------------------------------------
\echo '################ GUARD MATRIX ################'
select step, op, target, expected, actual,
       case when expected = actual then 'PASS' else 'FAIL' end as verdict
from guard_results order by id;

do $$
declare bad int;
begin
  select count(*) into bad from guard_results where expected <> actual;
  if bad > 0 then
    raise exception 'asset guard checks failed: % assertions', bad;
  end if;
  raise notice 'ok asset guard: all % assertions passed', (select count(*) from guard_results);
end $$;

\echo '################ GUARD CHECKS PASSED ################'
