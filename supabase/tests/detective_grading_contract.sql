-- Detective grading contract (0036 + 0037).
--
-- Proves, against a real published case:
--   * every structured answer payload the client sends is graded server-side;
--   * the server ignores client-supplied correctness;
--   * malformed / partial / duplicated answers fail safely (never a raw SQL error);
--   * duplicates and idempotent retries never create a second score event;
--   * answer keys and hidden content never reach a player payload.
--
-- Client payloads (src/pages/DetectiveSession.tsx) are the source of truth for the shapes:
--   MULTIPLE_SELECT          {option_ids:[...]}      EVIDENCE_IDENTIFICATION {evidence_ids:[...]}
--   EVENT_ORDERING           {order:[...]}           EVIDENCE_COMPARISON     {a,b}
--   CONFIDENCE               {value}
do $$
declare
  A  constant text := '00000000-0000-0000-0000-0000000000a1';
  D1 constant text := '00000000-0000-0000-0000-0000000000d1';
  D3 constant text := '00000000-0000-0000-0000-0000000000d3';
  v_case  constant uuid := '7d1c9a10-0000-4000-8000-000000000001';
  v_ver   constant uuid := '7d1c9a10-0000-4000-8000-000000000002';
  v_stage constant uuid := '7d1c9a10-0000-4000-8000-000000000003';
  v_scene constant uuid := '7d1c9a10-0000-4000-8000-000000000004';
  v_ev1   constant uuid := '7d1c9a10-0000-4000-8000-0000000000a1';
  v_ev2   constant uuid := '7d1c9a10-0000-4000-8000-0000000000a2';
  v_ev3   constant uuid := '7d1c9a10-0000-4000-8000-0000000000a3';
  q_ms    constant uuid := '7d1c9a10-0000-4000-8000-0000000000b1';
  q_evi   constant uuid := '7d1c9a10-0000-4000-8000-0000000000b2';
  q_ord   constant uuid := '7d1c9a10-0000-4000-8000-0000000000b3';
  q_cmp   constant uuid := '7d1c9a10-0000-4000-8000-0000000000b4';
  q_conf  constant uuid := '7d1c9a10-0000-4000-8000-0000000000b5';
  v_s uuid; r jsonb; inv jsonb; v_score int; v_events int; v_errors jsonb;
  v_before int; i int; v_case_row jsonb;
begin
  perform set_config('app.uid', A, false);

  -- ================= fixture: one published case with the five structured types =================
  insert into detective_cases(id, slug, title, title_ar, description, description_ar, case_type, difficulty,
      status, created_by, category, estimated_minutes, briefing, briefing_ar, objective, objective_ar, cover_image_path)
  values (v_case, 'grading-contract-fixture', 'Grading contract', 'اختبار التصحيح', 'd', 'd', 'FULL', 2,
      'DRAFT', (select ur.user_id from user_roles ur where ur.role::text = 'SUPER_ADMIN' limit 1),
      'MYSTERY', 10, 'b', 'b', 'o', 'o', 'demo/detective/hybrid-mini/cover.webp')
  on conflict (id) do nothing;

  insert into detective_case_versions(id, case_id, version_number, status, created_by)
  values (v_ver, v_case, 1, 'DRAFT', (select ur.user_id from user_roles ur where ur.role::text = 'SUPER_ADMIN' limit 1))
  on conflict (id) do nothing;

  insert into detective_stages(id, version_id, stage_key, position, title, title_ar, unlock_rule)
  values (v_stage, v_ver, 'scene', 1, 'Scene', 'المشهد', '{}'::jsonb) on conflict (id) do nothing;

  insert into detective_scenes(id, version_id, position, title, title_ar, image_path, introduction, introduction_ar)
  values (v_scene, v_ver, 1, 'Room', 'الغرفة', 'demo/detective/hybrid-mini/scene-1.webp', 'i', 'i')
  on conflict (id) do nothing;

  insert into detective_evidence(id, scene_id, evidence_key, internal_title, public_title, public_title_ar,
      x, y, width, height, public_description, public_description_ar, classification, importance, unlock_rule)
  values
    (v_ev1, v_scene, 'clue-a', 'A', 'Clue A', 'دليل أ', 5, 5, 10, 10, 'a', 'a', 'FACT', 3, '{}'::jsonb),
    (v_ev2, v_scene, 'clue-b', 'B', 'Clue B', 'دليل ب', 20, 5, 10, 10, 'b', 'b', 'FACT', 3, '{}'::jsonb),
    (v_ev3, v_scene, 'clue-c', 'C', 'Clue C', 'دليل ج', 35, 5, 10, 10, 'c', 'c', 'FACT', 3, '{}'::jsonb)
  on conflict (id) do nothing;

  insert into detective_questions(id, version_id, stage_id, question_type, prompt, prompt_ar, options,
      answer_key, accepted_alternatives, explanation, explanation_ar, associated_evidence, points, penalty, position)
  values
    (q_ms, v_ver, v_stage, 'MULTIPLE_SELECT', 'ms', 'ms',
      '[{"id":"a","text":"a","text_ar":"a"},{"id":"b","text":"b","text_ar":"b"},{"id":"c","text":"c","text_ar":"c"}]'::jsonb,
      '{"option_ids":["a","c"]}'::jsonb, '[]'::jsonb, null, null, '{}'::uuid[], 10, -2, 1),
    (q_evi, v_ver, v_stage, 'EVIDENCE_IDENTIFICATION', 'evi', 'evi', '[]'::jsonb,
      jsonb_build_object('evidence_ids', jsonb_build_array(v_ev1::text, v_ev2::text)), '[]'::jsonb, null, null, '{}'::uuid[], 10, -2, 2),
    (q_ord, v_ver, v_stage, 'EVENT_ORDERING', 'ord', 'ord',
      '[{"id":"e1","text":"1","text_ar":"1"},{"id":"e2","text":"2","text_ar":"2"},{"id":"e3","text":"3","text_ar":"3"}]'::jsonb,
      '{"order":["e1","e3","e2"]}'::jsonb, '[]'::jsonb, null, null, '{}'::uuid[], 10, -2, 3),
    (q_cmp, v_ver, v_stage, 'EVIDENCE_COMPARISON', 'cmp', 'cmp', '[]'::jsonb,
      jsonb_build_object('a', v_ev1::text, 'b', v_ev2::text), '[]'::jsonb, null, null, '{}'::uuid[], 10, -2, 4),
    (q_conf, v_ver, v_stage, 'CONFIDENCE', 'conf', 'conf',
      '[{"id":"FACT","text":"F","text_ar":"ف"},{"id":"RUMOR","text":"R","text_ar":"ش"}]'::jsonb,
      '{"value":"FACT"}'::jsonb, '[]'::jsonb, null, null, '{}'::uuid[], 10, -2, 5)
  on conflict (id) do nothing;

  insert into detective_solutions(id, version_id, public_reveal, public_reveal_ar, solution_key,
      alternative_hypotheses, educational_explanation, educational_explanation_ar)
  values ('7d1c9a10-0000-4000-8000-0000000000c1', v_ver, 'reveal', 'كشف', '{}'::jsonb, '[]'::jsonb, 'e', 'e')
  on conflict (id) do nothing;

  v_errors := validate_detective_case(v_case)->'errors';
  if jsonb_array_length(v_errors) <> 0 then raise exception 'FAIL fixture invalid: %', v_errors; end if;
  perform publish_detective_case(v_case);
  raise notice 'ok grading-contract fixture published';

  -- ================= correct payload for every structured type =================
  perform set_config('app.uid', D1, false);
  v_s := (start_detective_session(v_case, 'SOLO')->>'session_id')::uuid;

  -- redaction before answering
  inv := get_detective_investigation(v_s);
  if inv::text ~ '"answer_key"' or inv::text ~ '"admin_explanation"' then raise exception 'FAIL investigation leaks answer key'; end if;
  if exists (select 1 from jsonb_array_elements(coalesce(inv->'questions','[]'::jsonb)) x where x ? 'answer_key') then
    raise exception 'FAIL question payload carries answer_key';
  end if;
  raise notice 'ok investigation payload never exposes answer keys';

  r := submit_detective_answer(v_s, q_ms,   jsonb_build_object('option_ids', jsonb_build_array('a','c')), gen_random_uuid());
  if not (r->>'is_correct')::boolean or (r->>'points_delta')::int <> 10 then raise exception 'FAIL MULTIPLE_SELECT grading: %', r; end if;
  r := submit_detective_answer(v_s, q_evi,  jsonb_build_object('evidence_ids', jsonb_build_array(v_ev1::text, v_ev2::text)), gen_random_uuid());
  if not (r->>'is_correct')::boolean then raise exception 'FAIL EVIDENCE_IDENTIFICATION grading: %', r; end if;
  r := submit_detective_answer(v_s, q_ord,  jsonb_build_object('order', jsonb_build_array('e1','e3','e2')), gen_random_uuid());
  if not (r->>'is_correct')::boolean then raise exception 'FAIL EVENT_ORDERING grading: %', r; end if;
  r := submit_detective_answer(v_s, q_cmp,  jsonb_build_object('a', v_ev1::text, 'b', v_ev2::text), gen_random_uuid());
  if not (r->>'is_correct')::boolean then raise exception 'FAIL EVIDENCE_COMPARISON grading: %', r; end if;
  r := submit_detective_answer(v_s, q_conf, jsonb_build_object('value', 'FACT'), gen_random_uuid());
  if not (r->>'is_correct')::boolean then raise exception 'FAIL CONFIDENCE grading: %', r; end if;

  select score into v_score from detective_player_progress where session_id = v_s and user_id = D1::uuid;
  if v_score <> 50 then raise exception 'FAIL five correct answers should score 50, got %', v_score; end if;
  select count(*) into v_events from detective_score_events where session_id = v_s and event_type = 'DETECTIVE_ANSWER';
  if v_events <> 5 then raise exception 'FAIL expected 5 score events, found %', v_events; end if;
  raise notice 'ok all five structured types graded server-side (+10 each, one event each)';

  -- order-insensitive where the contract says so
  perform set_config('app.uid', D3, false);
  v_s := (start_detective_session(v_case, 'SOLO')->>'session_id')::uuid;
  r := submit_detective_answer(v_s, q_cmp, jsonb_build_object('b', v_ev2::text, 'a', v_ev1::text), gen_random_uuid());
  if not (r->>'is_correct')::boolean then raise exception 'FAIL EVIDENCE_COMPARISON must be order-insensitive: %', r; end if;
  r := submit_detective_answer(v_s, q_ms, jsonb_build_object('option_ids', jsonb_build_array('c','a')), gen_random_uuid());
  if not (r->>'is_correct')::boolean then raise exception 'FAIL MULTIPLE_SELECT must be order-insensitive: %', r; end if;
  raise notice 'ok MULTIPLE_SELECT and EVIDENCE_COMPARISON ignore answer order';

  -- ================= duplicates and idempotent retries never double-score =================
  v_before := (select score from detective_player_progress where session_id = v_s and user_id = D3::uuid);
  -- D3 already answered q_ms correctly above: the replay must return that stored result,
  -- never re-grade the new (wrong) payload.
  r := submit_detective_answer(v_s, q_ms, jsonb_build_object('option_ids', jsonb_build_array('b')), gen_random_uuid());
  if not (r->>'duplicate')::boolean then raise exception 'FAIL duplicate flag missing: %', r; end if;
  if not (r->>'is_correct')::boolean or (r->>'points_delta')::int <> 10 then
    raise exception 'FAIL duplicate must replay the stored result, not re-grade: %', r;
  end if;
  if (select score from detective_player_progress where session_id = v_s and user_id = D3::uuid) <> v_before then
    raise exception 'FAIL duplicate answer changed the score';
  end if;
  select count(*) into v_events from detective_score_events where session_id = v_s and event_type = 'DETECTIVE_ANSWER';
  if v_events <> 2 then raise exception 'FAIL duplicate created a score event (expected 2, found %)', v_events; end if;
  raise notice 'ok duplicate answers replay the first result without a new event';

  -- ================= client cannot assert its own correctness =================
  v_before := (select score from detective_player_progress where session_id = v_s and user_id = D3::uuid);
  r := submit_detective_answer(v_s, q_ord, jsonb_build_object('order', jsonb_build_array('e2','e1','e3'),
        'is_correct', true, 'points_delta', 999, 'score', 9999), gen_random_uuid());
  if (r->>'is_correct')::boolean then raise exception 'FAIL client-supplied is_correct was trusted: %', r; end if;
  if (r->>'points_delta')::int <> -2 then raise exception 'FAIL wrong answer must apply the authored penalty: %', r; end if;
  if (select score from detective_player_progress where session_id = v_s and user_id = D3::uuid) <> v_before - 2 then
    raise exception 'FAIL client-supplied score was trusted';
  end if;
  raise notice 'ok client-supplied correctness/score fields are ignored';

  -- ================= malformed and partial payloads fail safely =================
  -- Each probe gets its own session so uniqueness cannot short-circuit to `duplicate`.
  declare
    v_uid uuid; v_q uuid; v_payload jsonb;
    v_probes jsonb := jsonb_build_array(
      jsonb_build_object('q', q_ms::text,   'p', '{}'::jsonb),
      jsonb_build_object('q', q_ms::text,   'p', jsonb_build_object('option_ids', 'a')),
      jsonb_build_object('q', q_ms::text,   'p', jsonb_build_object('option_ids', jsonb_build_array())),
      jsonb_build_object('q', q_evi::text,  'p', jsonb_build_object('evidence_ids', jsonb_build_array('not-a-uuid'))),
      jsonb_build_object('q', q_evi::text,  'p', jsonb_build_object('evidence_ids', 7)),
      jsonb_build_object('q', q_ord::text,  'p', jsonb_build_object('order', 'e1')),
      jsonb_build_object('q', q_ord::text,  'p', jsonb_build_object('order', jsonb_build_array(1, 2, 3))),
      jsonb_build_object('q', q_cmp::text,  'p', jsonb_build_object('a', v_ev1::text)),
      jsonb_build_object('q', q_cmp::text,  'p', jsonb_build_object('a', v_ev1::text, 'b', v_ev1::text)),
      jsonb_build_object('q', q_conf::text, 'p', jsonb_build_object('value', null))
    );
  begin
    for i in 0 .. jsonb_array_length(v_probes) - 1 loop
      v_q := (v_probes->i->>'q')::uuid;
      v_payload := v_probes->i->'p';
      -- A brand-new player per probe: start_detective_session resumes an existing
      -- active session, which would turn every probe into a `duplicate` replay.
      v_uid := gen_random_uuid();
      insert into auth.users(id) values (v_uid) on conflict do nothing;
      perform set_config('app.uid', v_uid::text, false);
      v_s := (start_detective_session(v_case, 'SOLO')->>'session_id')::uuid;
      begin
        r := submit_detective_answer(v_s, v_q, v_payload, gen_random_uuid());
      exception when others then
        raise exception 'FAIL malformed payload % raised a raw SQL error: % (%)', v_payload, sqlerrm, sqlstate;
      end;
      if coalesce((r->>'is_correct')::boolean, true) then
        raise exception 'FAIL malformed payload % was graded correct: %', v_payload, r;
      end if;
      select count(*) into v_events from detective_score_events where session_id = v_s and event_type = 'DETECTIVE_ANSWER';
      if v_events <> 1 then raise exception 'FAIL malformed payload % produced % events', v_payload, v_events; end if;
    end loop;
    raise notice 'ok 10 malformed/partial payloads are graded incorrect without SQL errors or extra events';
  end;

  -- ================= unauthorized and foreign sessions are refused =================
  perform set_config('app.uid', D1, false);
  v_s := (start_detective_session(v_case, 'SOLO')->>'session_id')::uuid;
  perform set_config('app.uid', D3, false);
  begin
    perform submit_detective_answer(v_s, q_ms, jsonb_build_object('option_ids', jsonb_build_array('a','c')), gen_random_uuid());
    raise exception 'FAIL outsider submitted into another session';
  exception when others then
    if sqlerrm <> 'session_forbidden' then raise; end if;
  end;
  raise notice 'ok answers from a non-member session are refused';

  -- a question from a different (unpublished) case is not answerable here
  perform set_config('app.uid', D1, false);
  v_before := (select count(*) from detective_submissions where session_id = v_s)::int;
  begin
    perform submit_detective_answer(v_s, '7d1c9a10-0000-4000-8000-0000000000ff', jsonb_build_object('option_ids', jsonb_build_array('a')), gen_random_uuid());
    raise exception 'FAIL unknown question accepted';
  exception when others then
    if sqlerrm <> 'question_forbidden' then raise; end if;
  end;
  raise notice 'ok unknown questions are rejected';
end $$;
