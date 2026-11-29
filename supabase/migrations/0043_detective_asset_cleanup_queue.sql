-- Phase 0.9.1-B — durable, retryable cleanup queue (F-4).
--
-- Replacing an image is: upload new -> persist new reference -> delete the previous object. If the
-- last step fails (network, RLS, Storage hiccup) the new reference is already saved, so the replace
-- must not fail — but the stale object must not be forgotten either. Every failed cleanup is
-- recorded here, retried idempotently by the Studio, and removed once the object is gone or is found
-- to still be referenced.
--
-- Rollback:
--   drop table if exists public.detective_asset_cleanups;

create table if not exists public.detective_asset_cleanups (
  id uuid primary key default gen_random_uuid(),
  bucket_id text not null default 'detective-case-assets'
    check (bucket_id = 'detective-case-assets'),
  object_path text not null
    check (public.detective_case_asset_key_ok(object_path)),
  case_id uuid,
  attempts integer not null default 0 check (attempts >= 0),
  last_error text,
  requested_by uuid default auth.uid(),
  created_at timestamptz not null default now(),
  last_attempt_at timestamptz,
  unique (bucket_id, object_path)
);

comment on table public.detective_asset_cleanups is
  'Objects whose post-persist delete failed. Read/retried by Detective Studio; deleting a row is safe once the object is gone.';

create index if not exists detective_asset_cleanups_created_idx
  on public.detective_asset_cleanups (created_at);

alter table public.detective_asset_cleanups enable row level security;
alter table public.detective_asset_cleanups force row level security;

revoke all on public.detective_asset_cleanups from anon, authenticated;
grant select, insert, update, delete on public.detective_asset_cleanups to authenticated;

drop policy if exists detective_asset_cleanups_read on public.detective_asset_cleanups;
create policy detective_asset_cleanups_read on public.detective_asset_cleanups
for select to authenticated
using (public.has_permission('story.manage'));

drop policy if exists detective_asset_cleanups_insert on public.detective_asset_cleanups;
create policy detective_asset_cleanups_insert on public.detective_asset_cleanups
for insert to authenticated
with check (public.has_permission('story.manage'));

drop policy if exists detective_asset_cleanups_update on public.detective_asset_cleanups;
create policy detective_asset_cleanups_update on public.detective_asset_cleanups
for update to authenticated
using (public.has_permission('story.manage'))
with check (public.has_permission('story.manage'));

drop policy if exists detective_asset_cleanups_delete on public.detective_asset_cleanups;
create policy detective_asset_cleanups_delete on public.detective_asset_cleanups
for delete to authenticated
using (public.has_permission('story.manage'));
