-- 0060_detective_publish_geometry_gate.sql
-- Adds two playability checks to the publish validator without changing any existing rule.
--
-- The first version of this migration replaced validate_detective_case() with only the 0014 checks
-- plus geometry; that silently dropped every hybrid validation introduced by 0029 (duplicate
-- evidence keys, unreachable unlock rules, lab references/translations, confrontation references,
-- verdict criteria, verdict evidence and timeline references) and the two Arabic translation
-- warnings. This version restores the complete 0029 function verbatim and appends:
--   * hotspot_out_of_bounds - x+width or y+height beyond 100.001 (the commit RPC/editor tolerance)
--   * hotspot_too_small     - width or height below 2, the audit's MIN_SIZE
-- 0029's own invalid_hotspot_coordinates rule is intentionally left untouched, so a region past
-- 100.01 still reports the original code as well as the new one.
--
-- Deliberately not gated: regions larger than the audit heuristic (> 25% area or a side > 80%).
-- Those stay human-review warnings, because a wide object can be legitimate.
--
-- Forward-only and idempotent: CREATE OR REPLACE, re-asserted grants, no table or row changes.

create or replace function validate_detective_case(p_case uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare v_version uuid; v_errors jsonb := '[]'::jsonb; v_warnings jsonb := '[]'::jsonb; v_count integer;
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
  if exists (select 1 from detective_evidence e join detective_scenes s on s.id = e.scene_id where s.version_id = v_version
      and (e.x < 0 or e.y < 0 or e.width <= 0 or e.height <= 0 or e.x + e.width > 100.01 or e.y + e.height > 100.01)) then v_errors := v_errors || jsonb_build_object('code','invalid_hotspot_coordinates'); end if;
  -- Added by 0060: two playability checks. Everything above is the untouched 0029 validator,
  -- including its own invalid_hotspot_coordinates rule; these add the audit's stricter right/bottom
  -- tolerance (matching the commit RPC and the editor) and a minimum tappable size.
  select count(*) into v_count
    from detective_evidence e join detective_scenes s on s.id = e.scene_id
   where s.version_id = v_version
     and (e.x + e.width > 100.001 or e.y + e.height > 100.001);
  if v_count > 0 then v_errors := v_errors || jsonb_build_object('code','hotspot_out_of_bounds','count',v_count); end if;
  select count(*) into v_count
    from detective_evidence e join detective_scenes s on s.id = e.scene_id
   where s.version_id = v_version
     and (e.width < 2 or e.height < 2);
  if v_count > 0 then v_errors := v_errors || jsonb_build_object('code','hotspot_too_small','count',v_count); end if;

  -- duplicate evidence keys across scenes of one version
  select count(*) into v_count from (select e.evidence_key from detective_evidence e join detective_scenes s on s.id = e.scene_id where s.version_id = v_version group by e.evidence_key having count(*) > 1) d;
  if v_count > 0 then v_errors := v_errors || jsonb_build_object('code','duplicate_evidence_keys','count',v_count); end if;
  -- unlock rules must point at evidence of this version
  if exists (select 1 from detective_evidence e join detective_scenes s on s.id = e.scene_id, jsonb_array_elements_text(coalesce(e.unlock_rule->'requires_evidence','[]'::jsonb)) r
      where s.version_id = v_version and not exists (select 1 from detective_evidence e2 join detective_scenes s2 on s2.id = e2.scene_id where s2.version_id = v_version and e2.id::text = r)) then
    v_errors := v_errors || jsonb_build_object('code','unreachable_evidence'); end if;
  -- lab
  if exists (select 1 from detective_lab_procedures p where p.version_id = v_version and p.evidence_id is not null
      and not exists (select 1 from detective_evidence e join detective_scenes s on s.id = e.scene_id where e.id = p.evidence_id and s.version_id = v_version)) then
    v_errors := v_errors || jsonb_build_object('code','lab_evidence_not_in_case'); end if;
  if exists (select 1 from detective_lab_procedures p where p.version_id = v_version and (trim(p.result_ar) = '' or trim(p.title_ar) = '')) then
    v_errors := v_errors || jsonb_build_object('code','lab_result_missing'); end if;
  -- interrogation
  if exists (select 1 from detective_confrontations c where c.version_id = v_version and (
      not exists (select 1 from detective_suspects sp where sp.id = c.suspect_id and sp.version_id = v_version)
      or not exists (select 1 from detective_evidence e join detective_scenes s on s.id = e.scene_id where e.id = c.evidence_id and s.version_id = v_version))) then
    v_errors := v_errors || jsonb_build_object('code','broken_confrontation_reference'); end if;
  -- verdict
  if exists (select 1 from detective_verdict_criteria k where k.version_id = v_version) then
    if exists (select 1 from detective_verdict_criteria k where k.version_id = v_version and (
        not exists (select 1 from detective_suspects sp where sp.id = k.suspect_id and sp.version_id = v_version)
        or not exists (select 1 from jsonb_array_elements(k.motive_options) o where o->>'id' = k.motive_answer)
        or not exists (select 1 from jsonb_array_elements(k.method_options) o where o->>'id' = k.method_answer)
        or coalesce(array_length(k.key_evidence, 1), 0) = 0)) then
      v_errors := v_errors || jsonb_build_object('code','invalid_verdict_criteria'); end if;
    if exists (select 1 from detective_verdict_criteria k, unnest(k.key_evidence) kx(eid) where k.version_id = v_version
        and not exists (select 1 from detective_evidence e join detective_scenes s on s.id = e.scene_id where e.id = kx.eid and s.version_id = v_version)) then
      v_errors := v_errors || jsonb_build_object('code','verdict_evidence_not_in_case'); end if;
    if exists (select 1 from detective_verdict_criteria k, unnest(k.timeline_order) t where k.version_id = v_version
        and not exists (select 1 from detective_timeline_events te where te.version_id = v_version and te.event_key = t)) then
      v_errors := v_errors || jsonb_build_object('code','verdict_timeline_unknown_event'); end if;
  end if;
  -- translations (warnings: the app is Arabic-first and falls back to Arabic)
  select count(*) into v_count from detective_evidence e join detective_scenes s on s.id = e.scene_id where s.version_id = v_version and (coalesce(trim(e.public_title_ar),'') = '' or coalesce(trim(e.public_title),'') = '');
  if v_count > 0 then v_warnings := v_warnings || jsonb_build_object('code','missing_evidence_translation','count',v_count); end if;
  select count(*) into v_count from detective_questions where version_id = v_version and (coalesce(trim(prompt_ar),'') = '' or coalesce(trim(prompt),'') = '');
  if v_count > 0 then v_warnings := v_warnings || jsonb_build_object('code','missing_question_translation','count',v_count); end if;
  return jsonb_build_object('errors', v_errors, 'warnings', v_warnings, 'version_id', v_version);
end $$;

revoke all on function public.validate_detective_case(uuid) from public, anon, authenticated;
grant execute on function public.validate_detective_case(uuid) to authenticated;
comment on function public.validate_detective_case(uuid) is
  'Publish gate for detective cases: complete structural and hybrid validation plus hotspot geometry that can be played.';

-- Self-checks: the 0029 rules and the new geometry rules must all be present in the deployed body,
-- and the function must stay SECURITY DEFINER with a fixed search_path and no anon access.
do $$
declare v_def text;
begin
  select pg_get_functiondef('public.validate_detective_case(uuid)'::regprocedure) into v_def;
  if v_def is null or position('hotspot_out_of_bounds' in v_def) = 0 or position('hotspot_too_small' in v_def) = 0 then
    raise exception '0060: geometry checks are missing from validate_detective_case';
  end if;
  if position('duplicate_evidence_keys' in v_def) = 0
     or position('unreachable_evidence' in v_def) = 0
     or position('lab_evidence_not_in_case' in v_def) = 0
     or position('lab_result_missing' in v_def) = 0
     or position('broken_confrontation_reference' in v_def) = 0
     or position('invalid_verdict_criteria' in v_def) = 0
     or position('verdict_evidence_not_in_case' in v_def) = 0
     or position('verdict_timeline_unknown_event' in v_def) = 0
     or position('missing_evidence_translation' in v_def) = 0
     or position('missing_question_translation' in v_def) = 0 then
    raise exception '0060: a 0029 validation rule is missing from validate_detective_case';
  end if;
  if not exists (
    select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public' and p.proname = 'validate_detective_case'
       and p.prosecdef and p.proconfig @> array['search_path=public']
  ) then
    raise exception '0060: validate_detective_case must stay security definer with a fixed search_path';
  end if;
  if has_function_privilege('anon', 'public.validate_detective_case(uuid)', 'EXECUTE') then
    raise exception '0060: anon can still execute validate_detective_case';
  end if;
end $$;
