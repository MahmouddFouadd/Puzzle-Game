-- Phase 0.9.1-B — close the audited UPDATE namespace escape (F-1) and stop referenced objects from
-- being deleted (F-5).
--
-- How the two invariants are enforced:
--   * UPDATE: RLS cannot compare OLD and NEW in the same expression, so the row-level rule lives in
--     public.detective_case_asset_update_ok(id, name), a SECURITY DEFINER helper that reads the
--     stored row. RLS still decides *whether* a row may be updated; the helper decides whether the
--     new name is allowed.
--   * DELETE: a BEFORE DELETE trigger on storage.objects refuses to remove an object that any
--     detective row still references, whatever client issued the delete (Studio, dashboard, script).
--     Reference writes take FOR KEY SHARE on the object row, so a concurrent delete and a concurrent
--     reference write serialise on that row instead of racing.
--
-- Legacy compatibility: objects whose key is not in the cases/<uuid>/<kind>/<file> namespace keep
-- their existing behaviour — they can still be read/deleted, their metadata can be updated, but they
-- cannot be renamed (the app never renames; re-upload to adopt a key into the namespace).
--
-- Rollback (safe: nothing is dropped from existing objects):
--   drop trigger if exists detective_asset_delete_guard on storage.objects;
--   drop function if exists public.detective_asset_delete_guard();
--   drop trigger if exists detective_asset_ref_guard on public.detective_cases;
--   drop trigger if exists detective_asset_ref_guard on public.detective_scenes;
--   drop trigger if exists detective_asset_ref_guard on public.detective_evidence;
--   drop trigger if exists detective_asset_ref_guard on public.detective_suspects;
--   drop function if exists public.detective_asset_ref_guard();
--   drop function if exists public.detective_asset_ref_key(text);
--   drop function if exists public.detective_case_asset_update_ok(uuid, text);
--   drop policy if exists detective_case_assets_admin_update on storage.objects;
--   create policy detective_case_assets_admin_update on storage.objects for update to authenticated
--     using (bucket_id = 'detective-case-assets' and public.has_permission('story.manage'))
--     with check (bucket_id = 'detective-case-assets' and public.has_permission('story.manage'));
--   drop policy if exists detective_case_assets_admin_upload on storage.objects;
--   -- then re-run the 0041 INSERT policy text
--   drop function if exists public.detective_case_asset_key_ok(text);

-- ---------------------------------------------------------------------------------------------
-- 1. Single source of truth for "is this a case-asset key", used by INSERT and by UPDATE.
-- ---------------------------------------------------------------------------------------------
create or replace function public.detective_case_asset_key_ok(p_name text)
returns boolean
language sql
immutable
parallel safe
as $$
  with parts as (select string_to_array(coalesce(p_name, ''), '/') as seg)
  select coalesce(array_length(seg, 1) = 4, false)
     and seg[1] = 'cases'
     and seg[2] ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
     and seg[3] = any (array['cover', 'scene', 'evidence', 'suspect'])
     and seg[4] ~ '^[a-z0-9][a-z0-9._-]*\.(png|jpg|webp)$'
     and seg[4] !~ '\.\.'
  from parts
$$;

comment on function public.detective_case_asset_key_ok(text) is
  'True only for cases/<case-uuid>/<cover|scene|evidence|suspect>/<name>.(png|jpg|webp) with no traversal.';

-- ---------------------------------------------------------------------------------------------
-- 2. Insert policy: same rules as 0041, now sourced from the shared predicate.
-- ---------------------------------------------------------------------------------------------
drop policy if exists detective_case_assets_admin_upload on storage.objects;
create policy detective_case_assets_admin_upload on storage.objects
for insert to authenticated
with check (
  bucket_id = 'detective-case-assets'
  and public.has_permission('story.manage')
  and public.detective_case_asset_key_ok(name)
);

-- ---------------------------------------------------------------------------------------------
-- 3. Update policy: a rename may not escape the namespace, change the case, change the kind, or
--    introduce an unsupported extension. Metadata-only updates and no-op writes stay allowed.
-- ---------------------------------------------------------------------------------------------
create or replace function public.detective_asset_reference_count(p_key text)
returns integer
language sql
stable
security definer
set search_path = public, storage
as $$
  select
      (select count(*) from public.detective_cases
        where cover_image_path = p_key
           or right(cover_image_path, length('/detective-case-assets/' || p_key)) = '/detective-case-assets/' || p_key)
    + (select count(*) from public.detective_scenes
        where image_path = p_key
           or right(image_path, length('/detective-case-assets/' || p_key)) = '/detective-case-assets/' || p_key)
    + (select count(*) from public.detective_evidence
        where zoom_image_path = p_key
           or right(zoom_image_path, length('/detective-case-assets/' || p_key)) = '/detective-case-assets/' || p_key)
    + (select count(*) from public.detective_suspects
        where portrait_path = p_key
           or right(portrait_path, length('/detective-case-assets/' || p_key)) = '/detective-case-assets/' || p_key)
$$;

comment on function public.detective_asset_reference_count(text) is
  'Number of detective rows (cover, scene, clue close-up, suspect portrait) that point at this object key or its public URL.';

create or replace function public.detective_case_asset_update_ok(p_id uuid, p_name text)
returns boolean
language sql
stable
security definer
set search_path = public, storage
as $$
  select case
    when o.id is null then false
    -- no rename (metadata, updated_at, etc.): always fine, including legacy keys
    when o.name = p_name then true
    -- a rename must land on a valid namespaced key
    when not public.detective_case_asset_key_ok(p_name) then false
    -- legacy objects are frozen: they cannot be renamed into the namespace (re-upload instead)
    when not public.detective_case_asset_key_ok(o.name) then false
    -- renaming an object that is still referenced would break the row that points at it
    when public.detective_asset_reference_count(o.name) > 0 then false
    -- ... and may not move to another case or another kind
    else split_part(p_name, '/', 2) = split_part(o.name, '/', 2)
     and split_part(p_name, '/', 3) = split_part(o.name, '/', 3)
  end
  from storage.objects o
  where o.id = p_id
$$;

comment on function public.detective_case_asset_update_ok(uuid, text) is
  'Row-level rename rule for storage.objects; returns false when an UPDATE would escape the case namespace.';

revoke all on function public.detective_asset_reference_count(text) from public;
revoke all on function public.detective_case_asset_update_ok(uuid, text) from public;
grant execute on function public.detective_case_asset_update_ok(uuid, text) to authenticated;

drop policy if exists detective_case_assets_admin_update on storage.objects;
create policy detective_case_assets_admin_update on storage.objects
for update to authenticated
using (
  bucket_id = 'detective-case-assets'
  and public.has_permission('story.manage')
)
with check (
  bucket_id = 'detective-case-assets'
  and public.has_permission('story.manage')
  and public.detective_case_asset_update_ok(id, name)
);

-- ---------------------------------------------------------------------------------------------
-- 4. Reference protection (F-5).
-- ---------------------------------------------------------------------------------------------
-- Bucket-relative key behind a stored reference: a bare key, or an absolute Storage URL for this
-- bucket (public, signed or authenticated route). Anything else returns null and is left alone.
create or replace function public.detective_asset_ref_key(p_ref text)
returns text
language plpgsql
immutable
as $$
declare
  v text := btrim(coalesce(p_ref, ''));
begin
  if v = '' then return null; end if;
  if v ~* '^[a-z][a-z0-9+.-]*://' then
    v := regexp_replace(v, '^https?://[^/]+/storage/v1/object/(public|sign|authenticated)/detective-case-assets/', '', 'i');
    if v ~* '^[a-z][a-z0-9+.-]*://' then return null; end if;
  elsif v ~ '^//' or v ~ ':' then
    return null;                                  -- protocol-relative or opaque scheme
  end if;
  if v !~ '^cases/[0-9a-fA-F-]{36}/(cover|scene|evidence|suspect)/[A-Za-z0-9._-]+$' then return null; end if;
  if position('..' in v) > 0 then return null; end if;
  return v;
end $$;

comment on function public.detective_asset_ref_key(text) is
  'Maps a stored image reference (key or Storage URL of this bucket) to its object key; null for legacy/external values.';

-- Every reference column is discovered at runtime: any *_path column on the four detective tables.
create or replace function public.detective_asset_ref_guard()
returns trigger
language plpgsql
security definer
set search_path = public, storage
as $$
declare
  col text;
  val text;
  old_val text;
  obj_key text;
begin
  for col, val in select e.k, e.v from jsonb_each_text(to_jsonb(new)) as e(k, v) where e.k like '%\_path' loop
    if tg_op = 'UPDATE' then
      old_val := to_jsonb(old) ->> col;
      continue when old_val is not distinct from val;   -- untouched reference: nothing to lock
    end if;
    obj_key := public.detective_asset_ref_key(val);
    continue when obj_key is null;                          -- legacy or external path: not ours
    -- FOR KEY SHARE serialises with a concurrent DELETE of this object, and the existence check
    -- refuses to write a reference to an object that is already gone. PERFORM (not an aggregate)
    -- is required because FOR KEY SHARE cannot be combined with an aggregate.
    perform 1 from storage.objects
    where bucket_id = 'detective-case-assets' and name = obj_key
    for key share;
    if not found then
      raise exception 'detective_asset_missing: %', obj_key using errcode = '23503';
    end if;
  end loop;
  return new;
end $$;

drop trigger if exists detective_asset_ref_guard on public.detective_cases;
create trigger detective_asset_ref_guard before insert or update on public.detective_cases
for each row execute function public.detective_asset_ref_guard();

drop trigger if exists detective_asset_ref_guard on public.detective_scenes;
create trigger detective_asset_ref_guard before insert or update on public.detective_scenes
for each row execute function public.detective_asset_ref_guard();

drop trigger if exists detective_asset_ref_guard on public.detective_evidence;
create trigger detective_asset_ref_guard before insert or update on public.detective_evidence
for each row execute function public.detective_asset_ref_guard();

drop trigger if exists detective_asset_ref_guard on public.detective_suspects;
create trigger detective_asset_ref_guard before insert or update on public.detective_suspects
for each row execute function public.detective_asset_ref_guard();

-- Refuse to delete an object that any detective row still points at. Runs for every deleter,
-- including the Storage dashboard and any script, not only the Studio client.
create or replace function public.detective_asset_delete_guard()
returns trigger
language plpgsql
security definer
set search_path = public, storage
as $$
declare
  key text := old.name;
  n int;
begin
  if old.bucket_id <> 'detective-case-assets' then return old; end if;
  n := public.detective_asset_reference_count(key);
  if n > 0 then
    raise exception 'detective_asset_in_use: % (% references)', key, n using errcode = '23503';
  end if;
  return old;
end $$;

drop trigger if exists detective_asset_delete_guard on storage.objects;
create trigger detective_asset_delete_guard before delete on storage.objects
for each row execute function public.detective_asset_delete_guard();

-- ---------------------------------------------------------------------------------------------
-- 5. Durable, retryable cleanup queue for objects whose post-persist delete failed (F-4).
--    A separate migration owns the table; the guard functions above are independent of it.
-- ---------------------------------------------------------------------------------------------
