# PHASE 0.2 — Detective Scoring Integrity & Deployment Plan

**Project:** `Puzzle-Game` — Supabase ref `zrbvgtqspekxrnnzegwh` (PostgreSQL 17.12.0.000)
**Date:** 2026-11-28 · **HEAD:** `2a37726` · **Mode:** review + local test design. Nothing deployed, nothing applied.

**Inputs:** `supabase/migrations/0034_detective_scoring_integrity.sql` (unapplied), the **verbatim production
bodies** recovered read-only with `pg_get_functiondef`, and the recovered hotfix migrations
(`supabase_migrations.schema_migrations.statements`, see `PHASE0_2_MIGRATION_RECONCILIATION.md` §3).

---

## 0. Verdict first

| Question | Answer |
| --- | --- |
| Is `0034` live in production? | **No** — `detective_lock_session` does not exist (0 rows) |
| Does `0034` fix the reproduced scoring races? | **Yes** — see §2.1–2.4, 2.6 |
| Is `0034` safe to deploy as written? | **No** — it would delete two production hotfixes (§2.9) |
| Does it introduce any *new* failure mode? | **Yes, one** — `detective_finish` can now raise `progress_not_found` where production silently succeeds (§2.5) |
| Required action | **Rebase `0034` onto the production bodies, then deploy** (§3) |

---

## 1. Deployed vs repository, function by function

Captured with `pg_get_functiondef` (read-only). "Repo" = the latest repository definition before `0034`.

| Function | Production | Repo source | Diff |
| --- | --- | --- | --- |
| `detective_inspect` | hotfix `20261128093800`, `def_len 4862` | `0021` | **Production is ahead** (stage guard, per-evidence points, null guard, `warm:false`) |
| `detective_use_hint` | hotfix `20261128093917`, `def_len 3546` | `0029` | **Production is ahead** (area-hint `requires_stage_key`) |
| `discover_detective_evidence` | hotfix `20261128093800` | `0012` | **Production is ahead** (`evidence_not_inspected`, stage/evidence locks) |
| `submit_detective_answer` | `def_len 3211`, no lock, key pre-check by `idempotency_key` | `0013`/`0021` | equal |
| `detective_use_hint` (limits) | `def_len 3546` | `0029` | equal apart from the stage filter |
| `detective_submit_verdict` | `def_len 1831`, no lock | `0029`/`0030` | equal |
| `detective_finish` | `def_len 3035`, no session lock, bonus read **unlocked** | `0030` | equal |
| `detective_add_score` | `def_len 808`, `select … for update`, raises `progress_not_found` | `0012` | equal |

No Detective function is executable by `anon`; `detective_add_score`, `detective_require_playing`,
`detective_found_ids`, `detective_shared`, `detective_is_captain`, `detective_grade_verdict` are **not**
executable by `authenticated` (Phase 0.1 §4.2, re-confirmed for `detective_add_score`).

---

## 2. `0034` reviewed item by item

### 2.1 Session locking — **PASS**

Helper (`0034:19-24`):

```sql
create or replace function public.detective_lock_session(p_session uuid) returns void
language plpgsql security definer set search_path = public as $$
begin perform 1 from detective_sessions where id = p_session for update; end $$;
revoke all on function public.detective_lock_session(uuid) from public, anon, authenticated;
```

* Correctly `SECURITY DEFINER` + pinned `search_path`.
* Correctly **not** client-callable (`revoke … from public, anon, authenticated` twice, `0034:24` and
  `0034:230` — the duplicate is harmless).
* `perform 1 … for update` is enough to take the row lock; a missing row takes no lock, but every call site
  runs `detective_require_playing(p_session)` first, which raises `session_forbidden`/`session_not_playing`
  before the lock is needed. No TOCTOU remains: `detective_require_playing` is `STABLE` and re-read inside
  the same transaction sees the locked row.
* Lock order is consistent everywhere: **session → progress → verdict**. No inverse order exists in the
  file, so no deadlock cycle (§5).

### 2.2 Discovery idempotency — **PASS**

`0034:60-66` inserts `… on conflict do nothing returning id into v_disc; if v_disc is null then return
{already:true} end if;` and only then calls `detective_add_score`.

* Production already has `UNIQUE (session_id, evidence_id, discovered_by)`
  (`detective_discoveries_session_id_evidence_id_discovered_by_key`) — verified — so the `on conflict` is a
  real gate, not a no-op.
* The pre-fix defect was *scoring after a swallowed conflict*; capturing `returning id` fixes it **even
  without the lock**. The lock additionally prevents two taps from both running the inspection insert and
  both computing `v_found`.
* Reproduction baseline (Phase 0): 2 taps → 1 discovery row, **2 events, +20**. After `0034`: 10 taps →
  1 event, +10. **PASS.**

### 2.3 Answer submission idempotency — **PASS (with one caveat)**

`0034:73-131` order of operations: null-key check → `detective_require_playing` → **session lock** →
replay by `idempotency_key` (with payload/owner consistency checks raising `idempotency_conflict`) →
first-submission check → `stage_locked` → evaluate → insert → `detective_add_score`.

* Same key, same payload → `{duplicate:true, submission_id:<original>}` including `score` read fresh from
  `detective_player_progress`. **PASS.**
* Same key, different session/question/user/payload → `idempotency_conflict`. **PASS.**
* Different keys, concurrent → the session lock serialises them; the second call's
  `select … from detective_submissions where session_id=… and question_id=… and (submitted_by=… or
  detective_shared(…))` now sees the first row and returns `{duplicate:true}`. **PASS.**
* **Caveat (behaviour change):** a retry *after* `detective_finish` now raises `already_completed` from
  `detective_require_playing` **before** the idempotent replay branch is reached — in both the current and
  the fixed version. The client (`src/detective/api.ts:164`) generates a fresh `crypto.randomUUID()` per
  attempt, so a post-finish retry cannot replay anyway. Classify **WARNING (Low)**, unchanged by `0034`.

### 2.4 Hint cooldown and `max_hints` — **PASS**

`0034:139` takes the session lock **before** `select count(*), max(created_at) into v_used, v_last from
detective_hint_uses`. The `detective_hint_uses` PK is `(session_id, user_id, hint_key)`, so the insert is
also protected against duplicates by the PK.

* `max_hints` check, `cooldown_seconds` check, then choose text hint → area hint, all inside the lock.
  **PASS.**
* Penalty clamp `least(0, coalesce(h.penalty,-2))` guarantees a hint cannot *gain* points. **PASS.**
* Note: limits are **per user**, not per session — for a `SHARED` session each member gets their own
  `max_hints` budget. That is the existing production semantics (both pre- and post-fix); not changed here.

### 2.5 LINK_BONUS duplication — **PASS on the race, WARNING on a new failure mode**

Current production (`def_len 3035`), the decisive line:

```sql
if v_links > 0 and not (select bonus_awarded from detective_player_progress
                        where session_id = p_session and user_id = auth.uid()) then
  perform detective_add_score(p_session, 'LINK_BONUS', v_links * 10);
end if;
```

Two concurrent `detective_finish` calls can both evaluate the sub-select as `false` and both award the
bonus. `0034:210` replaces it with `select bonus_awarded into v_bonus … for update`, and `0034:199` takes
the session lock, so the second caller either waits on the session row or re-reads `bonus_awarded = true`.
**Race fixed — PASS.**

**But the rewrite is not semantics-preserving in one edge case.** `0034` then does:

```sql
select bonus_awarded into v_bonus from detective_player_progress … for update;
if v_links > 0 and not coalesce(v_bonus, false) then
  perform detective_add_score(p_session, 'LINK_BONUS', v_links * 10);
```

* Production: missing progress row → sub-select `NULL` → `not NULL` is `NULL` → `IF` not taken → **silent
  no-op**, `detective_finish` continues and returns `detective_report`.
* `0034`: missing progress row → `v_bonus = NULL` → `not coalesce(NULL,false) = true` → calls
  `detective_add_score`, whose deployed body starts with `select score … for update; if v_prev is null then
  raise exception 'progress_not_found'` → **the whole `detective_finish` now fails** for a caller who has
  board links but no progress row.

Can that happen? `detective_require_playing` does not require a progress row, and board links are written
per `(session, user)`. A session member who joins a `SHARED`/`TEAM_SHARED` session after `start_detective_session`
and draws board links without a progress row is the plausible case. **Confirmed by definition inspection;
NOT reproduced on the harness.** Severity **WARNING (Medium)** — but it is a one-line fix and must be in the
rebased version:

```sql
-- coalesce to `true` = "do not award if we cannot prove the row exists"
select bonus_awarded into v_bonus from detective_player_progress
 where session_id = p_session and user_id = auth.uid() for update;
if v_links > 0 and v_bonus is not null and not v_bonus then
```

Alternatively, guarantee the invariant earlier ("every session member has a progress row") — but that is a
behavioural change to session start and is **out of scope** for this migration.

### 2.6 Shared-session concurrency — **PASS, with a design note**

* `detective_shared(p_session)` = `sharing <> 'PRIVATE'` (verified). For a shared session, one member's
  answer is the session's answer: `submit_detective_answer`'s duplicate check drops the
  `submitted_by = auth.uid()` restriction, and `detective_finish` accepts any member's submission.
* The session lock makes **all members of the same session serialise** on one row. Correct for consistency;
  it means a 12-player cooperative session has one write lane for answers/hints/inspections/finish.
  Given the 40 inspections/minute/user guard and human answer speed, this is acceptable; note it as a
  capacity characteristic, not a defect.
* Verdict submission is captain-only and still refuses a second verdict
  (`verdict_already_submitted`, plus `on conflict (session_id) do nothing`, `0034:189`). **PASS.**
* `detective_finish` marks the whole session `FINISHED` when shared; `0034` keeps that, now serialised.
  **PASS.**

### 2.7 Retry behaviour end-to-end — **PASS**

| Retry | Result |
| --- | --- |
| Same `idempotency_key`, same payload | original `submission_id`, `duplicate:true`, no new score event |
| Same key, changed payload | `idempotency_conflict` |
| New key, same question, same user, private session | `duplicate:true`, no new score event |
| New key, same question, shared session, different member | `duplicate:true` (session-level), no new score event |
| Client network retry after success | identical JSON contract (`submission_id`, `is_correct`, `points_delta`, `score`, `duplicate`) |

### 2.8 TRUNCATE revocation — **PASS (as part of this migration)**

`0034:232-240` loops over **all** `public` tables (not only `detective_%`) and revokes `TRUNCATE` from
`anon, authenticated`. Production still grants TRUNCATE on 48 non-Detective tables (Phase 0.1 P1-06). The
loop is schema-wide here — correct, but note it is **unrelated to scoring** and therefore belongs in a
separate migration so the scoring change can be reverted alone (§4).

### 2.9 Compatibility with the deployed bodies — **FAIL (blocking)**

`0034` is built on the repository's **pre-hotfix** text. Deploying it would revert:

| # | Behaviour lost | Where | Impact |
| --- | --- | --- | --- |
| 1 | `requires_stage_key` lock on a discovered evidence | `detective_inspect` | stage-gated evidence discoverable early |
| 2 | `requires_stage_key` gate on the warm/cold probe | `detective_inspect` | players can probe for not-yet-unlocked evidence |
| 3 | per-evidence `unlock_rule->'discovery_points'`, `0..100` clamp | `detective_inspect` | every authored case falls back to `5 + (importance≥4 ? 5 : 0)` — **scores change for existing cases** |
| 4 | `p_x is null or p_y is null` → `invalid_point` | `detective_inspect` | NULL rows written to `detective_inspections` |
| 5 | locked-hit response `{found:false, warm:false}` | `detective_inspect` | client contract change (type still compiles) |
| 6 | `requires_stage_key` filter on area hints | `detective_use_hint` | area hint can point at a locked stage's evidence |

`discover_detective_evidence` and `get_detective_case_catalog` are **not** redefined by `0034`, so their
hotfixes survive. The two functions above do not.

**This is the blocking finding.** §3 is the required rebase.

---

## 3. Required rebase of `0034` (specification, not yet written to a file)

Keep the migration's structure, ordering and the TRUNCATE loop; replace three bodies and adjust one
predicate. The **verbatim production bodies** are in Appendix A — copy them, do not retype.

### 3.1 `detective_inspect`

1. Start from the **production** body (Appendix A.1), not from `0021`.
2. Insert the lock immediately after the version guard:

```sql
  v_version := detective_require_playing(p_session);
  perform detective_lock_session(p_session);        -- ← added
  if not exists (select 1 from detective_scenes where id = p_scene and version_id = v_version) then
```

3. Keep everything else byte-for-byte: `requires_stage_key` (both places), `discovery_points` branch,
   `0..100` clamp, `on conflict (session_id, evidence_id, discovered_by) do nothing returning id`, and the
   `{found:false, warm:false}` locked response. The `returning id into v_discovery_id` + `if v_discovery_id
   is null` block is **already** the production text — nothing to add for idempotency.
4. Net effect of the rebase on this function: **exactly two lines added** (the `perform` and its comment).

### 3.2 `detective_use_hint`

1. Start from the **production** body (Appendix A.2).
2. Insert `perform detective_lock_session(p_session);` immediately after
   `v_version := detective_require_playing(p_session);`.
3. Keep the `requires_stage_key` filter in the area-hint query.

### 3.3 `detective_submit_detective_answer` (name as in the file: `submit_detective_answer`)

No change needed — the `0034` body is already a superset of production. Keep the session lock and the
key-replay branch.

### 3.4 `detective_submit_verdict`

No change needed (production body + lock = `0034` text).

### 3.5 `detective_finish`

Apply the `v_bonus is not null` guard from §2.5. Everything else in `0034`'s version is a strict superset of
production.

### 3.6 Acceptance test for the rebase

For each of the five functions, `pg_get_functiondef` diff against production must show **only** the added
lines (lock / guard). A single changed literal in a scoring branch means the rebase took the wrong base.

---

## 4. Deployment sequence (single window, single transaction, reversible)

### 4.1 Split `0034` into three migrations

| New file | Content | Why separate |
| --- | --- | --- |
| `0034_detective_scoring_integrity.sql` (rebased) | `detective_lock_session` + 5 redefined functions | the fix |
| `0035_revoke_truncate_all.sql` | the schema-wide `TRUNCATE` loop (`0034:232-240`) | unrelated, independently revertible, touches 86 tables |
| `0036_apply_score_authorization.sql` | `PHASE0_2_APPLY_SCORE_SECURITY_PLAN.md` §6 | different module (Story Puzzle) |
| `0037_detective_submissions_unique.sql` | `PHASE0_2_UNIQUE_CONSTRAINT_DESIGN.md` §7 | a data invariant behind the fix, deployable on its own |

### 4.2 Pre-flight (read-only)

```sql
-- 1. capture the current bodies as the rollback artifact (all five functions)
select p.proname, pg_get_functiondef(p.oid)
from pg_proc p join pg_namespace n on n.oid = p.pronamespace
where n.nspname='public' and p.proname in
 ('detective_inspect','submit_detective_answer','detective_use_hint',
  'detective_submit_verdict','detective_finish','detective_add_score')
order by 1;

-- 2. confirm 0034 is still absent
select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace
where n.nspname='public' and p.proname='detective_lock_session';      -- expect 0
```

The output of (1) is the rollback file. It must be saved **before** the deploy, outside the repository if it
contains case data wording — it does not, so a private `rollback/` artifact is acceptable.

### 4.3 Deploy

```bash
supabase db push          # applies the rebased 0034 only, in one transaction
```

Then verify, in this order:

```sql
select proname, prosecdef, array_to_string(proconfig,',') as cfg,
       position('detective_lock_session' in pg_get_functiondef(oid)) > 0 as locked
from pg_proc where proname in ('detective_inspect','detective_use_hint','submit_detective_answer',
                               'detective_submit_verdict','detective_finish','detective_lock_session')
order by 1;
-- expect: locked = true for all five; detective_lock_session present; cfg = search_path=public

select position('requires_stage_key' in pg_get_functiondef(oid)) > 0 as keeps_stage_guard,
       position('discovery_points' in pg_get_functiondef(oid)) > 0 as keeps_points
from pg_proc where proname = 'detective_inspect';
-- expect: both true — this is the regression gate for §2.9
```

### 4.4 Post-deploy behavioural smoke (real session, own account, non-destructive)

1. Start a fresh SOLO session on a published case, tap an already-discovered evidence → `already:true`, no
   new `detective_score_events` row for that user.
2. Answer one question twice with the same key → `duplicate:true`, one submission, one score event.
3. Answer a second question with a new key → normal scoring.
4. Hint twice inside the cooldown window → `hint_cooldown`.
5. Finish → report renders; `detective_player_progress.bonus_awarded = true`.

### 4.5 Rollback

| Situation | Action |
| --- | --- |
| Any verification in §4.3 fails | `create or replace` the five functions from the §4.2 artifact + `drop function detective_lock_session(uuid)` — no data change, instant |
| Scoring smoke fails in a way that is not the lock | same as above; `0034` changes **no** table, index, policy or grant (except TRUNCATE, now split out) |
| Bad answers recorded during smoke | none expected; the smoke uses a disposable account. Never delete rows — leave the session and note it |

Rollback is safe because `0034` is **purely functional**: no table, column, type, index, policy or data
change. The split in §4.1 keeps it that way.

---

## 5. Locking analysis (deadlock and contention)

| Transaction | Locks taken (in order) |
| --- | --- |
| `detective_inspect` | `detective_sessions` → `detective_player_progress` (inside `detective_add_score`) |
| `submit_detective_answer` | `detective_sessions` → `detective_player_progress` |
| `detective_use_hint` | `detective_sessions` → `detective_player_progress` |
| `detective_submit_verdict` | `detective_sessions` → `detective_verdicts` row |
| `detective_finish` | `detective_sessions` → `detective_player_progress` → `detective_verdicts` |

Every path is a prefix of the same total order (`session → progress → verdict`). **No cycle → no deadlock.**
The only lock that was previously taken *before* the session lock (`detective_verdicts … for update` in
`detective_finish`) is now taken after it, so the one pre-existing inverse ordering is removed by `0034`.

Contention: one lock lane per session. A 12-player shared session serialises its writes; each write is
sub-millisecond. The 40 inspections/minute/user guard bounds the highest-frequency RPC. Acceptable.

---

## 6. Residual risks after a correct deploy

| # | Risk | Class | Note |
| --- | --- | --- | --- |
| 1 | `detective_lab_request` / `detective_confront` are **not** in `0034` | **WARNING (Medium)** | they rely on their PK / `on conflict` only; a concurrent double-request is prevented by the PK, but the score/`already` response is not serialised. Out of scope here; candidate for `0038`. |
| 2 | Session lock makes a long-running session a single write lane | PASS (capacity) | see §5 |
| 3 | `already_completed` blocks post-finish replays | WARNING (Low) | §2.3 caveat; client uses fresh keys |
| 4 | `detective_finish` `progress_not_found` edge | **WARNING (Medium)** | fixed by the §2.5 guard; without it, deploy would be unsafe |
| 5 | `service_role` / direct SQL bypasses every RPC guard | NOT VERIFIED | out of the client trust boundary by design |
| 6 | Realtime fan-out during the lock | NOT VERIFIED | not exercised in this environment |

---

## 7. Local test plan (to be run before approval of the deploy)

Harness: disposable PostgreSQL built `0001`→rebased `0034`, two live connections (`dblink`), the pattern
already proven in Phase 0 (`supabase/tests/detective_concurrency.sql`).

| # | Scenario | Pre-fix (today) | Expected after rebase |
| --- | --- | --- | --- |
| 1 | 10 concurrent `detective_inspect` on one hotspot | 1 row, **N events** | 1 row, **1 event**, `+points` once |
| 2 | 6 concurrent `submit_detective_answer`, same key | 4 rows / +40 / 23505 leak | 1 row, **1 event**, all responses `duplicate:true` |
| 3 | 6 concurrent, different keys | 4 rows / +40 | 1 row, **1 event**, 5 × `duplicate:true` |
| 4 | 2 concurrent `detective_use_hint` at the limit | limit exceeded possible | exactly `max_hints`, then `hint_limit` |
| 5 | 2 concurrent `detective_finish` with links | LINK_BONUS twice | LINK_BONUS once |
| 6 | `detective_inspect` on stage-locked evidence | locked | `{found:false, warm:false}` (stage guard preserved) |
| 7 | discovery with authored `discovery_points: 25` | 25 | 25 (not 10) |
| 8 | `detective_finish` by a member with links and **no** progress row | silent no-op | silent no-op (guard, not `progress_not_found`) |
| 9 | shared session, two members answer the same question concurrently | 2 rows possible | 1 row, second gets `duplicate:true` |
| 10 | verdict twice, concurrently | one wins | `verdict_already_submitted` for the loser |

Tests 6, 7 and 8 are the **anti-regression** gates for §2.9 and §2.5 — they fail against `0034` today.

---

## 8. Findings register

| ID | Finding | Expected | Actual | Class | Severity |
| --- | --- | --- | --- | --- | --- |
| P2-40 | `0034` deployed | optional if fixed | absent (`detective_lock_session` = 0 rows) | **FAIL** | Critical |
| P2-41 | Session locking design | serialise per session | correct helper, consistent order | **PASS** | — |
| P2-42 | Discovery idempotency | score only on real insert | `returning id` gate + existing unique index | **PASS** | — |
| P2-43 | Answer idempotency | key replay + no double score | lock + key replay + conflict detection | **PASS** | — |
| P2-44 | Hint limits/cooldown | enforced under concurrency | lock before count | **PASS** | — |
| P2-45 | LINK_BONUS | awarded once | lock + `for update` fixes the race | **PASS** | — |
| P2-46 | LINK_BONUS edge | no new exception | `progress_not_found` newly raised when the row is absent | **WARNING** | Medium |
| P2-47 | Shared-session concurrency | consistent | serialised; session-level duplicate rule intact | **PASS** | — |
| P2-48 | Retry contract | idempotent JSON | identical shapes; conflict on changed payload | **PASS** | — |
| P2-49 | Compatibility with deployed bodies | superset | **reverts 6 `detective_inspect` + 1 `detective_use_hint` behaviours** | **FAIL** | **Critical** |
| P2-50 | TRUNCATE revocation scope | separate concern | schema-wide loop inside the scoring migration | **WARNING** | Low |
| P2-51 | Lab/confront races | serialised | unchanged by `0034` | **WARNING** | Medium |
| P2-52 | Local concurrency proof of the rebased file | executed | not written or run in this planning phase | **NOT VERIFIED** | — |

**Totals: 6 PASS · 2 FAIL · 3 WARNING · 1 NOT VERIFIED.**

---

## Appendix A — verbatim production bodies (rebase source)

Recovered with `select pg_get_functiondef(p.oid) from pg_proc p … where proname = …` on
`zrbvgtqspekxrnnzegwh`, 2026-11-28. Reproduced exactly as returned.

### A.1 `detective_inspect(uuid,uuid,numeric,numeric)` — `def_len 4862`

```sql
CREATE OR REPLACE FUNCTION public.detective_inspect(p_session uuid, p_scene uuid, p_x numeric, p_y numeric)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
end
$function$
```

### A.2 `detective_use_hint(uuid)` — `def_len 3546`

```sql
CREATE OR REPLACE FUNCTION public.detective_use_hint(p_session uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
end
$function$
```

---

**Nothing in this document has been applied. `0034` remains unapplied and must be rebased before any deploy.**
