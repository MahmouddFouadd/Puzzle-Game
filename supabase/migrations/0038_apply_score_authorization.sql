-- 0038: Story Puzzle score writer — restore least privilege and authorise in-function.
--
-- Production state (verified read-only 2026-11-28):
--   apply_score proacl = {postgres=X/postgres, authenticated=X/postgres}, anon=false, PUBLIC=false.
--   No recorded migration ever mentions apply_score, and 0008_game_engine.sql:476 explicitly revokes it,
--   so the grant arrived out-of-band. Any signed-in player could call
--   POST /rest/v1/rpc/apply_score with any team id and any p_points and move a score in either direction.
--
-- Scoring authority traced from the code (do not invent new authorities):
--   * gameplay events (PLACE_*/DISCARD_*/WRONG_ANSWER/RESCUE_COST) are only reachable through
--     decide_card / submit_answer / draw_rescue_card, each of which already calls lock_team_for_action():
--     the caller must be the team captain, the room PLAYING and the team ACTIVE.
--   * ADMIN_ADJUSTMENT is only reachable through adjust_score(), which already requires
--     has_permission('game.control'), a non-empty reason and |delta| <= 1000.
--   Room hosts (is_room_host) have no scoring authority today and none is added here.

revoke all on function public.apply_score(uuid, text, int, uuid, uuid, text) from public, anon, authenticated;

create or replace function public.apply_score(p_team uuid, p_event text, p_points int, p_draw uuid, p_decision uuid, p_reason text default null)
returns int language plpgsql security definer set search_path = public as $$
declare g team_game_states%rowtype; v_room uuid; v_captain uuid; v_admin boolean;
begin
  -- (1) authenticated identity
  if auth.uid() is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;

  -- (2) the target team must exist (previously a bogus id inserted a ledger row with room_id = null)
  select t.room_id, t.captain_user_id into v_room, v_captain from teams t where t.id = p_team;
  if v_room is null then
    raise exception 'team_not_found' using errcode = '22023';
  end if;

  -- (3) permitted scoring authority: staff adjustment OR the team's own captain who is a member
  v_admin := has_permission('game.control');
  if not v_admin then
    if v_captain is distinct from auth.uid()
       or not exists (select 1 from team_members m where m.team_id = p_team and m.user_id = auth.uid()) then
      raise exception 'forbidden' using errcode = '42501';
    end if;
  end if;

  -- (4) sanity on the injected amount (both authorities); every legitimate call site passes a non-zero value
  if p_points is null or p_points = 0 or p_points not between -1000 and 1000 then
    raise exception 'invalid_points' using errcode = '22023';
  end if;

  -- (5) apply exactly as before
  select * into g from team_game_states where team_id = p_team for update;
  if not found then raise exception 'team_not_found'; end if;
  insert into score_ledger (room_id, team_id, event_type, draw_id, decision_id, points, previous_score, new_score, actor, reason)
  values (v_room, p_team, p_event, p_draw, p_decision, p_points, g.score, g.score + p_points, auth.uid(), p_reason);
  update team_game_states set score = g.score + p_points where team_id = p_team;
  perform emit_event(v_room, p_team, 'score_changed', jsonb_build_object('score', g.score + p_points), 'ROOM');
  return g.score + p_points;
end $$;

revoke all on function public.apply_score(uuid, text, int, uuid, uuid, text) from public, anon, authenticated;
