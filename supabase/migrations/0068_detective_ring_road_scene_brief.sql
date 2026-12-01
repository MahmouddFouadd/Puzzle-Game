-- 0068_detective_ring_road_scene_brief.sql
--
-- The first scene of ring-road-1808 was briefed with the prosecution's version of the
-- cable ("lies across the road, and its end is clean"), but the shipped plate shows a
-- leaning pole whose cable never left the air, and the evidence row was written to match
-- the plate. A playthrough of the published case surfaced the contradiction, so the brief
-- now describes what the player can actually see.
--
-- Text only. No hotspot, answer, image path or publication status changes.
-- Idempotent: the row is matched by scene id and the new text.

begin;

update public.detective_scenes
   set introduction = 'The tanker stands upright against the barrier with its tank split along the seam. The skid marks are long, straight and in one lane. A pole beside the road leans over the lanes, its cable still strung between poles: nothing is lying on the asphalt.',
       introduction_ar = 'الصهريج واقف على عجلاته ملتصقًا بالحاجز، وخزانه مشقوق عند اللحام. آثار الفرملة طويلة ومستقيمة وفي حارة واحدة. عمود على جانب الطريق مائل فوق الحارات، وكابله ما زال ممتدًا بين عمودين: لا شيء ملقى على الأسفلت.'
 where id = '5c0b0000-0000-4000-8000-000000000021'::uuid
   and introduction is distinct from 'The tanker stands upright against the barrier with its tank split along the seam. The skid marks are long, straight and in one lane. A pole beside the road leans over the lanes, its cable still strung between poles: nothing is lying on the asphalt.';

commit;
