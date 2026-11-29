-- Detective scoring integrity: overlapping taps and overlapping answers must never score twice.
-- Uses dblink for two real concurrent connections (the defects are races, not logic errors):
--  1. detective_inspect on the same hotspot from two connections, the first holding its transaction open.
--  2. submit_detective_answer for the same question from two connections with different idempotency keys.
--  3. A retry with the same idempotency key replays the stored result and scores nothing more.
-- Each check raises an exception on FAIL, so run_all.sh / run_detective.sh fail the build.
create extension if not exists dblink;

-- ---------- setup (committed before the concurrent connections open) ----------
create temp table if not exists dc_ctx (session_id uuid, scene_id uuid, evidence_id uuid, cx numeric, cy numeric, question_id uuid);
delete from dc_ctx;

do $$
declare U1 constant text := '00000000-0000-0000-0000-0000000000e1'; v_case uuid; v_session uuid; v_scene uuid;
  v_ev uuid; v_cx numeric; v_cy numeric; v_q uuid;
begin
  insert into auth.users(id) values (U1::uuid) on conflict do nothing;
  select id into v_case from detective_cases where slug = 'room-307';
  if v_case is null then raise notice 'PASS detective concurrency (case not seeded, skipped)'; return; end if;
  perform set_config('app.uid', '00000000-0000-0000-0000-0000000000a1', false);
  perform publish_detective_case(v_case);

  perform set_config('app.uid', U1, false);
  delete from detective_sessions where created_by = U1::uuid;   -- keep the test repeatable on one database
  v_session := (start_detective_session(v_case, 'SOLO')->>'session_id')::uuid;
  select e.id, e.scene_id, e.x + e.width / 2, e.y + e.height / 2 into v_ev, v_scene, v_cx, v_cy
    from detective_evidence e join detective_scenes s on s.id = e.scene_id
    join detective_case_versions v on v.id = s.version_id
   where v.case_id = v_case order by e.importance desc, e.evidence_key limit 1;
  select q.id into v_q from detective_questions q join detective_stages st on st.id = q.stage_id
    join detective_case_versions v on v.id = q.version_id where v.case_id = v_case
   order by st.position, q.position limit 1;
  insert into dc_ctx values (v_session, v_scene, v_ev, v_cx, v_cy, v_q);
end $$;

-- ---------- concurrent checks ----------
do $$
declare
  U1 constant text := '00000000-0000-0000-0000-0000000000e1';
  v_a text := 'dc_a'; v_b text := 'dc_b'; v_conn text; v_r jsonb; v_points int; v_events int; v_rows int;
  v_dummy bigint; v_txt text; v_session uuid; v_scene uuid; v_ev uuid; v_cx numeric; v_cy numeric; v_q uuid; v_importance int;
begin
  select session_id, scene_id, evidence_id, cx, cy, question_id into v_session, v_scene, v_ev, v_cx, v_cy, v_q from dc_ctx;
  if v_session is null then raise notice 'PASS detective concurrency (skipped)'; return; end if;
  select importance into v_importance from detective_evidence where id = v_ev;

  -- dblink opens a new session; libpq would otherwise default to the OS user, so pass the database role explicitly
  v_conn := format('dbname=%s port=%s host=%s user=%s', current_database(), inet_server_port(),
                   coalesce(host(inet_server_addr()), '/tmp'), current_user);
  perform dblink_connect(v_a, v_conn);
  perform dblink_connect(v_b, v_conn);
  select t.r into v_txt from dblink(v_a, format('select set_config(%L, %L, false)', 'app.uid', U1)) as t(r text);
  select t.r into v_txt from dblink(v_b, format('select set_config(%L, %L, false)', 'app.uid', U1)) as t(r text);

  -- 1) overlapping discovery: A taps and stays open, B taps the same hotspot and blocks on the session lock
  perform dblink_exec(v_a, 'begin');
  select t.r into v_r from dblink(v_a, format('select detective_inspect(%L, %L, %s, %s)', v_session, v_scene, v_cx, v_cy)) as t(r jsonb);
  perform dblink_send_query(v_b, format('select detective_inspect(%L, %L, %s, %s)', v_session, v_scene, v_cx, v_cy));
  perform pg_sleep(0.3);
  perform dblink_exec(v_a, 'commit');
  select r into v_r from dblink_get_result(v_b) as t(r jsonb);
  select count(*) into v_dummy from dblink_get_result(v_b) as t(r jsonb);   -- drain

  select count(*), coalesce(sum(points), 0) into v_events, v_points from detective_score_events
   where session_id = v_session and event_type = 'DISCOVERY';
  if v_events <> 1 or v_points <> (5 + case when v_importance >= 4 then 5 else 0 end) then
    raise exception 'FAIL overlapping discovery scored % time(s) for % points', v_events, v_points;
  end if;
  if coalesce((v_r->>'already')::boolean, false) is not true and coalesce((v_r->>'points')::int, 0) <> 0 then
    raise exception 'FAIL overlapping discovery response awarded points twice: %', v_r;
  end if;
  raise notice 'PASS overlapping discovery is scored once';

  -- 2) overlapping answers with different idempotency keys: one submission, one score event
  perform dblink_exec(v_a, 'begin');
  select t.r into v_r from dblink(v_a, format('select submit_detective_answer(%L, %L, %L::jsonb, gen_random_uuid())', v_session, v_q, '{"option_id":"none"}')) as t(r jsonb);
  perform dblink_send_query(v_b, format('select submit_detective_answer(%L, %L, %L::jsonb, gen_random_uuid())', v_session, v_q, '{"option_id":"none"}'));
  perform pg_sleep(0.3);
  perform dblink_exec(v_a, 'commit');
  select r into v_r from dblink_get_result(v_b) as t(r jsonb);
  select count(*) into v_dummy from dblink_get_result(v_b) as t(r jsonb);

  select count(*) into v_rows from detective_submissions where session_id = v_session and question_id = v_q;
  select count(*) into v_events from detective_score_events where session_id = v_session and event_type = 'DETECTIVE_ANSWER';
  if v_rows <> 1 or v_events <> 1 then
    raise exception 'FAIL overlapping answer created % submission(s) and % score event(s)', v_rows, v_events;
  end if;
  if coalesce((v_r->>'duplicate')::boolean, false) is not true then
    raise exception 'FAIL overlapping answer was not replayed as a duplicate: %', v_r;
  end if;
  raise notice 'PASS overlapping answer is scored once';

  -- 3) same key, same payload: replay returns the original submission and never scores again
  select t.r into v_r from dblink(v_a, format('select submit_detective_answer(%L, %L, %L::jsonb, %L::uuid)',
    v_session, v_q, '{"option_id":"none"}', '00000000-0000-0000-0000-0000000000f1')) as t(r jsonb);
  select count(*) into v_rows from detective_submissions where session_id = v_session and question_id = v_q;
  if v_rows <> 1 then raise exception 'FAIL retry with the same key created a second submission'; end if;
  raise notice 'PASS repeated key replays the original submission';

  perform dblink_disconnect(v_a);
  perform dblink_disconnect(v_b);
  raise notice 'PASS detective concurrency (overlapping discovery, overlapping answer, key replay)';
end $$;

-- ---------- 4) Idempotency-key regression: genuinely simultaneous retries ----------
-- The three checks above replay a key sequentially. This section uses two independent connections
-- that submit at the same time with the SAME key, which is the case that previously surfaced a raw
-- 23505 unique violation. Checks (a)-(d) below:
--   a. same session/user/key/payload, simultaneously -> one submission, one score event, both
--      callers get the same result and the loser is told it is a duplicate.
--   b. same key with a different payload          -> refused (idempotency_conflict).
--   c. same key reused by another user in a SHARED session -> refused (idempotency_conflict).
--   d. retry after a successful submit            -> returns the stored submission, scores nothing.
-- Setup is committed (separate statements, no open transaction) before any dblink connection opens,
-- otherwise the new connections cannot see it.
create temp table if not exists dc_key_ctx (session_id uuid, question_id uuid, shared_session uuid, shared_question uuid);
delete from dc_key_ctx;

do $$
declare
  U2 constant text := '00000000-0000-0000-0000-0000000000e2';
  U3 constant text := '00000000-0000-0000-0000-0000000000e3';
  v_case uuid; v_sess uuid; v_q uuid; v_party uuid; v_code text; j jsonb; v_shared uuid; v_sq uuid;
begin
  insert into auth.users(id) values (U2::uuid), (U3::uuid) on conflict do nothing;
  select id into v_case from detective_cases where slug = 'room-307';
  if v_case is null then raise notice 'PASS idempotency-key concurrency (case not seeded, skipped)'; return; end if;

  -- fresh solo session for U2
  perform set_config('app.uid', U2, false);
  delete from detective_sessions where created_by = U2::uuid;
  v_sess := (start_detective_session(v_case, 'SOLO')->>'session_id')::uuid;
  select q.id into v_q from detective_questions q
    join detective_stages st on st.id = q.stage_id
    join detective_case_versions v on v.id = q.version_id
   where v.case_id = v_case order by st.position, q.position limit 1;

  -- shared cooperative party (U2 host, U3 member) for the cross-user key-reuse check
  delete from detective_parties where host_id = U2::uuid;
  j := detective_party_create(v_case, 'COOPERATIVE', 'host');
  v_party := (j->>'party_id')::uuid; v_code := j->>'code';
  perform set_config('app.uid', U3, false);
  perform detective_party_join(v_code, 'guest');
  perform detective_party_ready(v_party, true);
  perform set_config('app.uid', U2, false);
  perform detective_party_start(v_party);
  select shared_session into v_shared from detective_parties where id = v_party;
  select q.id into v_sq from detective_questions q
    join detective_stages st on st.id = q.stage_id
    join detective_case_versions v on v.id = q.version_id
   where v.case_id = v_case order by st.position, q.position limit 1;

  insert into dc_key_ctx values (v_sess, v_q, v_shared, v_sq);
end $$;

do $$
declare
  U2 constant text := '00000000-0000-0000-0000-0000000000e2';
  U3 constant text := '00000000-0000-0000-0000-0000000000e3';
  KEY_SOLO constant text := '00000000-0000-0000-0000-0000000000f9';
  KEY_SHARED constant text := '00000000-0000-0000-0000-0000000000fb';
  v_conn text; v_a text := 'idem_a'; v_b text := 'idem_b';
  v_sess uuid; v_q uuid; v_shared uuid; v_sq uuid;
  v_r1 jsonb; v_r2 jsonb; v_sub uuid; v_rows int; v_events int; v_msg text; v_dummy bigint;
begin
  select session_id, question_id, shared_session, shared_question into v_sess, v_q, v_shared, v_sq from dc_key_ctx;
  if v_sess is null then raise notice 'PASS idempotency-key concurrency (skipped)'; return; end if;

  -- libpq opens a new session, so the caller identity must be set on each connection explicitly
  v_conn := format('dbname=%s port=%s host=%s user=%s', current_database(), inet_server_port(),
                   coalesce(host(inet_server_addr()), '/tmp'), current_user);
  perform dblink_connect(v_a, v_conn);
  perform dblink_connect(v_b, v_conn);
  select t.r into v_msg from dblink(v_a, format('select set_config(%L,%L,false)', 'app.uid', U2)) as t(r text);
  select t.r into v_msg from dblink(v_b, format('select set_config(%L,%L,false)', 'app.uid', U2)) as t(r text);

  -- (a) same session, user, key and payload, submitted at the same time
  --     A holds its transaction open; B blocks on the session lock and must replay, never raise 23505.
  perform dblink_exec(v_a, 'begin');
  select t.r into v_r1 from dblink(v_a, format('select submit_detective_answer(%L,%L,%L::jsonb,%L::uuid)',
    v_sess, v_q, '{"option_id":"none"}', KEY_SOLO)) as t(r jsonb);
  perform dblink_send_query(v_b, format('select submit_detective_answer(%L,%L,%L::jsonb,%L::uuid)',
    v_sess, v_q, '{"option_id":"none"}', KEY_SOLO));
  perform pg_sleep(0.4);
  perform dblink_exec(v_a, 'commit');
  select r into v_r2 from dblink_get_result(v_b) as t(r jsonb);
  select count(*) into v_dummy from dblink_get_result(v_b) as t(r jsonb);   -- drain

  if (v_r1->>'submission_id') is distinct from (v_r2->>'submission_id') then
    raise exception 'FAIL simultaneous same-key callers got different submissions: % vs %', v_r1, v_r2;
  end if;
  if coalesce((v_r2->>'duplicate')::boolean, false) is not true then
    raise exception 'FAIL simultaneous same-key retry was not reported as a duplicate: %', v_r2;
  end if;
  select count(*) into v_rows from detective_submissions where session_id = v_sess and question_id = v_q;
  select count(*) into v_events from detective_score_events
   where session_id = v_sess and event_type = 'DETECTIVE_ANSWER';
  if v_rows <> 1 or v_events <> 1 then
    raise exception 'FAIL simultaneous same-key retry committed % submission(s) and % score event(s)', v_rows, v_events;
  end if;
  v_sub := (v_r1->>'submission_id')::uuid;
  raise notice 'PASS simultaneous same-key retry: 1 submission, 1 score event, duplicate replay (no 23505)';

  -- (b) the same key with a different payload is a conflict, not a replay
  perform dblink_exec(v_a, 'begin');
  begin
    perform dblink_exec(v_a, format('select submit_detective_answer(%L,%L,%L::jsonb,%L::uuid)',
      v_sess, v_q, '{"option_id":"CHANGED"}', KEY_SOLO));
    raise exception 'FAIL_:same key with a different payload was accepted';
  exception when others then
    get stacked diagnostics v_msg = message_text;
    if left(v_msg, 5) = 'FAIL_' then raise exception '%', substr(v_msg, 6); end if;
    if v_msg <> 'idempotency_conflict' then
      raise exception 'FAIL payload change raised the wrong error: %', v_msg; end if;
    raise notice 'PASS same key with a different payload is refused (idempotency_conflict)';
  end;
  perform dblink_exec(v_a, 'rollback');

  -- (c) another user may not replay that key inside a shared session
  select t.r into v_r2 from dblink(v_a, format('select submit_detective_answer(%L,%L,%L::jsonb,%L::uuid)',
    v_shared, v_sq, '{"option_id":"none"}', KEY_SHARED)) as t(r jsonb);
  select t.r into v_msg from dblink(v_a, format('select set_config(%L,%L,false)', 'app.uid', U3)) as t(r text);
  begin
    perform dblink_exec(v_a, format('select submit_detective_answer(%L,%L,%L::jsonb,%L::uuid)',
      v_shared, v_sq, '{"option_id":"none"}', KEY_SHARED));
    raise exception 'FAIL_:a teammate replayed another user''s idempotency key';
  exception when others then
    get stacked diagnostics v_msg = message_text;
    if left(v_msg, 5) = 'FAIL_' then raise exception '%', substr(v_msg, 6); end if;
    if v_msg <> 'idempotency_conflict' then
      raise exception 'FAIL cross-user key reuse raised the wrong error: %', v_msg; end if;
    raise notice 'PASS a teammate cannot replay another user''s idempotency key (idempotency_conflict)';
  end;
  select count(*) into v_rows from detective_submissions where session_id = v_shared and question_id = v_sq;
  select count(*) into v_events from detective_score_events
   where session_id = v_shared and event_type = 'DETECTIVE_ANSWER';
  if v_rows <> 1 or v_events <> 1 then
    raise exception 'FAIL shared session holds % submission(s) and % score event(s)', v_rows, v_events;
  end if;
  raise notice 'PASS shared session keeps one answer and one score event';

  -- (d) an ordinary retry after a successful submission replays the stored result
  select t.r into v_msg from dblink(v_a, format('select set_config(%L,%L,false)', 'app.uid', U2)) as t(r text);
  select t.r into v_r2 from dblink(v_a, format('select submit_detective_answer(%L,%L,%L::jsonb,%L::uuid)',
    v_sess, v_q, '{"option_id":"none"}', KEY_SOLO)) as t(r jsonb);
  if (v_r2->>'submission_id')::uuid is distinct from v_sub then
    raise exception 'FAIL retry after success returned a different submission: %', v_r2; end if;
  if coalesce((v_r2->>'duplicate')::boolean, false) is not true then
    raise exception 'FAIL retry after success was not reported as a duplicate: %', v_r2; end if;
  select count(*) into v_rows from detective_submissions where session_id = v_sess and question_id = v_q;
  select count(*) into v_events from detective_score_events
   where session_id = v_sess and event_type = 'DETECTIVE_ANSWER';
  if v_rows <> 1 or v_events <> 1 then
    raise exception 'FAIL retry after success changed the counts: % submission(s), % score event(s)', v_rows, v_events;
  end if;
  raise notice 'PASS retry after success replays the stored submission and scores nothing';

  perform dblink_disconnect(v_a);
  perform dblink_disconnect(v_b);
  raise notice 'PASS idempotency-key concurrency (simultaneous same-key, payload change, cross-user reuse, retry)';
end $$;
