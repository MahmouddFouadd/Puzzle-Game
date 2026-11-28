# PHASE 0.2 — `apply_score` Security Remediation Plan

**Project:** `Puzzle-Game` — Supabase project ref `zrbvgtqspekxrnnzegwh` (PostgreSQL 17.12.0.000, `eu-west-1`, `ACTIVE_HEALTHY`)
**Date:** 2026-11-28
**Repository HEAD:** `2a37726` (branch `freebuff/6d6e50c4b44bec44416cd770`)
**Mode:** planning + read-only verification only. **No production change, no migration, no deploy, no file modified.**

---

## 0. Method and read-only guarantee

Every production fact below was obtained with the connected Supabase tool
`SUPABASE_RUN_READ_ONLY_QUERY`, which executes as `supabase_read_only_user` and rejects non-`SELECT`
statements. No `INSERT/UPDATE/DELETE/TRUNCATE/ALTER/CREATE/DROP/GRANT/REVOKE` was issued, no migration
was applied, and no credential, JWT or connection string was read, stored or printed.

Classification used throughout: **PASS / FAIL / WARNING / NOT VERIFIED**, with the exact SQL and the
actual returned value. Anything not directly observed is labelled "assumption".

---

## 1. What production actually is (verified)

### 1.1 Function identity, security mode and privileges

```sql
select p.oid::regprocedure::text as fn, p.prosecdef,
       coalesce(array_to_string(p.proacl,' | '),'(null=default)') as proacl,
       has_function_privilege('authenticated',p.oid,'EXECUTE') as auth_exec,
       has_function_privilege('anon',p.oid,'EXECUTE') as anon_exec,
       exists (select 1 from aclexplode(coalesce(p.proacl, acldefault('f',p.proowner))) a
               where a.grantee = 0 and a.privilege_type = 'EXECUTE') as public_exec
from pg_proc p join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public' and p.proname = 'apply_score';
```

**Actual (1 row):**

| fn | prosecdef | proacl | auth_exec | anon_exec | public_exec |
| --- | --- | --- | --- | --- | --- |
| `apply_score(uuid,text,integer,uuid,uuid,text)` | `true` | `postgres=X/postgres \| authenticated=X/postgres` | **true** | false | **false** |

Two independent facts, both important:

1. `authenticated` **does** hold `EXECUTE`. The Phase 0.1 finding is confirmed at the ACL level, not just
   through `has_function_privilege`.
2. The grant is **explicit** and `PUBLIC` is **not** granted. This matters for remediation: `REVOKE … FROM
   authenticated` is sufficient and there is no `PUBLIC` grant to chase.

### 1.2 The privilege did not come from any recorded migration

```sql
select version, name from supabase_migrations.schema_migrations
where array_to_string(statements, E'\n') ilike '%apply_score%'
   or array_to_string(statements, E'\n') ilike '%on all functions%'
order by version;
```

**Actual: 0 rows.** No recorded migration — of the 31 rows in `supabase_migrations`, whose `statements`
column retains the SQL for 29 of them — ever mentions `apply_score` or a schema-wide function grant.

Repository evidence agrees: `0008_game_engine.sql:476-477` explicitly **revokes** this function from
`public, anon, authenticated`. Yet production shows `authenticated=X/postgres`.

**Conclusion (confirmed):** the effective ACL in production was produced by SQL that exists in neither the
repository nor the recorded migration history — a blanket "grant execute on all functions" style operation
run out of band. This is the same provenance gap as `PHASE0_1` finding P1-02/P1-03 and is treated in
`PHASE0_2_MIGRATION_RECONCILIATION.md`.

> **Consequence for the fix:** a remediation migration must both (a) revoke the privilege and (b) add an
> in-function authorization predicate, because a future blanket grant would silently undo (a) alone.

### 1.3 The deployed body — verbatim

```sql
select pg_get_functiondef(p.oid) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
where n.nspname='public' and p.proname='apply_score';
```

```sql
CREATE OR REPLACE FUNCTION public.apply_score(p_team uuid, p_event text, p_points integer, p_draw uuid, p_decision uuid, p_reason text DEFAULT NULL::text)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare g team_game_states%rowtype; v_room uuid;
begin
  select * into g from team_game_states where team_id = p_team for update;
  select room_id into v_room from teams where id = p_team;
  insert into score_ledger (room_id, team_id, event_type, draw_id, decision_id, points, previous_score, new_score, actor, reason)
  values (v_room, p_team, p_event, p_draw, p_decision, p_points, g.score, g.score + p_points, auth.uid(), p_reason);
  update team_game_states set score = g.score + p_points where team_id = p_team;
  perform emit_event(v_room, p_team, 'score_changed', jsonb_build_object('score', g.score + p_points), 'ROOM');
  return g.score + p_points;
end $function$
```

Production body length `924` characters. It is **byte-equivalent in behaviour** to repository
`0008_game_engine.sql:78`: there is no `auth.uid() is null` check, no `has_permission`, no `is_team_member`,
no `is_room_member`, no captain check, no bound on `p_points`, and no validation of `p_event`.
`auth.uid()` is used only to *stamp* `score_ledger.actor` — never to *authorize*.

**PASS** — repository and production behaviour match for this function (unlike the two Detective
functions analysed in `PHASE0_2_DETECTIVE_SCORING_DEPLOYMENT_PLAN.md` §1).

---

## 2. Callers and dependencies (verified in production, not only in the repository)

```sql
select p.oid::regprocedure::text as caller, p.prosecdef,
       has_function_privilege('authenticated',p.oid,'EXECUTE') as auth_exec,
       length(pg_get_functiondef(p.oid)) as def_len
from pg_proc p join pg_namespace n on n.oid = p.pronamespace
where n.nspname='public' and p.prokind='f'
  and pg_get_functiondef(p.oid) ilike '%apply_score%'
order by 1;
```

**Actual (5 rows — `apply_score` itself plus 4 callers):**

| Caller | SECDEF | `authenticated` EXECUTE | Call site | Authorization at the call site |
| --- | --- | --- | --- | --- |
| `apply_score(uuid,text,integer,uuid,uuid,text)` | true | **true** | — | **none** ← the defect |
| `adjust_score(uuid,integer,text)` | true | true | `0008:441` (`ADMIN_ADJUSTMENT`) | `has_permission('game.control')`, `reason_required`, `-1000 ≤ delta ≤ 1000`, `team_not_found` |
| `decide_card(uuid,text,uuid)` | true | true | `0008:316` (`PLACE_CORRECT`/`PLACE_WRONG`/`DISCARD_CORRECT`/`DISCARD_WRONG`) | `idem_start` → `lock_team_for_action` = **captain only**, room `PLAYING`, team `ACTIVE` |
| `draw_rescue_card(uuid,uuid)` | true | true | `0008:227` (`RESCUE_COST`) | `lock_team_for_action` = captain only |
| `submit_answer(uuid,text,uuid,uuid)` | true | true | `0008:275` (`WRONG_ANSWER`) | `lock_team_for_action` = captain only |

No other function, view, trigger or policy in `public` references `apply_score` (the query above is
exhaustive for `prokind='f'`; a definition scan for triggers was also negative in Phase 0.1).
`score_ledger` has no triggers.

### 2.1 Which module owns it

`apply_score` writes `score_ledger` and `team_game_states(score)` — tables belonging to the **Story Puzzle
room/team engine** (`teams`, `team_game_states`, `score_ledger`, `card_draws`, `game_events`).

| Module | Depends on `apply_score`? | Evidence |
| --- | --- | --- |
| **Story Puzzle (rooms/teams engine)** | **Yes — sole write path for team scores** | 4 callers above; `score_ledger`/`team_game_states` are its tables |
| **Detective Mode** | **No** | Detective scoring is `detective_add_score` → `detective_player_progress`/`detective_score_events`; `detective_add_score` has `auth_exec = false` (Phase 0.1 §4.2). No Detective function references `apply_score`. |
| **Bakasa** | **No** | `bakasa_*` tables and RPCs keep their own state; no Bakasa function appears in the caller list |
| **Admin console** | Indirectly, through `adjust_score` | `src/game/api.ts:20` `adjustScore()` |
| **Story content studio / AI import** | No | none of `create_ai_story_draft`, `import_content_story`, `save_question` reference scores |

### 2.2 Does any legitimate client workflow depend on *direct* execution?

**No — verified, not assumed.**

* Repository-wide search for `apply_score` in `src/`, `scripts/`, `android/`: **zero** hits. The only
  score-related client call is `adjustScore()` → `adjust_score` (`src/game/api.ts:20`).
* `src/game/api.ts` calls exactly: `draw_card`, `draw_rescue_card`, `submit_answer`, `decide_card`,
  `get_team_state`, `get_leaderboard`, `heartbeat`, `set_team_state`, `adjust_score`. None is
  `apply_score`.
* Every legitimate scoring action is already reached through a captain-guarded or permission-guarded RPC,
  which calls `apply_score` *inside* the database as the function owner.

**Therefore: revoking `EXECUTE` from `authenticated` breaks no client, no RPC and no admin flow.** This is
the decisive fact for the remediation choice in §5.

---

## 3. Exploitability (can a signed-in user move another team's score?)

### 3.1 Through `apply_score` — **yes**

PostgREST exposes every function that the caller's role may execute, at
`POST /rest/v1/rpc/<name>`. With `auth_exec = true` and no predicate, an ordinary signed-in player can
call:

```http
POST /rest/v1/rpc/apply_score
Authorization: Bearer <any valid user JWT>
Content-Type: application/json

{ "p_team": "<any team uuid>", "p_event": "PLACE_CORRECT", "p_points": 100000,
  "p_draw": null, "p_decision": null, "p_reason": "x" }
```

Effects, all of them real:

| Property | Result | Why |
| --- | --- | --- |
| Target arbitrary team | **yes** | `p_team` is caller-supplied; no membership test |
| Cross-room | **yes** | a team id from any room is accepted; `v_room` is derived from the team |
| Cross-user / other players' teams | **yes** | same |
| Direction | **both** | `p_points` is a signed `integer`; negative values subtract |
| Magnitude | **unbounded** | no clamp anywhere; `integer` overflow raises, but `2^31-1` is accepted |
| Works during `WAITING`/`FINISHED`/`PAUSED` rooms | **yes** | no room-status check (unlike `lock_team_for_action`) |
| Works for an `ABANDONED`/`DISQUALIFIED` team | **yes** | no team-state check |
| Leaves a forged ledger line | **yes, with a true `actor`** | `score_ledger.actor = auth.uid()` — the audit trail is *not* falsified, which is the only mitigating factor |
| Broadcasts to the room | **yes** | `emit_event(..., 'score_changed', ..., 'ROOM')` pushes the new score to every reconnecting client |
| Requires knowing the team id | **yes** — the minimum barrier | team ids are readable by room members (`teams_room_read` = `is_room_member(room_id)`), so a participant of any room can read every team id in it |

### 3.2 Through direct table DML — **no**

Checked because fixing `apply_score` alone would be pointless if the tables were also writable.

```sql
select t.tablename, has_table_privilege('authenticated','public.'||t.tablename,'UPDATE') as a_upd,
       has_table_privilege('authenticated','public.'||t.tablename,'INSERT') as a_ins,
       has_table_privilege('anon','public.'||t.tablename,'UPDATE') as n_upd,
       (select count(*) from pg_policies p where p.schemaname='public' and p.tablename=t.tablename) as policies
from pg_tables t where t.schemaname='public' and t.tablename in ('team_game_states','score_ledger','teams');
```

**Actual:** `team_game_states` `a_upd=true`, `a_ins=true`, `policies=1`; `score_ledger` `a_ins=true`,
`policies=1`; `teams` `a_upd=true`, `policies=2`. The single policy on `team_game_states` and on
`score_ledger` is **SELECT only** (`tgs_read`, `ledger_read`), so under RLS every `INSERT`/`UPDATE` from
`authenticated` is denied by default-deny. `teams`' second policy is `teams_staff` (`ALL`,
`has_permission('room.manage')`), which does not touch scores.

**PASS** — no direct score-write path; `apply_score` is the only live score-modification vector, which is
exactly why it matters.

### 3.3 Blast radius

Scores drive the in-room leaderboard (`get_leaderboard`) and `team_game_states.rank`. Rank itself is
assigned from `completed_at`, not from score, so a forged score cannot steal a podium place — it corrupts
the displayed standings and the `score_ledger` history. **No Detective, Bakasa, XP, or cross-project data is
touched.** Severity stays **Critical** for the Story Puzzle mode's integrity (a player can make any team win
or lose), not for confidentiality or for other modes.

---

## 4. Existing business rules — traced before designing

The instruction "do not assume all score changes must be captain-only" is satisfied by reading the code
that surrounds the function, per score event type:

**Points are produced by exactly 7 event types, and only 2 authority classes issue them:**

| Event type | Issued by | Authority required by the issuing RPC | Bound on magnitude |
| --- | --- | --- | --- |
| `PLACE_CORRECT`, `PLACE_WRONG`, `DISCARD_CORRECT`, `DISCARD_WRONG` | `decide_card` | `lock_team_for_action`: `teams.captain_user_id = auth.uid()`, room `PLAYING`, team `ACTIVE` | value from `rooms.settings_snapshot` |
| `WRONG_ANSWER` | `submit_answer` | same captain guard | from room settings |
| `RESCUE_COST` | `draw_rescue_card` | same captain guard | from room settings |
| `ADMIN_ADJUSTMENT` | `adjust_score` | `has_permission('game.control')` + non-empty reason + `|delta| ≤ 1000` | ±1000 |

Verified from the deployed bodies of `adjust_score`, `decide_card`, `draw_rescue_card`, `submit_answer`
(§2 table) and from `lock_team_for_action` (`0008:60-76`).

**Authorities that do *not* exist today, and must not be invented:**

* **Room host.** `is_room_host(r)` = `rooms.player_hosted AND rooms.created_by = auth.uid()` exists, but no
  scoring RPC consults it. Hosts can create rooms and set the story; they cannot adjust scores. Keeping that
  unchanged is the correct choice — granting hosts score authority would be a new business rule, not a fix.
* **Team member (non-captain).** `get_team_state` accepts `is_team_member OR game.control` for *reading*;
  no write path accepts mere membership.
* **`room.manage` staff.** Can change team state (`teams_staff`) but not scores; `set_team_state` is the
  sanctioned tool for that, and it deliberately forbids `COMPLETED`.

So the complete scoring-authority model is: **team captain (gameplay events) ∪ `game.control` (admin
adjustment)**. Nothing else.

---

## 5. Secure authorization model (design)

Three layers, independently sufficient at the API boundary, all cheap:

### Layer 1 — make the function internal again (primary control)

```sql
revoke all on function public.apply_score(uuid,text,int,uuid,uuid,text) from public, anon, authenticated;
```

* Removes the PostgREST route entirely (`/rest/v1/rpc/apply_score` → 404/401 for `authenticated`).
* Cannot break the 4 callers: they are `SECURITY DEFINER` and owned by `postgres`, and the owner keeps
  `EXECUTE` implicitly. `postgres` retains it in the ACL above.
* Restores the intent already written in `0008_game_engine.sql:476`.
* **Idempotent and reversible** (one `grant` restores the old state).

### Layer 2 — in-function authorization predicate (defence in depth)

Layer 1 alone is undone by the next blanket grant (which is demonstrably how this regression appeared).
The body must refuse on its own:

```sql
create or replace function public.apply_score(
  p_team uuid, p_event text, p_points int, p_draw uuid, p_decision uuid, p_reason text default null
) returns int
language plpgsql security definer set search_path = public as $$
declare g team_game_states%rowtype; v_room uuid; v_captain uuid; v_admin boolean;
begin
  -- (1) authenticated identity
  if auth.uid() is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;

  -- (2) resolve the target team exactly once; it must exist
  select t.room_id, t.captain_user_id into v_room, v_captain
  from teams t where t.id = p_team;
  if v_room is null then
    raise exception 'team_not_found' using errcode = '22023';
  end if;

  -- (3) permitted scoring authority: staff adjustment OR the team's own captain
  v_admin := has_permission('game.control');
  if not v_admin then
    if v_captain is distinct from auth.uid() then
      raise exception 'forbidden' using errcode = '42501';
    end if;
    if not exists (select 1 from team_members m
                   where m.team_id = p_team and m.user_id = auth.uid()) then
      raise exception 'forbidden' using errcode = '42501';
    end if;
  end if;

  -- (4) sanity on the injected amount (both authorities)
  if p_points is null or p_points = 0 or p_points not between -1000 and 1000 then
    raise exception 'invalid_points' using errcode = '22023';
  end if;

  -- (5) apply exactly as before
  select * into g from team_game_states where team_id = p_team for update;
  if not found then raise exception 'team_not_found'; end if;
  insert into score_ledger (room_id, team_id, event_type, draw_id, decision_id, points,
                            previous_score, new_score, actor, reason)
  values (v_room, p_team, p_event, p_draw, p_decision, p_points, g.score, g.score + p_points,
          auth.uid(), p_reason);
  update team_game_states set score = g.score + p_points where team_id = p_team;
  perform emit_event(v_room, p_team, 'score_changed',
                     jsonb_build_object('score', g.score + p_points), 'ROOM');
  return g.score + p_points;
end $$;
```

Design notes, each answering a specific failure mode:

| Check | What it stops | Why it does not break existing flows |
| --- | --- | --- |
| `auth.uid() is null` | `anon`-role or service contexts scoring on behalf of nobody | every legitimate call arrives with a user JWT; `service_role` calls carry `sub` too — if a future server job has no `sub`, it must use `adjust_score` semantics explicitly, which is the intended path |
| team must exist | "create a ledger row for a nonexistent team" (currently inserts with `room_id = null`) | both real callers pass a real team |
| `has_permission('game.control')` | non-members scoring arbitrary teams | `adjust_score` already requires exactly this |
| `captain_user_id = auth.uid()` + `team_members` row | **cross-team and cross-room forgery**, the actual exploit | `lock_team_for_action` already refuses non-captains for all 3 gameplay callers, so this is a no-op for them |
| `p_points` bounded, non-zero | ±2 000 000 000 injections; also stops a settings value of `0` creating dead ledger rows | room settings produce small values; `adjust_score` already rejects `0` and `>1000` |

**Explicitly not done:** requiring `is_room_member` in addition — a captain is by definition a team member,
so the extra predicate adds nothing; and requiring room status `PLAYING` here would forbid the
`ADMIN_ADJUSTMENT` correction of a finished room, which is a real support workflow.

**Explicitly not done (offered as option):** an `p_event` allow-list of the 7 known values. It would stop
forged event labels in the ledger, but it makes every future event type a migration. Recommended as a
*follow-up*, not as part of this fix, to keep the change reversible and single-purpose.

### Layer 3 — regression detector (recommended, non-blocking)

A read-only assertion that can be run after any future grant change:

```sql
select has_function_privilege('authenticated','public.apply_score(uuid,text,int,uuid,uuid,text)','EXECUTE') as must_be_false;
```

Expected `false`. Add it to the project's existing SQL test harness
(`supabase/tests/run_detective.sh`) as a permanent invariant, next to the existing
`detective_add_score` assertion.

### 5.1 Alternative considered and rejected

| Option | Verdict |
| --- | --- |
| Leave the grant, rely on Layer 2 only | **Rejected.** It keeps a public scoring endpoint; any bug in the predicate becomes a Critical again, and PostgREST exposes discovery of the route. |
| Add `security definer` wrapper `award_points` and keep `apply_score` internal | Unnecessary indirection; `apply_score` is already internal by design in `0008`. |
| Move scoring into `adjust_score` only and delete gameplay events | **Rejected.** Breaks the whole Story Puzzle scoring model. |
| Trigger on `score_ledger` instead of a function | Would make every internal call site need the authority check repeated; triggers cannot see the calling RPC's intent reliably. |

---

## 6. Candidate change (prepared, **not** applied, **not** committed)

Suggested as `0035_apply_score_authorization.sql` once approved — content only, no file created:

```sql
-- 0035: restore least privilege on the Story Puzzle score writer and authorise it in-function.
begin;

revoke all on function public.apply_score(uuid,text,int,uuid,uuid,text) from public, anon, authenticated;

-- (body from §5 Layer 2, verbatim)

commit;
```

Grant matrix after the change:

| Role | `apply_score` EXECUTE |
| --- | --- |
| `postgres` (owner, and every `SECURITY DEFINER` caller) | yes |
| `service_role` | no (must use `adjust_score`, which is permission-gated) |
| `authenticated` | **no** |
| `anon` | no |
| `PUBLIC` | no |

Rollback: `grant execute on function public.apply_score(uuid,text,int,uuid,uuid,text) to authenticated;`
plus restoring the previous body from §1.3 (verbatim, captured above) — a one-statement revert with no data
change, since no table is touched.

---

## 7. Local test plan (to be executed before any deploy)

Against a disposable PostgreSQL built from `0001`→`0034` with `auth.uid()` stubbed through a
`request.jwt.claims` GUC (the Phase 0 harness approach):

| # | Actor | Call | Expected |
| --- | --- | --- | --- |
| 1 | member of team A (non-captain) | `apply_score(A, 'PLACE_CORRECT', 50, …)` | `42501 forbidden`, **no** ledger row, score unchanged |
| 2 | member of team B | `apply_score(A, …)` | `42501 forbidden` (cross-team) |
| 3 | captain of team A | same | succeeds, exactly one ledger row, `actor = captain` |
| 4 | `game.control` staff, not a member | same | succeeds (`ADMIN_ADJUSTMENT` path preserved) |
| 5 | captain of team A | `p_points = 5000` | `22023 invalid_points` |
| 6 | captain of team A | `p_points = 0` | `22023 invalid_points` |
| 7 | any authenticated user | `draw_rescue_card`/`submit_answer`/`decide_card` end-to-end | unchanged scoring (regression gate) |
| 8 | staff | `adjust_score(team, -10, 'reason')` | unchanged, one `ADMIN_ADJUSTMENT` line |
| 9 | `authenticated` | `has_function_privilege(...,'EXECUTE')` | `false` |
| 10 | concurrent: 2 captains of different teams | 2 calls in parallel | both succeed, no deadlock (lock order: `teams` read → `team_game_states` row lock, single lock per call) |

Ten tests, no production writes: the harness is rebuilt from repository migrations in a scratch cluster.

---

## 8. Findings register

| ID | Finding | Expected | Actual | Class | Severity |
| --- | --- | --- | --- | --- | --- |
| P2-01 | `apply_score` executable by `authenticated` | internal only | `auth_exec = true` (explicit grant, no `PUBLIC`) | **FAIL** | **Critical** |
| P2-02 | Grant provenance | derivable from a migration | no recorded migration mentions `apply_score`; `0008` revokes it | **FAIL** | High |
| P2-03 | In-function authorization | identity + authority | no `auth.uid()` guard, no membership/permission check | **FAIL** | Critical |
| P2-04 | Amount validation | bounded | `p_points` unvalidated, ±2^31 | **FAIL** | High |
| P2-05 | Target validation | team must exist / be in a room | nonexistent team accepted (`room_id = null`, `g` null → score `null`) | **FAIL** | Medium |
| P2-06 | Direct table write of scores | impossible | RLS default-deny on `team_game_states`/`score_ledger` writes | **PASS** | — |
| P2-07 | Client dependence on direct execution | none | 0 hits in `src/`, `scripts/`, `android/`; only `adjust_score` is called | **PASS** | — |
| P2-08 | Detective Mode exposure | none | Detective scoring isolated (`detective_add_score`, `auth_exec=false`) | **PASS** | — |
| P2-09 | Bakasa exposure | none | no Bakasa function calls `apply_score` | **PASS** | — |
| P2-10 | Repository ↔ production body parity | identical | 924-char body matches `0008` behaviour | **PASS** | — |
| P2-11 | Existing admin workflow preserved by the fix | yes | `game.control` branch keeps `adjust_score` intact | **PASS** (design) | — |
| P2-12 | `service_role` scoring path | none needed | no client path uses `service_role` for scoring | **NOT VERIFIED** | Low |
| P2-13 | Live exploitation in production | — | no writes or probes issued, by design | **NOT VERIFIED** | — |

**Totals: 6 PASS · 5 FAIL · 0 WARNING · 2 NOT VERIFIED.**

---

## 9. Recommended sequencing

1. Approve Layer 1 + Layer 2 together (one migration, one transaction, one revert).
2. Run the 10-test local harness; require tests 1, 2, 5, 6 and 9 to fail before the change and pass after.
3. Deploy as part of the same approved window as `0034`-rebase (see
   `PHASE0_2_DETECTIVE_SCORING_DEPLOYMENT_PLAN.md`) — but as a **separate** migration, so it can be reverted
   without touching Detective scoring.
4. Re-run the Layer-3 invariant after every subsequent migration.
5. Separate, later decision (not in this plan): the other 34 non-Detective `SECURITY DEFINER` RPCs with no
   identity predicate, of which `emit_event` is the most direct event-forgery surface.

**Nothing in this document has been applied. Awaiting explicit approval.**
