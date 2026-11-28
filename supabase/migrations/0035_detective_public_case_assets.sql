-- 0035: Public Detective case assets — reproduce the production bucket and fix its upload policy.
--
-- Provenance: this reproduces production migration `detective_case_public_media_20261128`
-- (20261128100832), whose SQL exists only in `supabase_migrations.schema_migrations.statements`.
-- The bucket itself was never captured in the repository, so a database rebuilt from this repo had no
-- cover/scene public assets at all.
--
-- Correction applied here (verified drift): production's policy checks `has_permission('detective.manage')`,
-- a permission that does not exist in `role_permissions` (roles present: SUPER_ADMIN `*`, ADMIN
-- game.control/report.view/room.manage/user.manage/content.review/story.manage, CONTENT_EDITOR story.manage).
-- Only SUPER_ADMIN could therefore upload case images. Every other Detective studio policy in production uses
-- `story.manage`, so the bucket policy is aligned with the rest of the studio here.

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('detective-case-assets', 'detective-case-assets', true, 5242880, array['image/jpeg', 'image/png', 'image/webp']::text[])
on conflict (id) do update
  set public = excluded.public,
      file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists detective_case_assets_admin_upload on storage.objects;
create policy detective_case_assets_admin_upload
on storage.objects
for insert
to authenticated
with check (
  bucket_id = 'detective-case-assets'
  and public.has_permission('story.manage')
);

drop policy if exists detective_case_assets_admin_update on storage.objects;
create policy detective_case_assets_admin_update
on storage.objects
for update
to authenticated
using (bucket_id = 'detective-case-assets' and public.has_permission('story.manage'))
with check (bucket_id = 'detective-case-assets' and public.has_permission('story.manage'));

drop policy if exists detective_case_assets_admin_delete on storage.objects;
create policy detective_case_assets_admin_delete
on storage.objects
for delete
to authenticated
using (bucket_id = 'detective-case-assets' and public.has_permission('story.manage'));
