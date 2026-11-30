-- Detective publish gate: reject hotspot geometry that cannot be played.
--
-- 0014 only checked that x and y were inside 0..100. A region could therefore be published
-- extending past the right/bottom edge (x 95 + width 10) or be a 1x1 sliver a player cannot tap.
-- The visual audit (0056) already reports these rows as invalid; this migration stops new ones
-- from becoming player-visible in the first place.
--
-- Deliberately not gated here: regions larger than the audit heuristic (> 25% of the image area or
-- a side wider than 80%). Those are flagged for human review, but a wide object can be legitimate,
-- so blocking a publish on that heuristic is a product decision, not a data-integrity one.

create or replace function public.validate_detective_case(p_case uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  v_version uuid;
  v_errors jsonb := '[]'::jsonb;
  v_warnings jsonb := '[]'::jsonb;
  v_count integer;
begin
  if not has_permission('story.manage') then raise exception 'forbidden'; end if;
  select id into v_version from detective_case_versions where case_id = p_case order by version_number desc limit 1;
  if v_version is null then return jsonb_build_object('errors', jsonb_build_array(jsonb_build_object('code','no_version')), 'warnings','[]'::jsonb); end if;
  select count(*) into v_count from detective_scenes where version_id = v_version;
  if v_count = 0 then v_errors := v_errors || jsonb_build_object('code','no_scenes'); end if;
  select count(*) into v_count from detective_stages where version_id = v_version;
  if v_count = 0 then v_errors := v_errors || jsonb_build_object('code','no_stages'); end if;
  select count(*) into v_count from detective_evidence e join detective_scenes s on s.id = e.scene_id where s.version_id = v_version;
  if v_count = 0 then v_errors := v_errors || jsonb_build_object('code','no_evidence'); end if;
  select count(*) into v_count from detective_questions where version_id = v_version;
  if v_count = 0 then v_errors := v_errors || jsonb_build_object('code','no_questions'); end if;
  select count(*) into v_count from detective_solutions where version_id = v_version;
  if v_count = 0 then v_errors := v_errors || jsonb_build_object('code','no_solution'); end if;
  select count(*) into v_count from detective_questions where version_id = v_version and jsonb_typeof(answer_key) <> 'object';
  if v_count > 0 then v_errors := v_errors || jsonb_build_object('code','invalid_answer_keys','count',v_count); end if;
  if exists (select 1 from detective_scenes where version_id = v_version and trim(image_path) = '') then v_errors := v_errors || jsonb_build_object('code','missing_scene_image'); end if;
  if exists (select 1 from detective_evidence e join detective_scenes s on s.id = e.scene_id where s.version_id = v_version and (e.x < 0 or e.x > 100 or e.y < 0 or e.y > 100)) then v_errors := v_errors || jsonb_build_object('code','invalid_hotspot_coordinates'); end if;

  -- A hotspot that runs past the right or bottom edge cannot be drawn truthfully on the image.
  -- 100.001 matches the tolerance the commit RPC and the editor already use, so the gate never
  -- rejects a value those two accept.
  select count(*) into v_count
    from detective_evidence e join detective_scenes s on s.id = e.scene_id
   where s.version_id = v_version
     and (e.x + e.width > 100.001 or e.y + e.height > 100.001);
  if v_count > 0 then v_errors := v_errors || jsonb_build_object('code','hotspot_out_of_bounds','count',v_count); end if;

  -- Matches the audit's MIN_SIZE: a 1% box is smaller than a fingertip on a phone.
  select count(*) into v_count
    from detective_evidence e join detective_scenes s on s.id = e.scene_id
   where s.version_id = v_version
     and (e.width < 2 or e.height < 2);
  if v_count > 0 then v_errors := v_errors || jsonb_build_object('code','hotspot_too_small','count',v_count); end if;

  return jsonb_build_object('errors', v_errors, 'warnings', v_warnings, 'version_id', v_version);
end $$;

revoke all on function public.validate_detective_case(uuid) from public, anon;
grant execute on function public.validate_detective_case(uuid) to authenticated;
comment on function public.validate_detective_case(uuid) is
  'Publish gate for detective cases; rejects geometry that cannot render inside the image or be tapped.';

-- Self-check: the gate must still be callable only by staff-capable authenticated users.
do $$
begin
  if not exists (
    select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public' and p.proname = 'validate_detective_case'
       and p.prosecdef and p.proconfig @> array['search_path=public']
  ) then
    raise exception '0060: validate_detective_case must stay security definer with a fixed search_path';
  end if;
end $$;
