-- 0041: Detective Studio asset uploader — namespaced writes and an admin read policy.
--
-- Why this exists: 0035 recreated the `detective-case-assets` bucket and replaced its policies, but
-- nothing in the repository ever uploaded to it (there was no uploader, see PHASE_0_9 report §"asset
-- uploader"), so two things were never needed and never added:
--
--   1. A SELECT policy. A public bucket serves anonymous reads through /storage/v1/object/public,
--      but the Studio's own client (list, overwrite lookup, "is this file already uploaded") goes
--      through the authenticated Storage API, which still applies RLS. Without a SELECT policy the
--      studio could upload blind and never see what is in the bucket.
--
--   2. A write namespace. 0035's INSERT policy allowed any `story.manage` holder to create *any*
--      object key in the bucket. Now that a client writes keys, they are constrained to
--      `cases/<case-uuid>/<kind>/<name>` so a key can never be a stray path, a traversal, or a
--      different bucket's shape.
--
-- Deliberately NOT changed:
--   * the bucket stays **public**. That is the existing model (published case art is served straight
--     from /storage/v1/object/public and every consumer — catalog, session, report, hotspot editor —
--     renders a plain URL), and 0033 derives covers from the same paths.
--   * UPDATE and DELETE keep 0035's `story.manage` policies verbatim, so any object that already
--     exists under an older key can still be replaced or removed by an administrator.
--   * no new table. The uploader stores the public URL in the columns that already exist
--     (`detective_cases.cover_image_path`, `detective_scenes.image_path`,
--     `detective_evidence.zoom_image_path`, `detective_suspects.portrait_path`), so schema size,
--     grants and the published payloads are untouched.
--
-- Rollback (forward-only migration; the SQL is recorded here because a rollback is a forward change):
--   drop policy if exists detective_case_assets_admin_read on storage.objects;
--   drop policy if exists detective_case_assets_admin_upload on storage.objects;
--   create policy detective_case_assets_admin_upload on storage.objects
--   for insert to authenticated
--   with check (bucket_id = 'detective-case-assets' and public.has_permission('story.manage'));
-- Rolling back re-opens arbitrary object keys in the bucket and hides the studio's own listing. It
-- never touches stored objects, the bucket row, or any case/scene/evidence row.

-- 1. Administrators can see (and therefore list/preview) case assets through the Storage API.
drop policy if exists detective_case_assets_admin_read on storage.objects;
create policy detective_case_assets_admin_read
on storage.objects
for select
to authenticated
using (
  bucket_id = 'detective-case-assets'
  and public.has_permission('story.manage')
);

-- 2. New objects must live under cases/<case-uuid>/<kind>/<file>.
--    `string_to_array` is used instead of `storage.foldername` so the rule is plain SQL and can be
--    exercised on a scratch PostgreSQL database (see supabase/tests/detective_asset_policies.sql).
drop policy if exists detective_case_assets_admin_upload on storage.objects;
create policy detective_case_assets_admin_upload
on storage.objects
for insert
to authenticated
with check (
  bucket_id = 'detective-case-assets'
  and public.has_permission('story.manage')
  and array_length(string_to_array(name, '/'), 1) = 4
  and (string_to_array(name, '/'))[1] = 'cases'
  and (string_to_array(name, '/'))[2] ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
  and (string_to_array(name, '/'))[3] in ('cover', 'scene', 'evidence', 'suspect')
  and (string_to_array(name, '/'))[4] ~* '^[a-z0-9][a-z0-9._-]*\.(png|jpg|webp)$'
  and (string_to_array(name, '/'))[4] !~ '\\.\\.'
);
