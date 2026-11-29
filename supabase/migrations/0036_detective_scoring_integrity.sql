-- 0036: Detective scoring integrity — REBASED onto the production hotfixes of 2026-11-28.
--
-- Why this file exists instead of 0034: 0034 was written against the repository's pre-hotfix bodies
-- (0021/0029). Production runs `detective_inspection_stage_and_score_guard_20261128` and
-- `detective_area_hint_stage_guard_20261128`, which add behaviours that do not exist in the repository:
--   * detective_inspect: `requires_stage_key` lock check on hits AND on the warm/cold probe,
--     per-evidence `unlock_rule->'discovery_points'` scoring (0..100), a NULL-coordinate guard,
--     `on conflict (session_id, evidence_id, discovered_by) do nothing returning id`, and a
--     `{found:false, warm:false}` response for a locked hit.
--   * detective_use_hint: `requires_stage_key` filter on area hints.
-- Deploying 0034 unchanged would have DELETED all of that. The bodies below are the verbatim production
-- bodies with only the session lock (and, for answers, grading + duplicate handling) added.
--
-- Defects fixed (reproduced on the identical schema in Phase 0):
--   1. detective_inspect scored after a swallowed conflict -> 2 events, +20 for a 10-point clue.
--   2. submit_detective_answer check-then-insert -> 4 rows/+40 for one question with different keys, and a
--      raw 23505 on the idempotency key for concurrent same-key retries.
--   3. detective_use_hint counted limits before inserting -> max_hints/cooldown could be exceeded.
--   4. detective_finish read bonus_awarded without a lock -> LINK_BONUS could be awarded twice.
--
-- Also fixes server-side grading for question types that were previously graded as free text
-- (MULTIPLE_SELECT, EVIDENCE_IDENTIFICATION, EVIDENCE_COMPARISON, EVENT_ORDERING, CONFIDENCE).
-- Accepted answer shapes (JSON):
--   MULTIPLE_SELECT           answer {option_ids:[uuid...]}      key {option_ids:[uuid...]}
--   EVIDENCE_IDENTIFICATION   answer {evidence_ids:[uuid...]}    key {evidence_ids:[uuid...]}
--   EVENT_ORDERING            answer {order:[key...]}            key {order:[key...]} (or a bare array)
--   EVIDENCE_COMPARISON       answer {a:uuid,b:uuid}             key {a:uuid,b:uuid} (order-insensitive)
--   CONFIDENCE                answer {value:'FACT'|...}          key {value:'FACT'|...}
-- MULTIPLE_CHOICE / SUSPECT_SELECTION / CONTRADICTION_IDENTIFICATION / FINAL_CONCLUSION keep using
-- {option_id}; TRUE_FALSE keeps {value}; EVIDENCE_RELATIONSHIP and SHORT_TEXT are unchanged.
--
--   5. (Phase 0.9) EVENT_ORDERING grading read `array_agg(...)` with a query-level `order by n`
--      beside it -> 42803 "column t.n must appear in GROUP BY" for EVERY ordering answer, so an
--      ordering question could never be answered. The ordinality now drives the aggregate
--      (`array_agg(x order by n)`), and a non-array payload grades incorrect instead of raising, so
--      malformed answers fail safely for all five structured types.
--
-- Additive/corrective only: no table, column, policy or signature changes. Every function keeps its grants.

-- ---------- session-level serialisation helper ----------
create or replace function public.detective_lock_session(p_session uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform 1 from detective_sessions where id = p_session for update;
end $$;
revoke all on function public.detective_lock_session(uuid) from public, anon, authenticated;

-- ---------- discovery: production stage/score guard + session lock ----------
create or replace function detective_inspect(p_session uuid, p_scene uuid, p_x numeric, p_y numeric) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  v_version uuid;
  v_found uuid[];
  e detective_evidence%rowtype;
  v_tol numeric := 1.5;
  v_recent int;
  v_points int;
  v_score int;
  v_locked boolean := false;
  v_warm boolean := false;
  v_discovery_id uuid;
begin
  v_version := detective_require_playing(p_session);
  perform detective_lock_session(p_session);
  if not exists (select 1 from detective_scenes where id = p_scene and version_id = v_version) then
    raise exception 'scene_forbidden';
  end if;
  if p_x is null or p_y is null or p_x < 0 or p_x > 100 or p_y < 0 or p_y > 100 then
    raise exception 'invalid_point';
  end if;

  select count(*) into v_recent
  from detective_inspections
  where session_id = p_session and user_id = auth.uid() and created_at > now() - interval '1 minute';
  if v_recent >= 40 then raise exception 'slow_down'; end if;

  v_found := detective_found_ids(p_session);
  select * into e
  from detective_evidence
  where scene_id = p_scene
    and p_x between x - v_tol and x + width + v_tol
    and p_y between y - v_tol and y + height + v_tol
  order by (id = any(v_found)), width * height
  limit 1;

  if e.id is not null and not (e.id = any(v_found)) then
    v_locked := exists (
      select 1
      from jsonb_array_elements_text(coalesce(e.unlock_rule->'requires_evidence', '[]'::jsonb)) r
      where not (r::uuid = any(v_found))
    );
    if not v_locked and coalesce(e.unlock_rule->>'requires_stage_key', '') <> '' then
      v_locked := not exists (
        select 1 from detective_stages st
        where st.version_id = v_version
          and st.stage_key = e.unlock_rule->>'requires_stage_key'
          and detective_stage_unlocked(p_session, st.id)
      );
    end if;
  end if;

  insert into detective_inspections(session_id, user_id, scene_id, x, y, evidence_id)
  values (p_session, auth.uid(), p_scene, p_x, p_y,
          case when e.id is not null and not v_locked then e.id end);

  if e.id is null then
    select exists (
      select 1
      from detective_evidence ev
      where ev.scene_id = p_scene
        and not (ev.id = any(v_found))
        and not exists (
          select 1
          from jsonb_array_elements_text(coalesce(ev.unlock_rule->'requires_evidence', '[]'::jsonb)) r
          where not (r::uuid = any(v_found))
        )
        and (
          coalesce(ev.unlock_rule->>'requires_stage_key', '') = ''
          or exists (
            select 1 from detective_stages st
            where st.version_id = v_version
              and st.stage_key = ev.unlock_rule->>'requires_stage_key'
              and detective_stage_unlocked(p_session, st.id)
          )
        )
        and sqrt(power(p_x - (ev.x + ev.width / 2), 2) + power(p_y - (ev.y + ev.height / 2), 2)) < 12
    ) into v_warm;
    return jsonb_build_object('found', false, 'warm', v_warm);
  end if;

  if v_locked then
    return jsonb_build_object('found', false, 'warm', false);
  end if;
  if e.id = any(v_found) then
    return jsonb_build_object('found', true, 'already', true, 'evidence', jsonb_build_object('id', e.id));
  end if;

  insert into detective_discoveries(session_id, evidence_id, discovered_by, inspection_status)
  values (p_session, e.id, auth.uid(), 'DISCOVERED')
  on conflict (session_id, evidence_id, discovered_by) do nothing
  returning id into v_discovery_id;

  if v_discovery_id is null then
    return jsonb_build_object('found', true, 'already', true, 'evidence', jsonb_build_object('id', e.id));
  end if;

  if e.unlock_rule ? 'discovery_points' then
    if jsonb_typeof(e.unlock_rule->'discovery_points') <> 'number'
       or (e.unlock_rule->>'discovery_points') !~ '^-?[0-9]+$' then
      raise exception 'invalid_discovery_points';
    end if;
    v_points := (e.unlock_rule->>'discovery_points')::integer;
  else
    -- Preserve the existing scoring behavior for cases without explicit per-evidence values.
    v_points := 5 + case when e.importance >= 4 then 5 else 0 end;
  end if;
  if v_points < 0 or v_points > 100 then raise exception 'invalid_discovery_points'; end if;

  v_score := detective_add_score(p_session, 'DISCOVERY', v_points);
  return jsonb_build_object(
    'found', true,
    'points', v_points,
    'score', v_score,
    'evidence', jsonb_build_object(
      'id', e.id,
      'evidence_key', e.evidence_key,
      'public_title', e.public_title,
      'public_title_ar', e.public_title_ar,
      'public_description', e.public_description,
      'public_description_ar', e.public_description_ar,
      'classification', e.classification,
      'importance', e.importance,
      'x', e.x,
      'y', e.y,
      'width', e.width,
      'height', e.height,
      'scene_id', e.scene_id
    )
  );
end $$;
revoke all on function detective_inspect(uuid, uuid, numeric, numeric) from public, anon;
grant execute on function detective_inspect(uuid, uuid, numeric, numeric) to authenticated;

-- ---------- answers: lock + all question types + duplicate handling ----------
create or replace function submit_detective_answer(p_session uuid, p_question uuid, p_answer jsonb, p_idempotency_key uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare v_version uuid; v_q detective_questions%rowtype; v_prev detective_submissions%rowtype; v_correct boolean := false; v_text text;
  v_delta int; v_score int; v_sub uuid; v_correct_option text; v_list text[]; v_key text[];
begin
  if p_idempotency_key is null then raise exception 'unauthorized'; end if;
  v_version := detective_require_playing(p_session);
  perform detective_lock_session(p_session);

  -- idempotent replay: the same key always returns the original stored result, never a second score event
  select * into v_prev from detective_submissions where idempotency_key = p_idempotency_key;
  if v_prev.id is not null then
    if v_prev.session_id <> p_session or v_prev.question_id <> p_question or v_prev.submitted_by <> auth.uid() then
      raise exception 'idempotency_conflict';
    end if;
    if v_prev.answer is distinct from p_answer then raise exception 'idempotency_conflict'; end if;
    select * into v_q from detective_questions where id = p_question and version_id = v_version;
    if v_q.answer_key ? 'option_id' then v_correct_option := v_q.answer_key->>'option_id'; end if;
    select score into v_score from detective_player_progress where session_id = p_session and user_id = auth.uid();
    return jsonb_build_object('submission_id', v_prev.id, 'is_correct', v_prev.is_correct, 'points_delta', v_prev.points_delta,
      'score', v_score, 'duplicate', true,
      'correct_option', case when v_q.question_type <> 'FINAL_CONCLUSION' then v_correct_option end,
      'explanation', case when v_q.question_type <> 'FINAL_CONCLUSION' then v_q.explanation end,
      'explanation_ar', case when v_q.question_type <> 'FINAL_CONCLUSION' then v_q.explanation_ar end);
  end if;

  select * into v_q from detective_questions where id = p_question and version_id = v_version;
  if v_q.id is null then raise exception 'question_forbidden'; end if;
  select * into v_prev from detective_submissions where session_id = p_session and question_id = p_question and (submitted_by = auth.uid() or detective_shared(p_session)) limit 1;
  if v_prev.id is not null then
    return jsonb_build_object('submission_id', v_prev.id, 'is_correct', v_prev.is_correct, 'points_delta', v_prev.points_delta, 'duplicate', true);
  end if;
  if not detective_stage_unlocked(p_session, v_q.stage_id) then raise exception 'stage_locked'; end if;

  if v_q.answer_key ? 'option_id' then
    -- MULTIPLE_CHOICE, SUSPECT_SELECTION, CONTRADICTION_IDENTIFICATION, FINAL_CONCLUSION
    v_correct := coalesce(p_answer->>'option_id', '') = v_q.answer_key->>'option_id';
    v_correct_option := v_q.answer_key->>'option_id';
  elsif v_q.question_type = 'MULTIPLE_SELECT' then
    -- A non-array is a malformed answer, not an error: grade it incorrect.
    if jsonb_typeof(p_answer->'option_ids') = 'array' then
      select array_agg(lower(trim(x)) order by lower(trim(x)))
        into v_list from jsonb_array_elements_text(p_answer->'option_ids') x;
    end if;
    if jsonb_typeof(v_q.answer_key->'option_ids') = 'array' then
      select array_agg(lower(trim(x)) order by lower(trim(x)))
        into v_key from jsonb_array_elements_text(v_q.answer_key->'option_ids') x;
    end if;
    v_correct := v_list is not null and v_key is not null and v_list = v_key;
  elsif v_q.question_type = 'EVIDENCE_IDENTIFICATION' then
    if jsonb_typeof(p_answer->'evidence_ids') = 'array' then
      select array_agg(lower(trim(x)) order by lower(trim(x)))
        into v_list from jsonb_array_elements_text(p_answer->'evidence_ids') x;
    end if;
    if jsonb_typeof(v_q.answer_key->'evidence_ids') = 'array' then
      select array_agg(lower(trim(x)) order by lower(trim(x)))
        into v_key from jsonb_array_elements_text(v_q.answer_key->'evidence_ids') x;
    end if;
    v_correct := v_list is not null and v_key is not null and v_list = v_key;
  elsif v_q.question_type = 'EVENT_ORDERING' then
    -- Position IS the answer here, so the ordinality must drive array_agg
    -- (`array_agg(... order by n)`). A trailing query-level `order by n` is
    -- invalid next to an aggregate and raised 42803 for every ordering answer.
    if jsonb_typeof(p_answer->'order') = 'array' then
      select array_agg(lower(trim(x)) order by n)
        into v_list from jsonb_array_elements_text(p_answer->'order') with ordinality t(x, n);
    end if;
    if jsonb_typeof(v_q.answer_key) = 'array' then
      select array_agg(lower(trim(x)) order by n)
        into v_key from jsonb_array_elements_text(v_q.answer_key) with ordinality t(x, n);
    elsif jsonb_typeof(v_q.answer_key->'order') = 'array' then
      select array_agg(lower(trim(x)) order by n)
        into v_key from jsonb_array_elements_text(v_q.answer_key->'order') with ordinality t(x, n);
    end if;
    v_correct := v_list is not null and v_key is not null and v_list = v_key;
  elsif v_q.question_type = 'EVIDENCE_COMPARISON' then
    select coalesce(array_agg(lower(trim(x)) order by lower(trim(x))), '{}')
      into v_list from jsonb_array_elements_text(jsonb_build_array(coalesce(p_answer->>'a', ''), coalesce(p_answer->>'b', ''))) x
      where trim(x) <> '';
    select coalesce(array_agg(lower(trim(x)) order by lower(trim(x))), '{}')
      into v_key from jsonb_array_elements_text(jsonb_build_array(coalesce(v_q.answer_key->>'a', ''), coalesce(v_q.answer_key->>'b', ''))) x
      where trim(x) <> '';
    v_correct := coalesce(array_length(v_key, 1) = 2 and v_list = v_key, false);
  elsif v_q.question_type = 'CONFIDENCE' then
    v_correct := coalesce(p_answer->>'value', '') = coalesce(v_q.answer_key->>'value', '')
                 and coalesce(v_q.answer_key->>'value', '') <> '';
  elsif v_q.question_type = 'EVIDENCE_RELATIONSHIP' then
    v_correct := ((p_answer->>'from' = v_q.answer_key->>'from' and p_answer->>'to' = v_q.answer_key->>'to')
                  or (p_answer->>'from' = v_q.answer_key->>'to' and p_answer->>'to' = v_q.answer_key->>'from'))
      and coalesce(p_answer->>'relation', '') = coalesce(v_q.answer_key->>'relation', '');
  elsif v_q.question_type = 'TRUE_FALSE' then
    v_correct := coalesce(p_answer->>'value', '') = coalesce(v_q.answer_key->>'value', '');
  else
    v_text := lower(trim(coalesce(p_answer->>'text', p_answer->>'answer', '')));
    v_correct := v_text <> '' and (v_text = lower(trim(coalesce(v_q.answer_key->>'answer', '')))
      or exists (select 1 from jsonb_array_elements(coalesce(v_q.accepted_alternatives, '[]'::jsonb)) a where lower(trim(coalesce(a->>'answer', ''))) = v_text));
  end if;
  v_delta := case when v_correct then v_q.points else v_q.penalty end;

  begin
    insert into detective_submissions(session_id, question_id, submitted_by, answer, is_correct, points_delta, idempotency_key)
    values (p_session, p_question, auth.uid(), p_answer, v_correct, v_delta, p_idempotency_key) returning id into v_sub;
  exception when unique_violation then
    -- A concurrent request won the race (0037 adds the (session, question, submitted_by) constraint).
    -- Never fail the player, never score twice: re-read the stored row and return it as an idempotent replay.
    select * into v_prev from detective_submissions
     where session_id = p_session and question_id = p_question and submitted_by = auth.uid();
    if v_prev.id is null then
      select * into v_prev from detective_submissions where idempotency_key = p_idempotency_key;
      if v_prev.id is null
         or v_prev.session_id <> p_session
         or v_prev.question_id <> p_question
         or v_prev.submitted_by <> auth.uid() then
        raise exception 'idempotency_conflict';
      end if;
    end if;
    select score into v_score from detective_player_progress where session_id = p_session and user_id = auth.uid();
    return jsonb_build_object('submission_id', v_prev.id, 'is_correct', v_prev.is_correct, 'points_delta', v_prev.points_delta,
      'score', v_score, 'duplicate', true,
      'correct_option', case when v_q.question_type <> 'FINAL_CONCLUSION' then v_correct_option end,
      'explanation', case when v_q.question_type <> 'FINAL_CONCLUSION' then v_q.explanation end,
      'explanation_ar', case when v_q.question_type <> 'FINAL_CONCLUSION' then v_q.explanation_ar end);
  end;

  v_score := detective_add_score(p_session, 'DETECTIVE_ANSWER', v_delta);
  update detective_player_progress set current_stage_id = detective_current_stage(p_session) where session_id = p_session and user_id = auth.uid();
  return jsonb_build_object('submission_id', v_sub, 'is_correct', v_correct, 'points_delta', v_delta, 'score', v_score,
    'correct_option', case when v_q.question_type <> 'FINAL_CONCLUSION' then v_correct_option end,
    'explanation', case when v_q.question_type <> 'FINAL_CONCLUSION' then v_q.explanation end,
    'explanation_ar', case when v_q.question_type <> 'FINAL_CONCLUSION' then v_q.explanation_ar end);
end $$;
revoke all on function submit_detective_answer(uuid, uuid, jsonb, uuid) from public, anon;
grant execute on function submit_detective_answer(uuid, uuid, jsonb, uuid) to authenticated;

-- ---------- hints: production area-hint stage guard + session lock ----------
create or replace function detective_use_hint(p_session uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  v_version uuid;
  v_stage uuid;
  v_found uuid[];
  h detective_hints%rowtype;
  e detective_evidence%rowtype;
  v_score int;
  v_pen int;
  v_g jsonb;
  v_used int;
  v_last timestamptz;
begin
  v_version := detective_require_playing(p_session);
  perform detective_lock_session(p_session);
  v_g := coalesce(detective_case_settings(v_version)->'guidance', '{}'::jsonb);
  select count(*), max(created_at) into v_used, v_last
  from detective_hint_uses
  where session_id = p_session and user_id = auth.uid();
  if (v_g->>'max_hints') is not null and v_used >= (v_g->>'max_hints')::int then
    raise exception 'hint_limit';
  end if;
  if coalesce((v_g->>'cooldown_seconds')::int, 0) > 0 and v_last is not null
     and v_last > now() - make_interval(secs => (v_g->>'cooldown_seconds')::int) then
    raise exception 'hint_cooldown';
  end if;

  v_stage := detective_current_stage(p_session);
  v_found := detective_found_ids(p_session);
  select * into h
  from detective_hints dh
  where dh.version_id = v_version
    and (dh.stage_id = v_stage or dh.stage_id is null)
    and coalesce((dh.unlock_rule->>'requires_discoveries')::int, 0) <= coalesce(array_length(v_found, 1), 0)
    and not exists (
      select 1 from detective_hint_uses u
      where u.session_id = p_session and u.user_id = auth.uid() and u.hint_key = 'text:' || dh.id
    )
  order by dh.level, dh.position
  limit 1;
  if h.id is not null then
    v_pen := least(0, coalesce(h.penalty, -2));
    insert into detective_hint_uses(session_id, user_id, hint_key, penalty)
    values (p_session, auth.uid(), 'text:' || h.id, v_pen);
    v_score := detective_add_score(p_session, 'HINT', v_pen);
    return jsonb_build_object('kind', 'text', 'level', h.level, 'text', h.hint_text,
      'text_ar', h.hint_text_ar, 'penalty', v_pen, 'score', v_score);
  end if;

  if coalesce((v_g->>'area_hints')::boolean, true) is false then raise exception 'no_hints'; end if;
  select ev.* into e
  from detective_evidence ev
  join detective_scenes sc on sc.id = ev.scene_id
  where sc.version_id = v_version
    and not (ev.id = any(v_found))
    and not exists (
      select 1
      from jsonb_array_elements_text(coalesce(ev.unlock_rule->'requires_evidence', '[]'::jsonb)) r
      where not (r::uuid = any(v_found))
    )
    and (
      coalesce(ev.unlock_rule->>'requires_stage_key', '') = ''
      or exists (
        select 1 from detective_stages st
        where st.version_id = v_version
          and st.stage_key = ev.unlock_rule->>'requires_stage_key'
          and detective_stage_unlocked(p_session, st.id)
      )
    )
    and not exists (
      select 1 from detective_hint_uses u
      where u.session_id = p_session and u.user_id = auth.uid() and u.hint_key = 'area:' || ev.id
    )
  order by ev.importance desc, sc.position, ev.id
  limit 1;
  if e.id is null then raise exception 'no_hints'; end if;

  v_pen := coalesce((v_g->>'area_penalty')::int, -3);
  insert into detective_hint_uses(session_id, user_id, hint_key, penalty)
  values (p_session, auth.uid(), 'area:' || e.id, v_pen);
  v_score := detective_add_score(p_session, 'HINT', v_pen);
  return jsonb_build_object('kind', 'area', 'level', 3, 'scene_id', e.scene_id,
    'cx', round((e.x + e.width / 2) / 5) * 5,
    'cy', round((e.y + e.height / 2) / 5) * 5,
    'r', greatest(12, round(greatest(e.width, e.height))),
    'penalty', v_pen, 'score', v_score);
end $$;
revoke all on function detective_use_hint(uuid) from public, anon;
grant execute on function detective_use_hint(uuid) to authenticated;

-- ---------- verdict: captain + serialised single submission ----------
create or replace function detective_submit_verdict(p_session uuid, p_suspect uuid, p_motive text, p_method text, p_evidence uuid[], p_timeline text[], p_explanation text default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare v_version uuid; v_found uuid[]; g jsonb;
begin
  v_version := detective_require_playing(p_session);
  perform detective_lock_session(p_session);
  if not exists (select 1 from detective_verdict_criteria where version_id = v_version) then raise exception 'no_verdict_stage'; end if;
  if not detective_is_captain(p_session) then raise exception 'captain_only'; end if;
  if exists (select 1 from detective_verdicts where session_id = p_session) then raise exception 'verdict_already_submitted'; end if;
  if p_suspect is null or not exists (select 1 from detective_suspects where id = p_suspect and version_id = v_version) then raise exception 'suspect_not_found'; end if;
  v_found := detective_found_ids(p_session);
  if exists (select 1 from unnest(coalesce(p_evidence, '{}')) x where not (x = any(v_found))) then raise exception 'evidence_not_found'; end if;
  if coalesce(array_length(p_evidence, 1), 0) > 6 then raise exception 'too_much_evidence'; end if;
  if coalesce(array_length(p_timeline, 1), 0) > 12 then raise exception 'too_many_events'; end if;
  g := detective_grade_verdict(v_version, p_suspect, p_motive, p_method, p_evidence, p_timeline);
  insert into detective_verdicts(session_id, submitted_by, suspect_id, motive, method, evidence, timeline, explanation, breakdown, points)
  values (p_session, auth.uid(), p_suspect, p_motive, p_method, coalesce(p_evidence, '{}'), coalesce(p_timeline, '{}'), nullif(trim(p_explanation), ''), g, (g->>'total')::int)
  on conflict (session_id) do nothing;
  return jsonb_build_object('submitted', true);
end $$;
revoke all on function detective_submit_verdict(uuid, uuid, text, text, uuid[], text[], text) from public, anon;
grant execute on function detective_submit_verdict(uuid, uuid, text, text, uuid[], text[], text) to authenticated;

-- ---------- finish: lock + never award a bonus we cannot prove, never fail on a missing progress row ----------
create or replace function detective_finish(p_session uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare v_version uuid; v_links int; s detective_sessions%rowtype; vd detective_verdicts%rowtype; v_bonus boolean;
begin
  v_version := detective_require_playing(p_session);
  perform detective_lock_session(p_session);
  if exists (select 1 from detective_questions q where q.version_id = v_version and q.question_type = 'FINAL_CONCLUSION'
      and not exists (select 1 from detective_submissions sb where sb.session_id = p_session and sb.question_id = q.id and (sb.submitted_by = auth.uid() or detective_shared(p_session))))
  then raise exception 'conclusion_required'; end if;
  if exists (select 1 from detective_verdict_criteria where version_id = v_version) then
    if not detective_is_captain(p_session) then raise exception 'captain_only'; end if;
    if not exists (select 1 from detective_verdicts where session_id = p_session) then raise exception 'verdict_required'; end if;
  end if;
  select count(*) into v_links from detective_board_links b where b.session_id = p_session and (b.user_id = auth.uid() or detective_shared(p_session))
    and exists (select 1 from detective_evidence_relations r where r.version_id = v_version and r.relation_type = b.relation
      and ((b.from_evidence = r.from_evidence_id and b.to_evidence = r.to_evidence_id) or (b.from_evidence = r.to_evidence_id and b.to_evidence = r.from_evidence_id)));
  select bonus_awarded into v_bonus from detective_player_progress where session_id = p_session and user_id = auth.uid() for update;
  if v_links > 0 and v_bonus is not null and not v_bonus then
    perform detective_add_score(p_session, 'LINK_BONUS', v_links * 10);
  end if;
  select * into vd from detective_verdicts where session_id = p_session for update;
  if vd.session_id is not null and not vd.awarded then
    if vd.points > 0 then perform detective_add_score(p_session, 'VERDICT', vd.points); end if;
    update detective_verdicts set awarded = true where session_id = p_session;
  end if;
  update detective_player_progress set completed_at = now(), bonus_awarded = true where session_id = p_session and user_id = auth.uid();
  if detective_shared(p_session) then update detective_player_progress set completed_at = coalesce(completed_at, now()), bonus_awarded = true where session_id = p_session; end if;
  select * into s from detective_sessions where id = p_session;
  if (s.room_id is null and s.created_by = auth.uid()) or detective_shared(p_session) then update detective_sessions set status = 'FINISHED', finished_at = now() where id = p_session; end if;
  update detective_parties pa set status = 'FINISHED', updated_at = now()
   where pa.id in (select party_id from detective_party_members where session_id = p_session)
     and not exists (select 1 from detective_party_members m join detective_player_progress pp on pp.session_id = m.session_id and pp.user_id = m.user_id
                     where m.party_id = pa.id and m.status = 'ACTIVE' and pp.completed_at is null);
  return detective_report(p_session);
end $$;
revoke all on function detective_finish(uuid) from public, anon;
grant execute on function detective_finish(uuid) to authenticated;

revoke all on function public.detective_lock_session(uuid) from public, anon, authenticated;
