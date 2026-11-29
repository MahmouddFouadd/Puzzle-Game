-- 0044: self-host the Detective images that the CSP blocks (files.manuscdn.com).
--
-- 32 production rows (6 case covers, 24 scene images, 2 evidence close-ups) pointed at an external
-- host that the site CSP (img-src 'self' data: blob: https://*.supabase.co) does not allow, so those
-- covers and scenes never rendered. The 28 distinct images were copied into the repository under
-- public/media/detective/<case-slug>/ (WebP, max 1600 px wide, aspect ratio preserved, so hotspot
-- percentages are unchanged) and are served same-origin by Cloudflare Pages and inside the APK.
-- This follows the existing convention (demo/detective/... relative paths, resolved by imageUrl()).
--
-- Data-only and exact-match: a row changes only if its column equals one of the old URLs below.
-- Idempotent (re-running changes nothing) and a no-op on databases without these rows.
-- No CSP change: no third-party host is added.
-- Rollback (forward change): swap the two columns of the mapping and run the same updates.

create temp table _media_move(old_url text primary key, new_path text not null);
insert into _media_move(old_url, new_path) values
  ('https://files.manuscdn.com/user_upload_by_module/session_file/310519663290123622/TyFQRCpRgczPVKWY.jpg', 'media/detective/the-last-night-in-room-307-mwyz14pa/cover-a04290481436.webp'),
  ('https://files.manuscdn.com/user_upload_by_module/session_file/310519663485328953/jWzXZHlOvVtViDTg.jpg', 'media/detective/the-last-train-compartment-mwyz2dif/cover-10bddefe2f54.webp'),
  ('https://files.manuscdn.com/user_upload_by_module/session_file/310519663348567799/NWDAzRiJMDfyuTZd.jpg', 'media/detective/file-number-09-mwyz2q6z/cover-6de1dee7cd0d.webp'),
  ('https://files.manuscdn.com/user_upload_by_module/session_file/310519664100267360/oaEtxJjcyQDTgpjm.jpg', 'media/detective/the-last-painting-mwyz1k2i/cover-557787f15c89.webp'),
  ('https://files.manuscdn.com/user_upload_by_module/session_file/310519663290123622/BuNWCFbxXEgIYAcN.jpg', 'media/detective/the-sealed-manor/cover-7e105d272553.webp'),
  ('https://files.manuscdn.com/user_upload_by_module/session_file/310519663290123622/XDCloOfAMEcOlZtg.jpg', 'media/detective/the-vanished-telegram/cover-726ee26852c4.webp'),
  ('https://files.manuscdn.com/user_upload_by_module/session_file/310519664100267360/PJXBnfJTmWOEDVOU.jpg', 'media/detective/the-last-painting-mwyz1k2i/scene-12fe453acfc1.webp'),
  ('https://files.manuscdn.com/user_upload_by_module/session_file/310519663485328953/CTLQpAkphDDJZTOx.jpg', 'media/detective/the-last-night-in-room-307-mwyz14pa/scene-ab15d99bffb8.webp'),
  ('https://files.manuscdn.com/user_upload_by_module/session_file/310519663485328953/nVAwqECvpusDUKKT.jpg', 'media/detective/the-last-night-in-room-307-mwyz14pa/scene-85202c3d6e69.webp'),
  ('https://files.manuscdn.com/user_upload_by_module/session_file/310519663290123622/STkWcrkwJgKhBXWL.jpg', 'media/detective/the-last-night-in-room-307-mwyz14pa/scene-faa36918cc0d.webp'),
  ('https://files.manuscdn.com/user_upload_by_module/session_file/310519663290123622/nPzOHSleQsLSFybZ.jpg', 'media/detective/the-last-night-in-room-307-mwyz14pa/scene-12da4f745bf7.webp'),
  ('https://files.manuscdn.com/user_upload_by_module/session_file/310519664100267360/XXSTyxOXfGaYoqiq.jpg', 'media/detective/the-last-painting-mwyz1k2i/scene-98df44ae1cfe.webp'),
  ('https://files.manuscdn.com/user_upload_by_module/session_file/310519664100267360/DJifZvTfmFYrQyFO.jpg', 'media/detective/the-last-painting-mwyz1k2i/scene-8be740cad747.webp'),
  ('https://files.manuscdn.com/user_upload_by_module/session_file/310519664100267360/PGhzLaCpwJfnqTOZ.jpg', 'media/detective/the-last-painting-mwyz1k2i/scene-355b0768c177.webp'),
  ('https://files.manuscdn.com/user_upload_by_module/session_file/310519663348567799/lTLdhTVWnAoXAbXr.jpg', 'media/detective/file-number-09-mwyz2q6z/scene-e1058bc51066.webp'),
  ('https://files.manuscdn.com/user_upload_by_module/session_file/310519663485328953/UVmplzRCSntBVKTz.jpg', 'media/detective/the-last-train-compartment-mwyz2dif/scene-a0c254ec5eaf.webp'),
  ('https://files.manuscdn.com/user_upload_by_module/session_file/310519663485328953/GMnfZIiBTHWTYdPG.jpg', 'media/detective/the-last-train-compartment-mwyz2dif/scene-3aa5a79fd199.webp'),
  ('https://files.manuscdn.com/user_upload_by_module/session_file/310519663485328953/xdoFvNQyaYcKQjBn.jpg', 'media/detective/the-last-train-compartment-mwyz2dif/scene-290c909790b3.webp'),
  ('https://files.manuscdn.com/user_upload_by_module/session_file/310519663485328953/RPpgRORTbXvXKZAw.jpg', 'media/detective/the-locked-room-mwyz1ypv/scene-35c006d65511.webp'),
  ('https://files.manuscdn.com/user_upload_by_module/session_file/310519663485328953/SyCWFAgzSHhNeUVS.jpg', 'media/detective/the-locked-room-mwyz1ypv/scene-964a38bee5df.webp'),
  ('https://files.manuscdn.com/user_upload_by_module/session_file/310519663485328953/bwPqWUwFfAEaLRGT.jpg', 'media/detective/the-locked-room-mwyz1ypv/scene-bd68af82fa73.webp'),
  ('https://files.manuscdn.com/user_upload_by_module/session_file/310519663485328953/WrIlWiHgtZQdhKmm.jpg', 'media/detective/the-locked-room-mwyz1ypv/scene-cef304d77238.webp'),
  ('https://files.manuscdn.com/user_upload_by_module/session_file/310519663290123622/ztoKNYHHyeFziAcE.jpg', 'media/detective/the-sealed-manor/scene-3574d326cfcb.webp'),
  ('https://files.manuscdn.com/user_upload_by_module/session_file/310519663290123622/QeOeijCURbtQudRs.jpg', 'media/detective/the-sealed-manor/scene-ff8663dbabf1.webp'),
  ('https://files.manuscdn.com/user_upload_by_module/session_file/310519663290123622/bCLPqrHKMhquDarg.jpg', 'media/detective/the-vanished-telegram/scene-a94ffbb16d28.webp'),
  ('https://files.manuscdn.com/user_upload_by_module/session_file/310519663290123622/IPXtJMNOghdkWBlK.jpg', 'media/detective/the-vanished-telegram/scene-46bdf1475b68.webp'),
  ('https://files.manuscdn.com/user_upload_by_module/session_file/310519663290123622/NPAHxzzeLBunCpsx.jpg', 'media/detective/the-last-night-in-room-307-mwyz14pa/clue-1c72ea557b61.webp'),
  ('https://files.manuscdn.com/user_upload_by_module/session_file/310519663290123622/FUJEMJbggCUYATKt.jpg', 'media/detective/the-last-night-in-room-307-mwyz14pa/clue-d412b3f55492.webp');

do $$
declare n_cover int; n_scene int; n_zoom int;
begin
  update public.detective_cases c set cover_image_path = m.new_path from _media_move m where c.cover_image_path = m.old_url;
  get diagnostics n_cover = row_count;
  update public.detective_scenes s set image_path = m.new_path from _media_move m where s.image_path = m.old_url;
  get diagnostics n_scene = row_count;
  update public.detective_evidence e set zoom_image_path = m.new_path from _media_move m where e.zoom_image_path = m.old_url;
  get diagnostics n_zoom = row_count;
  raise notice '0044 moved % case covers, % scene images, % evidence close-ups to self-hosted paths', n_cover, n_scene, n_zoom;
end $$;
drop table _media_move;
