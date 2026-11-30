-- Migration-level privilege assertions.
--
-- Runs BEFORE any test fixture can re-grant privileges, so the suites' own
-- `grant all on all tables` setup can never mask the migration outcome
-- (Phase 0.6 F3 / Phase 0.8 F13).
--
-- Expected state when this file runs (prepared by run_migration_checks.sh):
--   1. stub Supabase schemas + every migration applied;
--   2. client roles granted ALL on public tables, the way Supabase does by default;
--   3. 0039 re-applied on top of that, exactly as it will run in production.
-- Step 2 is necessary: on a bare local PostgreSQL there is nothing to revoke,
-- so a plain build would make this file vacuously pass.
\pset tuples_only on
\set ON_ERROR_STOP on

do $$
declare n int; r text;
begin
  -- ---------- 1. no client role may hold TRUNCATE (0039) ----------
  select count(*) into n
  from information_schema.role_table_grants
  where table_schema = 'public' and privilege_type = 'TRUNCATE' and grantee in ('anon', 'authenticated');
  if n <> 0 then
    raise exception 'FAIL % TRUNCATE grants still held by anon/authenticated after 0039', n;
  end if;
  raise notice 'ok 0039: no anon/authenticated TRUNCATE grant survives on any public table';

  -- ---------- 2. 0039 must be surgical: the legitimate DML grants stay ----------
  select string_agg(distinct privilege_type, ',' order by privilege_type) into r
  from information_schema.role_table_grants
  where table_schema = 'public' and table_name = 'rooms' and grantee = 'authenticated';
  if r is null or r not like '%DELETE%' or r not like '%INSERT%' or r not like '%SELECT%' or r not like '%UPDATE%' then
    raise exception 'FAIL 0039 removed legitimate privileges on rooms (now: %)', coalesce(r, 'none');
  end if;
  select count(*) into n
  from information_schema.role_table_grants
  where table_schema = 'public' and grantee = 'authenticated' and privilege_type = 'SELECT';
  if n < 80 then raise exception 'FAIL only % SELECT grants left for authenticated after 0039', n; end if;
  raise notice 'ok 0039 removes TRUNCATE only; SELECT/INSERT/UPDATE/DELETE are untouched';

  -- ---------- 3. RLS on every public table ----------
  select count(*) into n
  from pg_class c join pg_namespace ns on ns.oid = c.relnamespace
  where ns.nspname = 'public' and c.relkind = 'r' and not c.relrowsecurity;
  if n <> 0 then raise exception 'FAIL % public tables have RLS disabled', n; end if;
  raise notice 'ok every public table has row level security enabled';

  -- ---------- 4. schema-size regression guard ----------
  select count(*) into n
  from pg_class c join pg_namespace ns on ns.oid = c.relnamespace
  where ns.nspname = 'public' and c.relkind = 'r';
  if n <> 89 then raise exception 'FAIL expected 89 public tables, found %', n; end if;
  raise notice 'ok 89 public tables after 0001-0056';

  -- ---------- 5. revoked privileged functions (0038) ----------
  if has_function_privilege('authenticated', 'public.apply_score(uuid,text,integer,uuid,uuid,text)', 'EXECUTE') then
    raise exception 'FAIL authenticated can still execute apply_score';
  end if;
  if has_function_privilege('anon', 'public.apply_score(uuid,text,integer,uuid,uuid,text)', 'EXECUTE') then
    raise exception 'FAIL anon can execute apply_score';
  end if;
  if has_function_privilege('authenticated', 'public.detective_lock_session(uuid)', 'EXECUTE') then
    raise exception 'FAIL authenticated can execute detective_lock_session';
  end if;
  raise notice 'ok apply_score and detective_lock_session are not client-executable';

  -- ---------- 6. the legitimate player-facing RPCs keep their grants ----------
  if not has_function_privilege('authenticated', 'public.submit_detective_answer(uuid,uuid,jsonb,uuid)', 'EXECUTE') then
    raise exception 'FAIL authenticated lost EXECUTE on submit_detective_answer';
  end if;
  if not exists (
    select 1 from pg_proc p join pg_namespace ns on ns.oid = p.pronamespace
    where ns.nspname = 'public' and p.proname = 'join_room'
      and has_function_privilege('authenticated', p.oid, 'EXECUTE')) then
    raise exception 'FAIL authenticated lost EXECUTE on join_room';
  end if;
  raise notice 'ok join_room and submit_detective_answer remain callable by authenticated';

  -- ---------- 7. submission uniqueness (0037) ----------
  if not exists (
    select 1 from pg_constraint
    where conrelid = 'public.detective_submissions'::regclass
      and conname = 'detective_submissions_session_question_user_key' and contype = 'u') then
    raise exception 'FAIL 0037 uniqueness constraint missing';
  end if;
  raise notice 'ok 0037: (session, question, submitted_by) is unique';

  -- ---------- 8. public case assets bucket (0035) ----------
  if not exists (select 1 from storage.buckets where id = 'detective-case-assets' and public) then
    raise exception 'FAIL 0035: detective-case-assets bucket is missing or not public';
  end if;
  raise notice 'ok 0035: detective-case-assets bucket exists and is public';

  -- ---------- 9. 0039 must not have changed function grants either ----------
  if has_function_privilege('anon', 'public.detective_lock_session(uuid)', 'EXECUTE') then
    raise exception 'FAIL anon can execute detective_lock_session';
  end if;
  if has_function_privilege('anon', 'public.apply_score(uuid,text,integer,uuid,uuid,text)', 'EXECUTE') then
    raise exception 'FAIL anon can execute apply_score';
  end if;
  raise notice 'ok 0039 left function privileges exactly as 0036/0038 set them';
end $$;
