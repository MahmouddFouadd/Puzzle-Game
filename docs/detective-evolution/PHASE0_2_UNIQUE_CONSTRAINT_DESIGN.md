# PHASE 0.2 — Unique Constraint Design `detective_submissions (session_id, question_id, submitted_by)`

**Project:** `Puzzle-Game` — Supabase ref `zrbvgtqspekxrnnzegwh` (PostgreSQL 17.12.0.000)
**Date:** 2026-11-28 · **HEAD:** `2a37726` · **Mode:** design only. **Not implemented, not applied, no file created under `supabase/`.**

---

## 0. Decision

| Item | Decision |
| --- | --- |
| Constraint | `UNIQUE (session_id, question_id, submitted_by)` |
| Name | `detective_submissions_session_question_user_key` |
| DDL form | `ALTER TABLE … ADD CONSTRAINT … UNIQUE (…)` — **not** `CONCURRENTLY` |
| Data remediation needed | **None** (0 duplicate groups at audit time; re-verify at deploy) |
| Deploy order | **after** the rebased `0034` (reason in §6) |
| RPC change required | One `exception when unique_violation` block in `submit_detective_answer` (§4) |
| Client change required | **None** (the RPC keeps returning `{duplicate:true}`) |

---

## 1. Current state (verified)

### 1.1 Table shape

```sql
select a.attname, format_type(a.atttypid,a.atttypmod) as type, a.attnotnull
from pg_attribute a join pg_class c on c.oid=a.attrelid
join pg_namespace n on n.oid=c.relnamespace
where n.nspname='public' and c.relname='detective_submissions'
  and a.attnum>0 and not a.attisdropped order by a.attnum;
```

**Actual (9 columns, all `attnotnull = true`):**

| Column | Type | NOT NULL |
| --- | --- | --- |
| `id` | `uuid` | yes |
| `session_id` | `uuid` | **yes** |
| `question_id` | `uuid` | **yes** |
| `submitted_by` | `uuid` | **yes** |
| `answer` | `jsonb` | yes |
| `is_correct` | `boolean` | yes |
| `points_delta` | `integer` | yes |
| `idempotency_key` | `uuid` | yes |
| `created_at` | `timestamptz` | yes |

All three constrained columns are `NOT NULL`, so the unique index has **no NULL-bypass hole** (in PostgreSQL,
`NULL`s are distinct and would otherwise let unlimited rows through). This is the single most important
precondition for the constraint to mean anything, and it holds.

### 1.2 Existing indexes and constraints

```sql
select t.relname, i.relname, ix.indisunique, ix.indisprimary, pg_get_indexdef(ix.indexrelid)
from pg_index ix join pg_class i on i.oid=ix.indexrelid join pg_class t on t.oid=ix.indrelid
join pg_namespace n on n.oid=t.relnamespace
where n.nspname='public' and t.relname='detective_submissions';
```

**Actual (3 indexes):**

| Index | Unique | Definition |
| --- | --- | --- |
| `detective_submissions_pkey` | yes (PK) | `(id)` |
| `detective_submissions_idempotency_key_key` | **yes** | `(idempotency_key)` |
| `detective_submissions_session_idx` | no | `(session_id, created_at)` |

Foreign keys: `session_id → detective_sessions(id) ON DELETE CASCADE`,
`question_id → detective_questions(id)`, `submitted_by → auth.users(id)`.

**There is no unique constraint on the triple.** The proposed constraint is therefore new, and fully
covered by existing data (§2).

### 1.3 Data at audit time

From `PHASE0_1_UNIQUENESS_PREFLIGHT.md` (read-only, 2026-11-28):

* 49 rows
* 49 distinct `(session_id, question_id, submitted_by)` triples
* 0 duplicate groups, max 1 row per group
* 0 NULLs in the triple
* 49 distinct `idempotency_key` values
* 39 submissions belong to `FINISHED` sessions, 10 to `PLAYING`

**No cleanup, merge or deletion is needed — and none may be performed** (standing rule: never delete
duplicate records, never merge submissions, never rewrite historical scores).

### 1.4 Re-verification query (must be run at deploy time, aborted on non-zero)

```sql
select count(*) as duplicate_groups
from (
  select session_id, question_id, submitted_by
  from public.detective_submissions
  group by 1,2,3 having count(*) > 1
) d;
```

Expected `0`. If it is not `0`, **stop**: the new duplicates are evidence of the very race this constraint
exists to prevent, and the product decision (which row is canonical) is not ours to make. The deploy must
fail closed rather than silently dropping rows.

---

## 2. Constraints imposed by the platform

| Option | Works with `supabase db push`? | Notes |
| --- | --- | --- |
| `ALTER TABLE … ADD CONSTRAINT … UNIQUE (…)` | **yes** | Runs inside the migration transaction; takes `ACCESS EXCLUSIVE` for the duration |
| `CREATE UNIQUE INDEX CONCURRENTLY` then `ADD CONSTRAINT … USING INDEX` | **no** as a single migration | `CONCURRENTLY` cannot run inside a transaction block; the CLI wraps each file in one |
| Separate script run outside the CLI | yes, manual | Only worth it above ~10⁶ rows |

With **49 rows** the plain form rewrites nothing (it only builds an index over 49 entries) and holds
`ACCESS EXCLUSIVE` for milliseconds. Simplest is correct here.

Future-proofing note: if `detective_submissions` ever reaches millions of rows, use a two-step manual
procedure — `CREATE UNIQUE INDEX CONCURRENTLY …`, then `ALTER TABLE … ADD CONSTRAINT … USING INDEX …` —
outside a transaction. Document this in the migration header so nobody copies the plain form later.

---

## 3. Candidate migration (prepared, **not** written to `supabase/`, **not** applied)

```sql
-- 0037: detective_submissions must hold exactly one answer per (session, question, user).
-- Preconditions verified 2026-11-28: 49 rows, 0 duplicate groups, all three columns NOT NULL.
-- If the duplicate check returns non-zero at deploy time this migration MUST be aborted:
--   select count(*) from (select 1 from public.detective_submissions
--     group by session_id, question_id, submitted_by having count(*)>1) d;   -- expect 0
-- Plain ADD CONSTRAINT (not CONCURRENTLY): the CLI runs migrations in a transaction and the
-- table is tiny. For a large table use CREATE UNIQUE INDEX CONCURRENTLY + ADD CONSTRAINT ... USING INDEX.

begin;

alter table public.detective_submissions
  add constraint detective_submissions_session_question_user_key
  unique (session_id, question_id, submitted_by);

commit;
```

No grant, policy or RLS change is required: the constraint is table metadata, and `authenticated` has **no
INSERT path** into `detective_submissions` (Phase 0.1 §3.2 — SELECT-only policy), so only
`SECURITY DEFINER` RPCs can hit it.

---

## 4. RPC behaviour and SQLSTATE 23505

### 4.1 What the deployed RPC does today

Production `submit_detective_answer` (`def_len 3211`, no session lock):

```sql
v_version := detective_require_playing(p_session);
select * into v_q from detective_questions where id = p_question and version_id = v_version;
if v_q.id is null then raise exception 'question_forbidden'; end if;
select * into v_prev from detective_submissions
 where session_id = p_session and question_id = p_question
   and (submitted_by = auth.uid() or detective_shared(p_session)) limit 1;
if v_prev.id is not null then
  return jsonb_build_object('submission_id', v_prev.id, 'is_correct', v_prev.is_correct,
                            'points_delta', v_prev.points_delta, 'duplicate', true);
end if;
...
insert into detective_submissions(...) values (...) returning id into v_sub;
v_score := detective_add_score(p_session, 'DETECTIVE_ANSWER', v_delta);
```

Check-then-insert with **no lock** → two concurrent calls both see `v_prev.id is null` and both insert.
With the new constraint, the loser receives SQLSTATE **`23505`** (`unique_violation`,
`detective_submissions_session_question_user_key`). Without the constraint it silently inserts a second row
and scores twice — the reproduced Phase 0 defect (4 rows / +40 for one question).

### 4.2 Interaction with the rebased `0034`

`0034` adds `perform detective_lock_session(p_session)` before the duplicate check, so the second caller
**waits** and then sees the first row: it returns `{duplicate:true}` and never reaches the `INSERT`.
After `0034`, `23505` on this constraint is therefore *practically unreachable*.

That is a reason to add the constraint **anyway** — it is the only invariant that survives a future
`create or replace` of the RPC, a new caller, or a direct SQL path. Defence in depth: code-level
serialisation (0034) + data-level invariant (this migration).

### 4.3 Handling design

Two failure modes must be distinguished inside one `exception when unique_violation` block:

| Constraint hit | Meaning | Response |
| --- | --- | --- |
| `detective_submissions_session_question_user_key` | someone answered first (race) | re-read the row and return the **original** result as `{duplicate:true}` — no error, no second score |
| `detective_submissions_idempotency_key_key` | the same key was used by a *different* (session, question, user) — or a genuine client key collision | if the stored row belongs to this caller and this question, return it as `duplicate`; otherwise `idempotency_conflict` |
| anything else | real error | re-raise |

Candidate block to replace the bare `insert … returning id into v_sub;` in the **rebased** `0034` body:

```sql
  begin
    insert into detective_submissions(session_id, question_id, submitted_by, answer, is_correct,
                                      points_delta, idempotency_key)
    values (p_session, p_question, auth.uid(), p_answer, v_correct, v_delta, p_idempotency_key)
    returning id into v_sub;
  exception when unique_violation then
    -- A concurrent request won the race (or reused the key). Never fail the player, never score twice.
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
    select score into v_score from detective_player_progress
     where session_id = p_session and user_id = auth.uid();
    return jsonb_build_object(
      'submission_id', v_prev.id, 'is_correct', v_prev.is_correct,
      'points_delta', v_prev.points_delta, 'score', v_score, 'duplicate', true,
      'correct_option', case when v_q.question_type <> 'FINAL_CONCLUSION' then v_correct_option end,
      'explanation',    case when v_q.question_type <> 'FINAL_CONCLUSION' then v_q.explanation end,
      'explanation_ar', case when v_q.question_type <> 'FINAL_CONCLUSION' then v_q.explanation_ar end);
  end;
```

Why this exact shape:

* The `BEGIN … EXCEPTION` sub-block covers **only the INSERT**. If the block wrapped the
  `detective_add_score` call too, a failure there would roll back the insert and then return a "duplicate"
  for a submission that no longer exists. Keep the scope minimal.
* It returns the **stored** `is_correct`/`points_delta`, not the freshly computed ones, so a replay can never
  disagree with what was scored.
* It re-reads `score` from `detective_player_progress` — the same value the existing replay branch returns.
* It preserves the exact JSON contract of the existing `{duplicate:true}` branches, so the client
  (`src/detective/api.ts:164`, which does `must(...)` and would throw on `error`) needs **no change**.
* The `raise` at the end re-raises the original `23505` for genuinely unexpected conflicts (for example a
  future constraint on this table), so debugging is not blinded.

### 4.4 Alternative rejected

Relying on the exception alone, without the pre-check, would turn every legitimately repeated answer into a
caught exception. Exceptions are a fallback, not the primary path: keep the pre-check (cheap, indexed) and
use `23505` only for the race.

---

## 5. Session-mode compatibility

`detective_shared(p_session)` = `sharing <> 'PRIVATE'` (verified). `detective_sessions.sharing` is
`PRIVATE | SHARED | TEAM_SHARED | HOST_CONTROLLED`; `mode` is `SOLO | COOPERATIVE | COMPETITIVE | TEAMS`.

| Session kind | Current RPC rule | What the constraint enforces | Compatible? |
| --- | --- | --- | --- |
| `PRIVATE` / `SOLO` | one submission per `(session, question)` for this user | exactly one per `(session, question, user)` | **yes — identical** |
| `PRIVATE` / `COMPETITIVE` | each member answers independently | one per user, many per session | **yes — identical** |
| `SHARED` / `TEAM_SHARED` / `HOST_CONTROLLED` | **any** submission for the question counts: `(submitted_by = auth.uid() OR detective_shared(...))` → second member gets `duplicate:true` | one per **user**; the session-wide rule stays in the RPC | **yes, and deliberately not tightened** |

**Design note (important):** a stricter `UNIQUE (session_id, question_id)` would encode the shared-session
rule in the schema, but it would **break `COMPETITIVE` mode**, where several members must be able to answer
the same question. The per-user triple is the only constraint that is correct across all four modes; the
"one answer per shared session" rule is a *policy* that belongs in the RPC, where `detective_shared()` can
decide it. **This is a deliberate, documented limitation, not an oversight.**

For shared sessions the RPC's `SELECT … LIMIT 1` remains the only guard against two members inserting in
the same millisecond. The rebased `0034` session lock closes that window too (both members serialise on the
`sessions` row). After `0034` + this constraint, a shared session cannot double-score; without `0034`, the
constraint alone would allow two rows (different `submitted_by`) but the RPC would still return `duplicate`
to the second caller *after* the fact — a residual **WARNING** documented in §8.

---

## 6. Idempotency-key replay behaviour

| Scenario | With the constraint | With the constraint **and** rebased `0034` |
| --- | --- | --- |
| Retry, same key, same payload | pre-check by key returns the original (`duplicate:true`) | same |
| Retry, same key, different payload | `idempotency_conflict` | same |
| Retry, same key, different session/question/user | `idempotency_conflict` (existing branch) or the new `23505` handler | same |
| Concurrent, same key | one insert, the other gets `23505` on `idempotency_key` → handler returns the original as `duplicate:true` (currently: raw error leaked to the client, reproduced in Phase 0) | serialised by the session lock; also handled if it still happens |
| Concurrent, different keys, same question | one insert, the other `23505` on the triple → handler returns `duplicate:true` | serialised; handler is the safety net |
| Retry after `detective_finish` | `already_completed` from `detective_require_playing` | same |

**Deploy-order consequence:** the constraint alone converts today's *silent double-scoring* into a
*client-visible `23505`* for the loser — better (fail closed), but noisier. With the §4.3 handler it is
already graceful, so the constraint and the RPC change must ship **together** in one migration. If `0034`
has not been deployed yet, ship them as one file or in the order **rebased `0034` → constraint + handler**.

Note that the handler lives inside `0034`'s redefinition of `submit_detective_answer`, which means the
constraint migration must not be split from that redefinition. Recommended packaging:

* `0034_detective_scoring_integrity.sql` (rebased): `detective_lock_session`, the five functions **including
  the §4.3 `23505` handler**, plus the constraint at the end of the same transaction. One atomic unit: the
  lock, the handler and the invariant arrive together.

---

## 7. Verification after deploy (read-only)

```sql
-- 1. constraint exists, is unique, covers exactly the triple
select con.conname, pg_get_constraintdef(con.oid) as def
from pg_constraint con join pg_class t on t.oid=con.conrelid
join pg_namespace n on n.oid=t.relnamespace
where n.nspname='public' and t.relname='detective_submissions' and con.contype='u';

-- 2. no duplicates (must remain 0 forever)
select count(*) from (select 1 from public.detective_submissions
  group by session_id, question_id, submitted_by having count(*)>1) d;

-- 3. the handler is really deployed
select position('unique_violation' in pg_get_functiondef(p.oid)) > 0 as has_23505_handler
from pg_proc p join pg_namespace n on n.oid=p.pronamespace
where n.nspname='public' and p.proname='submit_detective_answer';   -- expect true

-- 4. no privilege drift was introduced by the migration
select has_table_privilege('authenticated','public.detective_submissions','INSERT') as must_stay_governed_by_rls,
       (select count(*) from pg_policies where schemaname='public' and tablename='detective_submissions'
        and cmd in ('INSERT','ALL')) as write_policies;   -- expect 0 write policies
```

## 8. Test matrix (local, disposable schema)

| # | Setup | Action | Expected |
| --- | --- | --- | --- |
| 1 | two `dblink` connections, same user, same question, different keys | concurrent insert | 1 row, 1 `DETECTIVE_ANSWER` event, second response `{duplicate:true}` |
| 2 | same, same key | concurrent insert | 1 row, 1 event, second response `duplicate:true` (no raw `23505` reaching the client) |
| 3 | same, sequential retry | second call | `duplicate:true`, `submission_id` identical to the first |
| 4 | same key, changed payload | second call | `idempotency_conflict` |
| 5 | `SHARED` session, two members, same question | concurrent | RPC returns `duplicate:true` to the second; **1 or 2 rows possible without `0034`** — this is the documented WARNING |
| 6 | `COMPETITIVE` session, two members, same question | sequential | **2 rows allowed** (per-user constraint), both scored |
| 7 | direct SQL insert of a duplicate triple as `authenticated` | — | `23505` (no table INSERT grant / RLS denies first) |
| 8 | migration replay on a fresh database | `0001`→current | constraint created, 0 duplicates |

---

## 9. Rollback

```sql
alter table public.detective_submissions
  drop constraint detective_submissions_session_question_user_key;
```

Instant, metadata-only, no data loss (the constraint removes nothing — it never deleted a row). Reverting the
RPC handler is the `0034` rollback in
`PHASE0_2_DETECTIVE_SCORING_DEPLOYMENT_PLAN.md` §4.5.

---

## 10. Findings register

| ID | Finding | Expected | Actual | Class | Severity |
| --- | --- | --- | --- | --- | --- |
| P2-60 | Triple uniqueness enforced in schema | unique constraint | none (`pkey`, `idempotency_key`, non-unique `session_idx` only) | **FAIL** | High |
| P2-61 | Existing data compatible | 0 duplicates | 49 rows / 49 triples / 0 groups / 0 NULLs | **PASS** | — |
| P2-62 | Columns nullable (NULL bypass) | NOT NULL | all three `attnotnull = true` | **PASS** | — |
| P2-63 | Client-writable table | not writable | SELECT-only policy, no INSERT policy | **PASS** | — |
| P2-64 | RPC treats 23505 gracefully | idempotent replay | no handler; raw error possible today | **FAIL** | High |
| P2-65 | Shared-session one-answer rule in schema | per-user only | per-user constraint is correct; session rule stays in RPC | **PASS** (documented limitation) | — |
| P2-66 | `COMPETITIVE` mode preserved | per-user rows | per-user constraint preserves it | **PASS** | — |
| P2-67 | `CONCURRENTLY` feasibility via CLI | not usable in-transaction | plain `ADD CONSTRAINT` chosen (49 rows) | **PASS** | — |
| P2-68 | Residual shared-session race without `0034` | none | two members can race past the RPC pre-check | **WARNING** | Medium |
| P2-69 | Constraint verified under real concurrency | executed | not run in this planning phase | **NOT VERIFIED** | — |

**Totals: 5 PASS · 2 FAIL · 1 WARNING · 1 NOT VERIFIED.**

---

## 11. Bottom line

* Safe to add **now**: 0 duplicates, 0 NULLs, 49 rows, no client write path, no remediation needed.
* The constraint is **per-user by design** — the shared-session rule stays in the RPC because a
  `(session_id, question_id)` constraint would break `COMPETITIVE` mode.
* It must ship **with** the `23505` handler inside the rebased `0034`, otherwise the losing racer gets a raw
  Postgres error instead of an idempotent replay.
* Nothing was created, applied or committed. **Awaiting explicit approval.**
