-- 0053_detective_observatory_scene_paths.sql
-- Repairs the two scene images of "The Missing Observatory Lens"
-- (case a3df48bb-ab3d-4725-8d9d-7dd58e10d0d5, DRAFT).
--
-- Both scenes still carried the placeholder demo routes
--   /demo/detective/missing-observatory-lens/scene-1.webp
--   /demo/detective/missing-observatory-lens/scene-2.webp
-- which never existed: the Pages site answers those routes with the SPA shell
-- (200 text/html), so the player would render a torn image inside a DRAFT case.
-- 0046 section 4a already rewrote them, but the content of that version was
-- imported again afterwards and the placeholder paths came back, so this file
-- restores them from the assets that are actually shipped and served:
--   media/detective/the-missing-observatory-lens-mx0byx21/scene-1.jpg
--   media/detective/the-missing-observatory-lens-mx0byx21/scene-2.jpg
-- (public/media/... in the repository; HTTP 200 image/jpeg on the live site).
--
-- Only the placeholder prefix is touched, the case status is left DRAFT, and
-- re-running is a no-op.

begin;

update public.detective_scenes
set image_path = 'media/detective/the-missing-observatory-lens-mx0byx21/scene-1.jpg'
where id = '12305ce0-d0f0-43f0-ae70-8aa3fe40ad21'
  and image_path <> 'media/detective/the-missing-observatory-lens-mx0byx21/scene-1.jpg';

update public.detective_scenes
set image_path = 'media/detective/the-missing-observatory-lens-mx0byx21/scene-2.jpg'
where id = '2f28ea1c-363d-4c1f-a40b-bc6309c05c18'
  and image_path <> 'media/detective/the-missing-observatory-lens-mx0byx21/scene-2.jpg';

commit;
