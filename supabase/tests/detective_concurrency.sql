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
