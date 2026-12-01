-- 0066_detective_evidence_hotspot_alignment.sql
-- Puts the evidence hotspots that were drawn over the wrong object back onto the clue itself.
--
-- Every value below was set by opening the scene art at full resolution with a 10% grid,
-- comparing it with the evidence close-up (zoom_image_path) and the evidence tent marker,
-- then reading the object's box off that grid. Nothing else changes: no titles, no payload,
-- no publication status and no image path. Rows are matched by case id + scene position +
-- evidence key on the latest version, so re-running the migration is a no-op.
--
-- Cases touched:
--   القصر المغلق            locked_door (the door, not the painting above it), fireplace_ash
--                           (the fireplace, not the desk), chess_piece (the piece by the globe)
--   سر الغرفة المقفولة      hall-clock (the wall clock, not the portrait), door-lock (the lock
--                           plate, not the whole door leaf), threshold-scuff, broken-latch
--                           (the window latch, not the frame edge), missing-key (the key lying
--                           on the paper, bottom left)
--   جريمة عربة القطار        station-clock (the platform clock), security-camera (the camera on
--                           the pole)
--   اللوحة الأخيرة          floor_trace (the dark stain under the easel), plus the confirmed
--                           closed cases below
--   آخر ليلة في الغرفة 307   knife (the knife in its evidence bag on the table), towel (the
--                           stained towel on the same table), blood_trail (the drops by the bed)
--
-- Applicability: a database built only from migrations has no Detective cases, so the guard
-- reports SKIP instead of failing. If only some of the five target cases exist, or a target
-- row is missing, the migration fails loudly rather than silently skipping the alignment.

do $$
declare
  expected constant integer := 14;
  cases_present integer;
  touched integer;
  missing text;
begin
  select count(*) into cases_present
    from public.detective_cases c
   where c.id in (
     '73000000-0000-0000-0000-000000000001'::uuid, -- القصر المغلق
     'b04dcd90-570d-4a47-bd84-fcb3b9f4f6b4'::uuid, -- سر الغرفة المقفولة
     '4e872288-438a-4ff6-870f-ca2f491373ba'::uuid, -- جريمة عربة القطار الأخيرة
     '56e6bb31-2c83-4e4c-8931-d0133c3d1da3'::uuid, -- اللوحة الأخيرة
     '03d56cd4-ab37-45a8-97ca-54f583d44206'::uuid  -- آخر ليلة في الغرفة 307
   );

  if cases_present = 0 then
    raise notice '0066 SKIP: none of the target Detective cases are present (database built without Production content); hotspot alignment not applicable';
    return;
  end if;

  if cases_present < 5 then
    raise exception '0066 precondition failed: expected 5 target cases, found %', cases_present;
  end if;

  with fixes(case_id, scene_position, evidence_key, x, y, width, height) as (
    values
      ('73000000-0000-0000-0000-000000000001'::uuid, 1::smallint, 'locked_door',      29.0, 26.0, 13.0, 31.0),
      ('73000000-0000-0000-0000-000000000001'::uuid, 1::smallint, 'fireplace_ash',    22.0, 52.0, 12.0, 25.0),
      ('73000000-0000-0000-0000-000000000001'::uuid, 1::smallint, 'chess_piece',      57.5, 44.5,  8.0, 10.0),
      ('b04dcd90-570d-4a47-bd84-fcb3b9f4f6b4'::uuid, 4::smallint, 'hall-clock',       22.5,  3.5, 10.5, 23.0),
      ('b04dcd90-570d-4a47-bd84-fcb3b9f4f6b4'::uuid, 4::smallint, 'door-lock',        42.0, 38.5,  7.0, 10.0),
      ('b04dcd90-570d-4a47-bd84-fcb3b9f4f6b4'::uuid, 4::smallint, 'threshold-scuff',  49.5, 60.0,  9.0,  8.0),
      ('b04dcd90-570d-4a47-bd84-fcb3b9f4f6b4'::uuid, 2::smallint, 'broken-latch',     48.0, 30.0,  9.0, 14.0),
      ('b04dcd90-570d-4a47-bd84-fcb3b9f4f6b4'::uuid, 2::smallint, 'missing-key',       5.0, 81.0, 13.0, 13.0),
      ('4e872288-438a-4ff6-870f-ca2f491373ba'::uuid, 3::smallint, 'station-clock',    62.5, 12.5,  8.5, 11.0),
      ('4e872288-438a-4ff6-870f-ca2f491373ba'::uuid, 3::smallint, 'security-camera',  75.0,  2.5,  7.0,  8.0),
      ('56e6bb31-2c83-4e4c-8931-d0133c3d1da3'::uuid, 1::smallint, 'floor_trace',      18.0, 74.5,  9.5,  8.0),
      ('03d56cd4-ab37-45a8-97ca-54f583d44206'::uuid, 1::smallint, 'knife',            43.5, 48.5, 12.5, 10.0),
      ('03d56cd4-ab37-45a8-97ca-54f583d44206'::uuid, 1::smallint, 'towel',            49.0, 53.5, 11.5, 10.0),
      ('03d56cd4-ab37-45a8-97ca-54f583d44206'::uuid, 1::smallint, 'blood_trail',      24.0, 85.0, 25.0, 13.0)
  )
  update public.detective_evidence e
     set x = f.x, y = f.y, width = f.width, height = f.height
    from fixes f
    join lateral (
      select v.id
        from public.detective_case_versions v
       where v.case_id = f.case_id
       order by v.version_number desc
       limit 1
    ) latest on true
    join public.detective_scenes s on s.version_id = latest.id and s.position = f.scene_position
   where e.scene_id = s.id
     and e.evidence_key = f.evidence_key;

  get diagnostics touched = row_count;

  if touched <> expected then
    select string_agg(format('%s/scene %s/%s', f.case_id, f.scene_position, f.evidence_key), ', ')
      into missing
      from (
        values
          ('73000000-0000-0000-0000-000000000001'::uuid, 1::smallint, 'locked_door'),
          ('73000000-0000-0000-0000-000000000001'::uuid, 1::smallint, 'fireplace_ash'),
          ('73000000-0000-0000-0000-000000000001'::uuid, 1::smallint, 'chess_piece'),
          ('b04dcd90-570d-4a47-bd84-fcb3b9f4f6b4'::uuid, 4::smallint, 'hall-clock'),
          ('b04dcd90-570d-4a47-bd84-fcb3b9f4f6b4'::uuid, 4::smallint, 'door-lock'),
          ('b04dcd90-570d-4a47-bd84-fcb3b9f4f6b4'::uuid, 4::smallint, 'threshold-scuff'),
          ('b04dcd90-570d-4a47-bd84-fcb3b9f4f6b4'::uuid, 2::smallint, 'broken-latch'),
          ('b04dcd90-570d-4a47-bd84-fcb3b9f4f6b4'::uuid, 2::smallint, 'missing-key'),
          ('4e872288-438a-4ff6-870f-ca2f491373ba'::uuid, 3::smallint, 'station-clock'),
          ('4e872288-438a-4ff6-870f-ca2f491373ba'::uuid, 3::smallint, 'security-camera'),
          ('56e6bb31-2c83-4e4c-8931-d0133c3d1da3'::uuid, 1::smallint, 'floor_trace'),
          ('03d56cd4-ab37-45a8-97ca-54f583d44206'::uuid, 1::smallint, 'knife'),
          ('03d56cd4-ab37-45a8-97ca-54f583d44206'::uuid, 1::smallint, 'towel'),
          ('03d56cd4-ab37-45a8-97ca-54f583d44206'::uuid, 1::smallint, 'blood_trail')
      ) as f(case_id, scene_position, evidence_key)
     where not exists (
       select 1
         from public.detective_case_versions v
         join public.detective_scenes s on s.version_id = v.id
         join public.detective_evidence e on e.scene_id = s.id
        where v.case_id = f.case_id
          and v.version_number = (select max(v2.version_number) from public.detective_case_versions v2 where v2.case_id = f.case_id)
          and s.position = f.scene_position
          and e.evidence_key = f.evidence_key
     );

    raise exception '0066 expected % hotspot rows but updated %; missing: %', expected, touched, coalesce(missing, 'n/a');
  end if;

  select string_agg(e.evidence_key, ', ')
    into missing
    from public.detective_evidence e
   where e.id in (
           select e2.id
             from (values
               ('73000000-0000-0000-0000-000000000001'::uuid, 1::smallint, 'locked_door'),
               ('73000000-0000-0000-0000-000000000001'::uuid, 1::smallint, 'fireplace_ash'),
               ('73000000-0000-0000-0000-000000000001'::uuid, 1::smallint, 'chess_piece'),
               ('b04dcd90-570d-4a47-bd84-fcb3b9f4f6b4'::uuid, 4::smallint, 'hall-clock'),
               ('b04dcd90-570d-4a47-bd84-fcb3b9f4f6b4'::uuid, 4::smallint, 'door-lock'),
               ('b04dcd90-570d-4a47-bd84-fcb3b9f4f6b4'::uuid, 4::smallint, 'threshold-scuff'),
               ('b04dcd90-570d-4a47-bd84-fcb3b9f4f6b4'::uuid, 2::smallint, 'broken-latch'),
               ('b04dcd90-570d-4a47-bd84-fcb3b9f4f6b4'::uuid, 2::smallint, 'missing-key'),
               ('4e872288-438a-4ff6-870f-ca2f491373ba'::uuid, 3::smallint, 'station-clock'),
               ('4e872288-438a-4ff6-870f-ca2f491373ba'::uuid, 3::smallint, 'security-camera'),
               ('56e6bb31-2c83-4e4c-8931-d0133c3d1da3'::uuid, 1::smallint, 'floor_trace'),
               ('03d56cd4-ab37-45a8-97ca-54f583d44206'::uuid, 1::smallint, 'knife'),
               ('03d56cd4-ab37-45a8-97ca-54f583d44206'::uuid, 1::smallint, 'towel'),
               ('03d56cd4-ab37-45a8-97ca-54f583d44206'::uuid, 1::smallint, 'blood_trail')
             ) as f(case_id, scene_position, evidence_key)
             join public.detective_case_versions v
               on v.case_id = f.case_id
              and v.version_number = (
                select max(v2.version_number)
                  from public.detective_case_versions v2
                 where v2.case_id = f.case_id
              )
             join public.detective_scenes s
               on s.version_id = v.id and s.position = f.scene_position
             join public.detective_evidence e2
               on e2.scene_id = s.id and e2.evidence_key = f.evidence_key
         )
     and (e.x < 0 or e.y < 0 or e.width <= 0 or e.height <= 0
       or e.x + e.width > 100 or e.y + e.height > 100);

  if missing is not null then
    raise exception '0066 produced an out-of-bounds hotspot: %', missing;
  end if;

  raise notice '0066 aligned % evidence hotspots', touched;
end $$;
