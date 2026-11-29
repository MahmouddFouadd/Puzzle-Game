-- 0042: make the Detective case-asset upload policy's double-dot guard effective.
--
-- Defect in 0041: the last predicate of detective_case_assets_admin_upload was
--     and (string_to_array(name, '/'))[4] !~ '\\.\\.'
-- With standard_conforming_strings = on (the PostgreSQL and Supabase default) that literal is the
-- regex `\\.\\.`, i.e. "a backslash, any character, a backslash, any character". It never matches a
-- plain "..", so a key such as cases/<uuid>/cover/a..png was accepted.
--
-- Impact: low. The key is split on '/', segments 1-3 are pinned (cases / case-uuid / kind) and the
-- file segment must start with [a-z0-9], so no traversal or cross-case write was ever possible, and
-- the shipped client always writes content-addressed <sha256>.<ext> keys. The guard is restored
-- because it is a documented invariant of the namespace.
--
-- Fix: strpos() instead of a regex, so the check cannot be broken by string-escaping rules.
-- Forward-only: 0041 is not edited. Every other predicate is identical to 0041.
--
-- Rollback (forward change): re-run 0041's `create policy detective_case_assets_admin_upload` block.
-- Never touches stored objects, the bucket row, or any case/scene/evidence row.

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
  and strpos(name, '..') = 0
);
