-- 0063_detective_room307_cctv_geometry.sql
-- Corrects one visually verified hotspot: Room 307, scene 3 ("Security room"), evidence `cctv`.
--
-- Evidence: the Production asset served at
--   /demo/detective/room-307/scene-3.webp
-- is byte-identical (sha256 b4270c38…) to the inspected repository image. The CCTV monitor bank
-- starts at the top-left frame edge and its right bezel ends at ~72% of the image width; the bottom
-- bezel ends at ~44% of the height. The stored 0,0,65.5,42 box clips the right monitor column and
-- the bottom row, so a tap on those monitors selects nothing.
--
-- The new box only grows. It does not shrink to reduce an overlap, it introduces no overlap with
-- the scene's other evidence (all of it starts below y=65), and it preserves a large tap target.
--
-- Safety:
--   * Runs only when exactly one matching row still has the exact old geometry. A human correction
--     made before this migration makes it a no-op, never an overwrite.
--   * Missing seed data (fresh local database) is a no-op; schema-only CI is unaffected.
--   * No review is created or approved. Deploying this does not claim that an administrator has
--     reviewed anything; evidence reviews remain at zero until a human submits them.
--
-- Rollback:
--   update public.detective_evidence e
--      set x = 0, y = 0, width = 65.5, height = 42
--     from public.detective_scenes s, public.detective_case_versions v, public.detective_cases c
--    where e.scene_id = s.id and s.version_id = v.id and v.case_id = c.id
--      and c.slug = 'room-307' and s.position = 3 and e.evidence_key = 'cctv'
--      and e.x = 0 and e.y = 0 and e.width = 72 and e.height = 44;
--
-- Post-check (must return one row with 0,0,72,44):
--   select c.slug, s.position, e.evidence_key, e.x, e.y, e.width, e.height
--     from public.detective_evidence e
--     join public.detective_scenes s on s.id = e.scene_id
--     join public.detective_case_versions v on v.id = s.version_id
--     join public.detective_cases c on c.id = v.case_id
--    where c.slug = 'room-307' and s.position = 3 and e.evidence_key = 'cctv';

begin;

do $$
declare
  v_id uuid;
  v_count integer;
begin
  select count(*), (array_agg(e.id))[1] into v_count, v_id
    from public.detective_evidence e
    join public.detective_scenes s on s.id = e.scene_id
    join public.detective_case_versions v on v.id = s.version_id
    join public.detective_cases c on c.id = v.case_id
   where c.slug = 'room-307'
     and s.position = 3
     and e.evidence_key = 'cctv'
     and e.x = 0 and e.y = 0 and e.width = 65.5 and e.height = 42;

  if v_count = 0 then
    raise notice '0063: no room-307 cctv row at the old geometry (already corrected or absent); nothing to do';
    return;
  end if;
  if v_count > 1 then
    raise exception '0063: expected one room-307 cctv row at the old geometry, found %', v_count;
  end if;

  update public.detective_evidence
     set x = 0, y = 0, width = 72, height = 44
   where id = v_id;

  if not found then
    raise exception '0063: cctv update affected no row';
  end if;
end $$;

commit;
