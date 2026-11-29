-- Phase 0.9.1 — Detective Studio asset uploader: Storage policy contract.
--
-- Runs after every migration on a scratch database (supabase/tests/run_asset_checks.sh), with
-- Supabase's default table grants for anon/authenticated and RLS actually enforced, so the
-- assertions below are what a real client would experience rather than what the SQL text says.
\pset tuples_only on
\set ON_ERROR_STOP on

-- ---------- fixture: one ADMIN (story.manage) and one PLAYER ----------
insert into auth.users (id, email) values
  ('00000000-0000-4000-8000-0000000000a1', 'asset-admin@test.local'),
  ('00000000-0000-4000-8000-0000000000b2', 'asset-player@test.local')
on conflict (id) do nothing;
insert into user_roles (user_id, role) values ('00000000-0000-4000-8000-0000000000a1', 'ADMIN') on conflict do nothing;

do $$
declare n int; wc text; q text; pol record; granted text;
begin
  -- ---------- 1. bucket configuration (0035) ----------
  select count(*) into n
  from storage.buckets
  where id = 'detective-case-assets' and public
    and file_size_limit = 5242880
    and allowed_mime_types @> array['image/jpeg', 'image/png', 'image/webp']
    and array_length(allowed_mime_types, 1) = 3;
  if n <> 1 then raise exception 'FAIL detective-case-assets bucket is missing, private, or has the wrong limits/MIME types'; end if;
  raise notice 'ok bucket: public, 5 MiB, jpeg/png/webp only';

  -- ---------- 2. the remaining policies, authenticated only ----------
  select count(*) into n
  from pg_policies
  where schemaname = 'storage' and tablename = 'objects' and policyname like 'detective_case_assets_%';
  if n <> 3 then raise exception 'FAIL expected 3 detective_case_assets_* policies after 0044, found %', n; end if;

  -- 0044 removed the client INSERT policy: the only writer is the validating Edge Function.
  if exists (
    select 1 from pg_policies
    where schemaname = 'storage' and tablename = 'objects' and cmd = 'INSERT'
      and policyname like 'detective_case_assets_%'
  ) then
    raise exception 'FAIL a client INSERT policy for case assets still exists';
  end if;
  raise notice 'ok no client INSERT policy remains for case assets (0044)';

  for pol in
    select policyname, cmd, roles::text[] as pol_roles
    from pg_policies
    where schemaname = 'storage' and tablename = 'objects' and policyname like 'detective_case_assets_%'
  loop
    granted := array_to_string(pol.pol_roles, ',');
    if granted <> 'authenticated' then
      raise exception 'FAIL % is granted to % instead of authenticated only', pol.policyname, granted;
    end if;
    if pol.policyname = 'detective_case_assets_admin_read' and pol.cmd <> 'SELECT' then
      raise exception 'FAIL read policy has command %', pol.cmd;
    end if;
  end loop;
  if not exists (select 1 from pg_policies where schemaname='storage' and tablename='objects' and policyname='detective_case_assets_admin_read') then
    raise exception 'FAIL 0041 did not add the admin SELECT policy';
  end if;
  raise notice 'ok every remaining case-asset policy is authenticated-only (never anon/PUBLIC)';

  -- ---------- 3. key grammar (0042) is still enforced by the helper ----------
  if public.detective_case_asset_key_ok('cases/11111111-1111-4111-8111-111111111111/cover/' || repeat('a', 64) || '.png') is not true then
    raise exception 'FAIL the key helper rejects a well-formed key';
  end if;
  if public.detective_case_asset_key_ok('stray-cover.png') is not false then
    raise exception 'FAIL the key helper accepts a key outside cases/<uuid>/<kind>/';
  end if;
  if public.detective_case_asset_key_ok('cases/11111111-1111-4111-8111-111111111111/cover/../../other-case/secret.png') is not false then
    raise exception 'FAIL the key helper accepts a traversal key';
  end if;
  if public.detective_case_asset_key_ok('cases/11111111-1111-4111-8111-111111111111/cover/' || repeat('a', 64) || '.svg') is not false then
    raise exception 'FAIL the key helper accepts a .svg key';
  end if;
  if public.detective_case_asset_key_ok('cases/11111111-1111-4111-8111-111111111111/avatar/' || repeat('a', 64) || '.png') is not false then
    raise exception 'FAIL the key helper accepts an unknown asset kind';
  end if;
  raise notice 'ok the 0042 key helper still accepts a namespaced key and rejects stray/traversal/.svg/unknown-kind keys';

  select qual into q from pg_policies where schemaname='storage' and tablename='objects' and policyname='detective_case_assets_admin_read';
  if q is null or q not like '%story.manage%' then raise exception 'FAIL read policy does not require story.manage: %', q; end if;
  raise notice 'ok read policy requires story.manage';

  -- 0035's delete policy stays exactly as it was: an older key can still be removed.
  select qual into q from pg_policies where schemaname='storage' and tablename='objects' and policyname='detective_case_assets_admin_delete';
  if q is null or q not like '%story.manage%' or q like '%string_to_array%' then
    raise exception 'FAIL delete policy changed from 0035: %', q;
  end if;
  raise notice 'ok delete policy is unchanged from 0035 (story.manage, any key in the bucket)';
end $$;

-- ---------- 4. behaviour as an administrator with story.manage ----------
-- One object stands in for what the Edge Function writes with the service role. It is created as the
-- migration owner, which bypasses RLS exactly as the service role does.
insert into storage.objects (bucket_id, name) values
  ('detective-case-assets', 'cases/11111111-1111-4111-8111-111111111111/cover/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa.png');

set role authenticated;
select set_config('app.uid', '00000000-0000-4000-8000-0000000000a1', false);

do $$
declare n int;
begin
  begin
    insert into storage.objects (bucket_id, name) values
      ('detective-case-assets', 'cases/11111111-1111-4111-8111-111111111111/cover/dddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd.png');
    raise exception 'FAIL an administrator could upload directly to storage (0044 should have removed the policy)';
  exception when insufficient_privilege then null;
  end;
  raise notice 'ok direct upload is denied even for a story.manage administrator (server-side validation only)';

  begin
    insert into storage.objects (bucket_id, name) values ('detective-case-assets', 'stray-cover.png');
    raise exception 'FAIL upload policy accepted a key outside cases/<id>/<kind>/';
  exception when insufficient_privilege then null;
  end;
  raise notice 'ok a key outside the case namespace is denied';

  begin
    insert into storage.objects (bucket_id, name) values
      ('detective-case-assets', 'cases/11111111-1111-4111-8111-111111111111/cover/../../other-case/secret.png');
    raise exception 'FAIL upload policy accepted a traversal key';
  exception when insufficient_privilege then null;
  end;
  raise notice 'ok a traversal key is denied';

  begin
    insert into storage.objects (bucket_id, name) values
      ('detective-case-assets', 'cases/11111111-1111-4111-8111-111111111111/cover/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa.svg');
    raise exception 'FAIL upload policy accepted a .svg key';
  exception when insufficient_privilege then null;
  end;
  raise notice 'ok a non-image extension is denied';

  begin
    insert into storage.objects (bucket_id, name) values
      ('detective-case-assets', 'cases/11111111-1111-4111-8111-111111111111/avatar/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa.png');
    raise exception 'FAIL upload policy accepted an unknown asset kind';
  exception when insufficient_privilege then null;
  end;
  raise notice 'ok an unknown asset kind is denied';

  select count(*) into n from storage.objects where bucket_id = 'detective-case-assets';
  if n <> 1 then raise exception 'FAIL administrator sees % case-asset objects, expected 1', n; end if;
  raise notice 'ok the 0041 SELECT policy lets the studio list its own case assets';
end $$;

-- ---------- 5. a player can neither write nor list case assets ----------
select set_config('app.uid', '00000000-0000-4000-8000-0000000000b2', false);

do $$
declare n int;
begin
  begin
    insert into storage.objects (bucket_id, name) values
      ('detective-case-assets', 'cases/11111111-1111-4111-8111-111111111111/cover/bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb.png');
    raise exception 'FAIL a player uploaded a case asset';
  exception when insufficient_privilege then null;
  end;
  raise notice 'ok a signed-in player cannot upload case assets';

  delete from storage.objects where bucket_id = 'detective-case-assets';
  get diagnostics n = row_count;
  if n <> 0 then raise exception 'FAIL a player deleted % case asset(s)', n; end if;

  select count(*) into n from storage.objects where bucket_id = 'detective-case-assets';
  if n <> 0 then raise exception 'FAIL a player can list % case assets', n; end if;
  raise notice 'ok a player can neither delete nor list case assets';
end $$;

-- ---------- 6. anonymous can do neither, and the asset survives both sessions ----------
reset role;
set role anon;

do $$
declare n int;
begin
  begin
    insert into storage.objects (bucket_id, name) values
      ('detective-case-assets', 'cases/11111111-1111-4111-8111-111111111111/cover/cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc.png');
    raise exception 'FAIL an anonymous visitor uploaded a case asset';
  exception when insufficient_privilege then null;
  end;
  raise notice 'ok anonymous upload is denied';

  delete from storage.objects where bucket_id = 'detective-case-assets';
  get diagnostics n = row_count;
  if n <> 0 then raise exception 'FAIL an anonymous visitor deleted % case asset(s)', n; end if;

  select count(*) into n from storage.objects where bucket_id = 'detective-case-assets';
  if n <> 0 then raise exception 'FAIL anonymous can list % case assets', n; end if;
  raise notice 'ok anonymous delete and list are denied';
end $$;

reset role;

do $$
declare n int;
begin
  select count(*) into n from storage.objects where bucket_id = 'detective-case-assets';
  if n <> 1 then raise exception 'FAIL the admin asset did not survive the player/anonymous sessions (% rows)', n; end if;
  raise notice 'ok the uploaded case asset survived every non-admin session';
end $$;

-- ---------- 7. the administrator can still replace and delete (0035 unchanged) ----------
set role authenticated;
select set_config('app.uid', '00000000-0000-4000-8000-0000000000a1', false);

do $$
declare n int;
begin
  update storage.objects set name = 'cases/11111111-1111-4111-8111-111111111111/cover/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa.png'
  where bucket_id = 'detective-case-assets';
  get diagnostics n = row_count;
  if n <> 1 then raise exception 'FAIL administrator could not update a case asset (% rows)', n; end if;

  delete from storage.objects where bucket_id = 'detective-case-assets';
  get diagnostics n = row_count;
  if n <> 1 then raise exception 'FAIL administrator could not delete a case asset (% rows)', n; end if;
  raise notice 'ok administrator replace and delete still work';
end $$;

reset role;
\echo '##### detective asset policy checks passed'
