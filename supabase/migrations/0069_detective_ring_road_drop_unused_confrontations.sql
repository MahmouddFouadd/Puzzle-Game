-- 0069_detective_ring_road_drop_unused_confrontations.sql
-- The ring-road case runs the classic question flow and never exposes the hybrid
-- interrogation panel, so its eight authored confrontations are never playable.
-- Remove them (and only them) to stop shipping content the player cannot reach.
-- Idempotent: a fresh database built without the confrontation rows is unaffected.

begin;

delete from public.detective_confrontations
 where version_id = '5c0b0000-0000-4000-8000-000000000002'::uuid;

commit;
