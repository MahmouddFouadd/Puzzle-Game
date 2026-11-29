-- 0043: restore server-side reveal gating in get_detective_session_payload (GitHub issue #26).
--
-- Defect (production only): the 2026-11-28 hotfix `20261128173717 player_identity_and_detective_media`
-- (applied directly in production, never in the repository) replaced this function with an older,
-- ungated body. For every case it returned:
--   * every scene's evidence, including hotspot coordinates (x, y, width, height), before discovery;
--   * the full timeline, ignoring detective_timeline_events.reveal_evidence;
--   * every question's prompt and options, ignoring stage locks;
-- and dropped evidence_total / timeline_hidden / stage unlock flags that the client relies on.
-- It also authorised only the session creator and room members, not detective party members.
-- Answer keys were never included.
--
-- Fix: the gated body from 0030 (evidence only when discovered via detective_found_ids, timeline only
-- when its reveal evidence is found, locked stages hide prompts/options), authorised through
-- detective_session_version (creator, room member or ACTIVE party member). The hotfix's one intended
-- addition, `zoom_image_path`, is kept — but only on discovered evidence.
-- Discovery itself still happens only through detective_inspect (server-side hit test), so a client can
-- no longer learn hotspot positions from the payload.
--
-- Admins/editors are unaffected: they read case content through the Studio tables under RLS
-- (story.manage), not through this player payload.
-- Rollback (forward change): re-create the previous body from the rollback artifacts of 2026-11-29.

create or replace function get_detective_session_payload(p_session uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare v_version uuid; v_found uuid[]; v_cur uuid;
begin
  v_version := detective_session_version(p_session);
  if v_version is null then raise exception 'session_forbidden'; end if;
  v_found := detective_found_ids(p_session);
  v_cur := detective_current_stage(p_session);
  return jsonb_build_object(
    'session', (select jsonb_build_object('id', s.id, 'mode', s.mode, 'sharing', s.sharing, 'status', s.status, 'version_id', s.version_id) from detective_sessions s where s.id = p_session),
    'case', (select jsonb_build_object('id', c.id, 'slug', c.slug, 'title', c.title, 'title_ar', c.title_ar, 'description', c.description, 'description_ar', c.description_ar,
        'briefing', c.briefing, 'briefing_ar', c.briefing_ar, 'objective', c.objective, 'objective_ar', c.objective_ar, 'category', c.category,
        'estimated_minutes', c.estimated_minutes, 'difficulty', c.difficulty, 'cover_image_path', c.cover_image_path, 'case_type', c.case_type,
        'age_min', c.age_min, 'age_max', c.age_max)
      from detective_cases c join detective_case_versions v on v.case_id = c.id where v.id = v_version),
    'stages', coalesce((select jsonb_agg(jsonb_build_object('id', st.id, 'stage_key', st.stage_key, 'position', st.position, 'title', st.title, 'title_ar', st.title_ar,
        'unlocked', detective_stage_unlocked(p_session, st.id), 'current', st.id = v_cur,
        'questions_total', (select count(*) from detective_questions q where q.stage_id = st.id)) order by st.position)
      from detective_stages st where st.version_id = v_version), '[]'::jsonb),
    'scenes', coalesce((select jsonb_agg(jsonb_build_object('id', sc.id, 'position', sc.position, 'title', sc.title, 'title_ar', sc.title_ar, 'image_path', sc.image_path,
        'introduction', sc.introduction, 'introduction_ar', sc.introduction_ar,
        'evidence_total', (select count(*) from detective_evidence e where e.scene_id = sc.id),
        'evidence', coalesce((select jsonb_agg(jsonb_build_object('id', e.id, 'evidence_key', e.evidence_key, 'public_title', e.public_title, 'public_title_ar', e.public_title_ar,
            'x', e.x, 'y', e.y, 'width', e.width, 'height', e.height, 'zoom_image_path', e.zoom_image_path, 'public_description', e.public_description, 'public_description_ar', e.public_description_ar,
            'classification', e.classification, 'importance', e.importance) order by e.evidence_key)
          from detective_evidence e where e.scene_id = sc.id and e.id = any(v_found)), '[]'::jsonb)) order by sc.position)
      from detective_scenes sc where sc.version_id = v_version), '[]'::jsonb),
    'questions', coalesce((select jsonb_agg(jsonb_build_object('id', q.id, 'stage_id', q.stage_id, 'question_type', q.question_type,
        'prompt', case when detective_stage_unlocked(p_session, q.stage_id) then q.prompt end,
        'prompt_ar', case when detective_stage_unlocked(p_session, q.stage_id) then q.prompt_ar end,
        'options', case when detective_stage_unlocked(p_session, q.stage_id) then q.options else '[]'::jsonb end,
        'associated_evidence', q.associated_evidence, 'points', q.points, 'penalty', q.penalty, 'position', q.position,
        'locked', not detective_stage_unlocked(p_session, q.stage_id),
        'answered', (select jsonb_build_object('is_correct', sb.is_correct, 'points_delta', sb.points_delta, 'answer', sb.answer,
            'correct_option', case when q.question_type <> 'FINAL_CONCLUSION' then q.answer_key->>'option_id' end,
            'explanation', case when q.question_type <> 'FINAL_CONCLUSION' then q.explanation end,
            'explanation_ar', case when q.question_type <> 'FINAL_CONCLUSION' then q.explanation_ar end)
          from detective_submissions sb where sb.session_id = p_session and sb.question_id = q.id and (sb.submitted_by = auth.uid() or detective_shared(p_session)) order by sb.created_at limit 1))
        order by (select position from detective_stages where id = q.stage_id), q.position)
      from detective_questions q where q.version_id = v_version), '[]'::jsonb),
    'suspects', coalesce((select jsonb_agg(jsonb_build_object('id', sp.id, 'name', sp.name, 'name_ar', sp.name_ar, 'description', sp.description, 'description_ar', sp.description_ar,
        'relationship', sp.relationship, 'alibi', sp.alibi,
        'statements', coalesce((select jsonb_agg(jsonb_build_object('id', st.id, 'statement', st.statement, 'statement_ar', st.statement_ar) order by st.id)
          from detective_statements st where st.suspect_id = sp.id), '[]'::jsonb)) order by sp.name)
      from detective_suspects sp where sp.version_id = v_version), '[]'::jsonb),
    'timeline', coalesce((select jsonb_agg(jsonb_build_object('id', te.id, 'event_key', te.event_key, 'label', te.label, 'label_ar', te.label_ar, 'window_key', te.window_key, 'position', te.position) order by te.position)
      from detective_timeline_events te where te.version_id = v_version and (te.reveal_evidence is null or te.reveal_evidence = any(v_found))), '[]'::jsonb),
    'timeline_hidden', (select count(*) from detective_timeline_events te where te.version_id = v_version and te.reveal_evidence is not null and not (te.reveal_evidence = any(v_found))),
    'board', coalesce((select jsonb_agg(jsonb_build_object('from', b.from_evidence, 'to', b.to_evidence, 'relation', b.relation) order by b.created_at)
      from detective_board_links b where b.session_id = p_session and (b.user_id = auth.uid() or detective_shared(p_session))), '[]'::jsonb),
    'hints_used', coalesce((select jsonb_agg(jsonb_build_object('key', u.hint_key, 'penalty', u.penalty,
        'text', (select hint_text from detective_hints where 'text:' || id = u.hint_key), 'text_ar', (select hint_text_ar from detective_hints where 'text:' || id = u.hint_key)) order by u.created_at)
      from detective_hint_uses u where u.session_id = p_session and u.user_id = auth.uid()), '[]'::jsonb),
    'note', (select body from detective_player_notes where session_id = p_session and user_id = auth.uid() and note_id = p_session),
    'stats', jsonb_build_object('found', coalesce(array_length(v_found, 1), 0),
      'total', (select count(*) from detective_evidence e join detective_scenes sc on sc.id = e.scene_id where sc.version_id = v_version),
      'inspections', (select count(*) from detective_inspections where session_id = p_session and user_id = auth.uid())),
    'progress', (select jsonb_build_object('score', pp.score, 'current_stage_id', v_cur, 'started_at', pp.started_at, 'completed_at', pp.completed_at)
      from detective_player_progress pp where pp.session_id = p_session and pp.user_id = auth.uid()),
    'party', (select jsonb_build_object('id', pa.id, 'code', pa.code, 'mode', pa.mode, 'status', pa.status)
      from detective_party_members m join detective_parties pa on pa.id = m.party_id where m.session_id = p_session and m.user_id = auth.uid() limit 1),
    'server_now', now());
end $$;

revoke all on function public.get_detective_session_payload(uuid) from public, anon;
grant execute on function public.get_detective_session_payload(uuid) to authenticated;
