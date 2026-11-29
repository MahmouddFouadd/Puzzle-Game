-- Requires stub_supabase_schemas.sql + migrations 0001-0006 and the published story from lifecycle_and_security.sql
\set ON_ERROR_STOP off
\pset tuples_only on
reset role;
grant all on all tables in schema public to authenticated;
insert into auth.users(id,email) values
 ('00000000-0000-0000-0000-0000000000c1','p1'),('00000000-0000-0000-0000-0000000000c2','p2'),('00000000-0000-0000-0000-0000000000c3','p3'),
 ('00000000-0000-0000-0000-0000000000c4','p4'),('00000000-0000-0000-0000-0000000000c5','p5');
\set story '''11111111-1111-1111-1111-111111111111'''
\echo '=== admin creates rooms'
set role authenticated; set app.uid = '00000000-0000-0000-0000-0000000000a1';
select id as imga from story_images where story_id = :story order by position limit 1 \gset
select id as imgb from story_images where story_id = :story order by position desc limit 1 \gset
select 'too many teams (expect invalid_team_count)', create_room(:story, 3, 2, false, null, false, true);
select 'private w/o pin (expect pin_required)', create_room(:story, 2, 2, true, null, false, true);
select 'bad pin format (expect invalid_pin)', create_room(:story, 2, 2, true, 'ab', false, true);
select create_room(:story, 2, 2, true, '1234', false, true) ->> 'code' as code1 \gset
select create_room(:story, 2, 2, false, null, true, false, array['Admin Team A']) ->> 'code' as code2 \gset
select 'code format ok', :'code1' ~ '^[A-Z]{2}-[A-Z2-9]{6}$' and :'code1' <> :'code2';
select id as room1 from rooms where code = :'code1' \gset
select id as room2 from rooms where code = :'code2' \gset

\echo '=== PIN protection + rate limit'
set app.uid = '00000000-0000-0000-0000-0000000000c1';
select 'preview hides title for pin rooms', room_preview(:'code1');
select 'bad pin 1', join_room(:'code1', '0000', 'Mallory')->>'status';
select 'bad pin 2', join_room(:'code1', '1111', 'Mallory')->>'status';
select 'bad pin 3', join_room(:'code1', '2222', 'Mallory')->>'status';
select 'bad pin 4', join_room(:'code1', '3333', 'Mallory')->>'status';
select 'bad pin 5', join_room(:'code1', '4444', 'Mallory')->>'status';
select 'correct pin after 5 failures (expect too_many_attempts)', join_room(:'code1', '1234', 'Mallory')->>'status';
set app.uid = '00000000-0000-0000-0000-0000000000c5';
select 'no pin given by other user', join_room(:'code1', null, 'X')->>'status';
set app.uid = '00000000-0000-0000-0000-0000000000c2';
select 'p2 joins with pin', join_room(:'code1', '1234', 'Sara')->>'status';
select 'p2 rejoin is idempotent', join_room(:'code1', null, 'Sara')->>'status';
select 'unknown code', join_room('ZZ-AAAAAA', null, 'Sara')->>'status';

\echo '=== snapshot leaks nothing hidden'
select 'snapshot mentions image titles/answers? (expect f)', settings_snapshot::text ~* '(cairo|nile|storage_path|accepted|explanation)' from rooms where id = :'room1';
select 'player cannot read secrets', count(*) from room_secrets;
select 'player cannot read answers', count(*) from accepted_answers;

\echo '=== teams, capacity, captain'
select create_team(:'room1', 'Eagles') as team1 \gset
select 'creator is captain', captain_user_id = '00000000-0000-0000-0000-0000000000c2' from teams where id = :'team1';
select 'second team by same player (expect already_in_team)', create_team(:'room1', 'Dup');
set app.uid = '00000000-0000-0000-0000-0000000000c3';
select 'p3 joins', join_room(:'code1', '1234', 'Omar')->>'status';
select join_team(:'team1');
set app.uid = '00000000-0000-0000-0000-0000000000c4';
select 'p4 joins', join_room(:'code1', '1234', 'Lina')->>'status';
select 'team full (expect team_full)', join_team(:'team1');
select create_team(:'room1', 'Hawks') as team2 \gset
set app.uid = '00000000-0000-0000-0000-0000000000c5';
select 'third team (expect team_limit)', create_team(:'room1', 'Third');
select 'p5 outsider join_team (expect not_in_room)', join_team(:'team1');

\echo '=== atomic image selection, captain only'
set app.uid = '00000000-0000-0000-0000-0000000000c3';
select 'non-captain select (expect captain_only)', select_image(:'team1', :'imga');
select 'non-captain ready (expect captain_only)', set_team_ready(:'team1', true);
set app.uid = '00000000-0000-0000-0000-0000000000c2';
select 'captain selects A', select_image(:'team1', :'imga');
set app.uid = '00000000-0000-0000-0000-0000000000c4';
select 'other team same image (expect image_taken)', select_image(:'team2', :'imga');
select 'ready before image (expect select_image_first)', set_team_ready(:'team2', true);
select 'other team picks B', select_image(:'team2', :'imgb');
select 'ready', set_team_ready(:'team2', true);
select 'room status after one ready', status from rooms where id = :'room1';
set app.uid = '00000000-0000-0000-0000-0000000000c2';
select 'team1 ready', set_team_ready(:'team1', true);
select 'room status READY', status from rooms where id = :'room1';
select 'players see taken images', count(*) from team_image_assignments;
select 'p2 cannot see other room teams', count(*) from teams where room_id = :'room2';

\echo '=== direct writes are denied'
insert into teams(room_id,name) values (:'room1','Hack');
update teams set captain_user_id = '00000000-0000-0000-0000-0000000000c2';
update room_members set status = 'ACTIVE';
delete from team_image_assignments;
insert into game_events(room_id,event_type) values (:'room1','fake');
select 'assignments intact', count(*) from team_image_assignments;
select 'start by player (expect forbidden)', start_game(:'room1', false);

\echo '=== admin start with server countdown'
set app.uid = '00000000-0000-0000-0000-0000000000a1';
select 'start', start_game(:'room1', false);
select 'status', status from rooms where id = :'room1';
select 'too early advance stays COUNTDOWN', advance_room(:'room1');
select pg_sleep(3.2);
select 'advance after countdown', advance_room(:'room1');
select 'unpublish while room active (expect story_in_use)', set_story_status(:story, 'DRAFT');
select 'edit published image directly (expect story_published)', 1 where false;
update story_images set title = 'hack' where story_id = :story;
select 'pause', set_room_status(:'room1', 'pause');
select 'resume', set_room_status(:'room1', 'resume');
select 'remove captain p2 -> captain moves', remove_player(:'room1', '00000000-0000-0000-0000-0000000000c2');
select 'new captain is p3', captain_user_id = '00000000-0000-0000-0000-0000000000c3' from teams where id = :'team1';
set app.uid = '00000000-0000-0000-0000-0000000000c2';
select 'removed player cannot rejoin', join_room(:'code1', '1234', 'Sara')->>'status';
set app.uid = '00000000-0000-0000-0000-0000000000a1';
select 'cancel room1', set_room_status(:'room1', 'cancel');

\echo '=== admin-controlled joining (room2)'
set app.uid = '00000000-0000-0000-0000-0000000000c5';
select 'preview shows title (no pin)', room_preview(:'code2')->>'title';
select 'join -> pending', join_room(:'code2', null, 'Nour')->>'status';
select 'pending cannot create/join team (expect teams_disabled/not_in_room)', join_team((select id from teams where room_id = :'room2' limit 1));
select 'pending cannot see teams', count(*) from teams where room_id = :'room2';
set app.uid = '00000000-0000-0000-0000-0000000000a1';
select 'approve', resolve_member(:'room2', '00000000-0000-0000-0000-0000000000c5', true);
set app.uid = '00000000-0000-0000-0000-0000000000c5';
select 'now joins admin-made team', join_team((select id from teams where room_id = :'room2' limit 1));
select 'players cannot create teams here (expect teams_disabled)', create_team(:'room2', 'Mine');
select 'captain of admin team', captain_user_id = '00000000-0000-0000-0000-0000000000c5' from teams where room_id = :'room2';
reset role;
select 'audit', string_agg(distinct action, ',') from audit_logs where action like 'room.%';
select 'pin_fail events', count(*) from security_events where kind='pin_fail';

\echo '=== rejoin regression: one membership row per (room, user) on the composite key'
-- Regression for join_room's reconnect branch, which used to address the membership by a
-- non-existent "id" column (room_members is keyed by (room_id, user_id)). The joins below
-- reproduce the original failure; the assertions at the end fail the suite if it returns.
reset role;
insert into auth.users(id,email) values
 ('00000000-0000-0000-0000-0000000000c6','p6'),('00000000-0000-0000-0000-0000000000c7','p7'),
 ('00000000-0000-0000-0000-0000000000c8','p8') on conflict do nothing;
set role authenticated; set app.uid = '00000000-0000-0000-0000-0000000000a1';
select create_room(:story, 2, 2, false, null, false, false) ->> 'code' as code5 \gset
select create_room(:story, 2, 2, false, null, true, false) ->> 'code' as code6 \gset
select create_room(:story, 2, 2, true, '4321', false, false) ->> 'code' as code7 \gset
reset role;
create temp table rj (k text primary key, v text);
create temp table rjfirst (room_id uuid, user_id uuid, joined_at timestamptz);
grant all on rj, rjfirst to authenticated;
insert into rj values
  ('room_open', (select id::text from rooms where code = :'code5')),
  ('room_admin', (select id::text from rooms where code = :'code6')),
  ('room_pin', (select id::text from rooms where code = :'code7'));

-- 1-4: a new member joins, rejoins, and only the single existing row changes.
set role authenticated; set app.uid = '00000000-0000-0000-0000-0000000000c6';
insert into rj values ('open_first', join_room(:'code5', null, 'First Name') ->> 'status');
reset role;
insert into rjfirst select room_id, user_id, joined_at from room_members
 where room_id = (select id from rooms where code = :'code5') and user_id = '00000000-0000-0000-0000-0000000000c6';
set role authenticated; set app.uid = '00000000-0000-0000-0000-0000000000c6';
insert into rj values ('open_rejoin', join_room(:'code5', null, 'Second Name') ->> 'status');

-- 7: a pending member rejoins and keeps PENDING.
set app.uid = '00000000-0000-0000-0000-0000000000c7';
insert into rj values ('pending_first', join_room(:'code6', null, 'Pend One') ->> 'status');
insert into rj values ('pending_rejoin', join_room(:'code6', null, 'Pend Two') ->> 'status');

-- 9: another user joins the same room and cannot read or rewrite someone else's membership.
set app.uid = '00000000-0000-0000-0000-0000000000c8';
insert into rj values ('intruder_join', join_room(:'code5', null, 'Intruder') ->> 'status');
-- p7 belongs to the admin room only, so the open room's membership is foreign to it.
set app.uid = '00000000-0000-0000-0000-0000000000c7';
insert into rj values ('foreign_read', (select count(*)::text from room_members where user_id = '00000000-0000-0000-0000-0000000000c6'));
with upd as (update room_members set display_name = 'hacked'
              where user_id = '00000000-0000-0000-0000-0000000000c6' returning 1)
  insert into rj select 'foreign_update_rows', count(*)::text from upd;

-- 8: PIN and rate limiting still behave after the fix (fresh room, fresh users).
set app.uid = '00000000-0000-0000-0000-0000000000c8';
insert into rj values ('pin_bad', join_room(:'code7', '0000', 'Pin User') ->> 'status');
insert into rj values ('pin_ok', join_room(:'code7', '4321', 'Pin User') ->> 'status');
insert into rj values ('pin_rejoin', join_room(:'code7', null, 'Pin User Renamed') ->> 'status');
set app.uid = '00000000-0000-0000-0000-0000000000c7';
insert into rj values ('rl_bad1', join_room(:'code7', '1111', 'Other') ->> 'status');
insert into rj values ('rl_bad2', join_room(:'code7', '2222', 'Other') ->> 'status');
insert into rj values ('rl_bad3', join_room(:'code7', '3333', 'Other') ->> 'status');
insert into rj values ('rl_bad4', join_room(:'code7', '4444', 'Other') ->> 'status');
insert into rj values ('rl_bad5', join_room(:'code7', '5555', 'Other') ->> 'status');
insert into rj values ('rl_blocked', join_room(:'code7', '4321', 'Other') ->> 'status');
reset role;

do $$
declare
  u6 constant uuid := '00000000-0000-0000-0000-0000000000c6';
  u7 constant uuid := '00000000-0000-0000-0000-0000000000c7';
  u8 constant uuid := '00000000-0000-0000-0000-0000000000c8';
  v_open uuid; v_admin uuid; v_pin uuid;
  v_n int; v_name text; v_status text; v_joined timestamptz; v_first timestamptz;
begin
  select v::uuid into v_open from rj where k = 'room_open';
  select v::uuid into v_admin from rj where k = 'room_admin';
  select v::uuid into v_pin from rj where k = 'room_pin';

  if (select v from rj where k='open_first') is distinct from 'joined' then
    raise exception 'FAIL new member join returned %', (select v from rj where k='open_first'); end if;
  raise notice 'ok a new authenticated user joins the room';

  if (select v from rj where k='open_rejoin') is distinct from 'joined' then
    raise exception 'FAIL rejoin of an existing member returned %', (select v from rj where k='open_rejoin'); end if;
  raise notice 'ok the same user joining again reports joined';

  select count(*) into v_n from room_members where room_id = v_open and user_id = u6;
  if v_n <> 1 then raise exception 'FAIL rejoin left % membership rows for (room,user)', v_n; end if;
  raise notice 'ok the existing membership is updated, not duplicated';

  select display_name, status, joined_at into v_name, v_status, v_joined
    from room_members where room_id = v_open and user_id = u6;
  if v_name <> 'Second Name' then raise exception 'FAIL member display_name is % after rejoin', v_name; end if;
  if v_status <> 'ACTIVE' then raise exception 'FAIL member status became % after rejoin', v_status; end if;
  raise notice 'ok the display name is updated on the existing row';

  select joined_at into v_first from rjfirst where room_id = v_open and user_id = u6;
  if v_first is null then raise exception 'FAIL the first join created no membership row'; end if;
  if v_joined <> v_first then raise exception 'FAIL rejoin rewrote joined_at (% -> %)', v_first, v_joined; end if;
  raise notice 'ok room_id/user_id stay the same (composite key intact, no delete+insert)';

  if (select display_name from profiles where id = u6) <> 'Second Name' then
    raise exception 'FAIL profile display_name is % after rejoin', (select display_name from profiles where id = u6); end if;
  raise notice 'ok the profile display name is updated too';

  if (select v from rj where k='pending_first') is distinct from 'pending'
     or (select v from rj where k='pending_rejoin') is distinct from 'pending' then
    raise exception 'FAIL pending join/rejoin returned % / %',
      (select v from rj where k='pending_first'), (select v from rj where k='pending_rejoin'); end if;
  select count(*), max(display_name), max(status) into v_n, v_name, v_status
    from room_members where room_id = v_admin and user_id = u7;
  if v_n <> 1 or v_status <> 'PENDING' or v_name <> 'Pend Two' then
    raise exception 'FAIL pending rejoin: rows=%, status=%, name=%', v_n, v_status, v_name; end if;
  raise notice 'ok pending members keep PENDING and one row on rejoin';

  if (select v from rj where k='intruder_join') is distinct from 'joined' then
    raise exception 'FAIL second user join returned %', (select v from rj where k='intruder_join'); end if;
  select count(*) into v_n from room_members where room_id = v_open;
  if v_n <> 2 then raise exception 'FAIL room has % members after two joins', v_n; end if;
  select display_name into v_name from room_members where room_id = v_open and user_id = u6;
  if v_name <> 'Second Name' then raise exception 'FAIL another user changed a membership to %', v_name; end if;
  raise notice 'ok another user joining leaves the existing membership untouched';

  if (select v from rj where k='foreign_read') is distinct from '0' then
    raise exception 'FAIL a non-member read % foreign membership rows', (select v from rj where k='foreign_read'); end if;
  if (select v from rj where k='foreign_update_rows') is distinct from '0' then
    raise exception 'FAIL a non-member rewrote % foreign membership rows', (select v from rj where k='foreign_update_rows'); end if;
  select display_name into v_name from room_members where room_id = v_open and user_id = u6;
  if v_name <> 'Second Name' then raise exception 'FAIL foreign update landed: %', v_name; end if;
  raise notice 'ok non-members cannot read or modify another membership';

  if (select v from rj where k='pin_bad') is distinct from 'bad_pin'
     or (select v from rj where k='pin_ok') is distinct from 'joined'
     or (select v from rj where k='pin_rejoin') is distinct from 'joined' then
    raise exception 'FAIL pin flow returned % / % / %',
      (select v from rj where k='pin_bad'), (select v from rj where k='pin_ok'), (select v from rj where k='pin_rejoin'); end if;
  select display_name into v_name from room_members where room_id = v_pin and user_id = u8;
  if v_name <> 'Pin User Renamed' then raise exception 'FAIL pin room member name is % after rejoin', v_name; end if;
  raise notice 'ok PIN join, member rejoin and their display name still work';

  if (select count(*) from rj where k like 'rl_bad%' and v = 'bad_pin') <> 5 then
    raise exception 'FAIL rate limit counted % failed pins instead of 5',
      (select count(*) from rj where k like 'rl_bad%' and v = 'bad_pin'); end if;
  if (select v from rj where k='rl_blocked') is distinct from 'too_many_attempts' then
    raise exception 'FAIL rate limit returned % instead of too_many_attempts', (select v from rj where k='rl_blocked'); end if;
  select count(*) into v_n from security_events where user_id = u7 and room_id = v_pin and kind = 'pin_fail';
  if v_n <> 5 then raise exception 'FAIL % pin_fail events recorded instead of 5', v_n; end if;
  raise notice 'ok PIN failure rate limiting still blocks after 5 attempts';

  raise notice 'PASS membership rejoin uses the composite (room_id, user_id) key';
end $$;
