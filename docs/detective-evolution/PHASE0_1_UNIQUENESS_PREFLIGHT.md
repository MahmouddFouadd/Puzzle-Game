# PHASE 0.1 — `detective_submissions` Uniqueness Preflight

**Project:** `Puzzle-Game` — Supabase ref `zrbvgtqspekxrnnzegwh` (production, `ACTIVE_HEALTHY`)
**Date:** 2026-11-28 · **Repository HEAD:** `2a37726`
**Question:** is `UNIQUE (session_id, question_id, submitted_by)` safe to add to
`public.detective_submissions`?

**Answer:** **YES — safe, no data remediation required.** Recommended, but *after* `0034` is deployed.
Nothing was created, altered or deleted: this document is analysis only.

**Read-only guarantee:** every statement below ran through `SUPABASE_RUN_READ_ONLY_QUERY`
(role `supabase_read_only_user`, non-`SELECT` rejected). No index, constraint, `INSERT`, `UPDATE`,
`DELETE` or `TRUNCATE` was executed. No duplicate was deleted or merged, no historical score was
touched.

---

## 1. Actual production table definition

```sql
select a.attname, format_type(a.atttypid,a.atttypmod) as type, a.attnotnull
from pg_attribute a
where a.attrelid = 'public.detective_submissions'::regclass and a.attnum > 0 and not a.attisdropped
order by a.attnum;
```

**Actual (9 columns):**

| column | type | not null |
| --- | --- | --- |
| `id` | `uuid` | YES |
| `session_id` | `uuid` | YES |
| `question_id` | `uuid` | YES |
| `submitted_by` | `uuid` | YES |
| `answer` | `jsonb` | YES |
| `is_correct` | `boolean` | YES |
| `points_delta` | `integer` | YES |
| `idempotency_key` | `uuid` | YES |
| `created_at` | `timestamp with time zone` | YES |

**Consequence for the preflight:** all three columns of the proposed key are `NOT NULL`, so there is
**no NULL-bypass** and **no need for a partial index or `NULLS NOT DISTINCT`** semantics. A plain
unique constraint is sufficient and behaves as intended.

## 2. Does the proposed unique key already exist?

```sql
select con.conname, con.contype::text, pg_get_constraintdef(con.oid)
from pg_constraint con where con.conrelid = 'public.detective_submissions'::regclass;

select indexname, indexdef from pg_indexes
where schemaname='public' and tablename='detective_submissions';
```

**Actual — constraints (5):**

| name | type | definition |
| --- | --- | --- |
| `detective_submissions_pkey` | `p` | `PRIMARY KEY (id)` |
| `detective_submissions_idempotency_key_key` | `u` | `UNIQUE (idempotency_key)` |
| `detective_submissions_session_id_fkey` | `f` | `FOREIGN KEY (session_id) REFERENCES detective_sessions(id) ON DELETE CASCADE` |
| `detective_submissions_question_id_fkey` | `f` | `FOREIGN KEY (question_id) REFERENCES detective_questions(id)` |
| `detective_submissions_submitted_by_fkey` | `f` | `FOREIGN KEY (submitted_by) REFERENCES auth.users(id)` |

**Actual — indexes (3):**

| name | definition |
| --- | --- |
| `detective_submissions_pkey` | `UNIQUE btree (id)` |
| `detective_submissions_idempotency_key_key` | `UNIQUE btree (idempotency_key)` |
| `detective_submissions_session_idx` | `btree (session_id, created_at)` |

**Result:** the proposed key `(session_id, question_id, submitted_by)` **does not exist** — neither as
a constraint nor as an index. → **PASS** (nothing to reconcile).

## 3. Duplicate analysis (the exact requested query)

```sql
select session_id, question_id, submitted_by,
       count(*) as duplicate_count,
       array_agg(id order by created_at) as submission_ids
from public.detective_submissions
group by session_id, question_id, submitted_by
having count(*) > 1;
```

**Actual: 0 rows.** There is **no duplicate group** in production.

Supporting aggregates:

```sql
select count(*) as total_rows,
       count(distinct (session_id, question_id, submitted_by)) as distinct_triples,
       count(distinct idempotency_key) as distinct_keys,
       count(*) filter (where session_id is null or question_id is null or submitted_by is null) as null_rows
from public.detective_submissions;
```

**Actual:** `total_rows = 49`, `distinct_triples = 49`, `distinct_keys = 49`, `null_rows = 0`.

```sql
select coalesce(max(c),0) as max_rows_per_group
from (select count(*) c from public.detective_submissions
      group by session_id, question_id, submitted_by) x;
```

**Actual:** `1`.

### Deliverable numbers

| Metric | Value |
| --- | --- |
| Duplicate groups | **0** |
| Affected duplicate records / rows to remediate | **0** |
| Total submissions | **49** |
| Distinct `(session, question, submitter)` triples | **49** |
| Distinct `idempotency_key` values | **49** |
| Max rows per triple | **1** |
| Rows with a NULL in any key column | **0** |

## 4. Historical records — could any legitimate row conflict?

```sql
select count(*) as submissions_in_finished_sessions,
       count(*) filter (where s.status in ('FINISHED','COMPLETED','RESOLVED')) as in_finished
from public.detective_submissions sub
join public.detective_sessions s on s.id = sub.session_id;
```

**Actual:** `49` submissions, `39` of them belong to sessions in a finished/terminal state.

Because `distinct_triples = total_rows` (49 = 49), **not a single historical row would violate the
constraint**, finished sessions included. No backfill, no merge, no deletion, no score rewrite is
needed. Retry rows are not present either: `distinct_keys = total_rows`, so no key replay artefacts
exist.

Data-volume context for the DDL cost: 49 rows.

## 5. Compatibility with the deployed idempotency implementation

Deployed RPC (verified: `submit_detective_answer` exists, `SECURITY DEFINER`, `search_path=public`,
`authenticated` EXECUTE, signature
`(p_session uuid, p_question uuid, p_answer jsonb, p_idempotency_key uuid)`), sequence of operations
(as specified in `0034` and matching the deployed body's idempotency branch):

1. replay lookup by `idempotency_key` → return the original row (`duplicate: true`);
2. "already answered" lookup: `where session_id = … and question_id = … and (submitted_by = auth.uid()
   or detective_shared(p_session))` → return the existing row;
3. `insert into detective_submissions (…)`;
4. `detective_add_score('DETECTIVE_ANSWER', v_delta)`.

Compatibility assessment:

| Concern | Assessment |
| --- | --- |
| Same key, same payload, sequential | Returns stored result — unaffected by the new constraint. |
| Same key, same payload, concurrent | `UNIQUE (idempotency_key)` already serialises; the loser gets `23505`, which `0034`'s lock prevents from surfacing. |
| **Different key, same question, same user** | **This is the defect the constraint closes.** Today both requests insert; with the constraint the second raises `23505` unless the lock serialises first. |
| Different user, same question, **shared** session | The RPC's step-2 predicate already returns the first submission to everyone (`detective_shared`), so in practice only one row per question exists. The triple key does **not** forbid a second row from a *different* user — only `0034`'s session lock + step 2 do. |
| Different user, same question, **private/competitive** session | A distinct triple — allowed by the constraint, and intended (each player answers for themselves). |
| Client auto-retry after a network drop | Already covered by the idempotency key; the constraint is a second line of defence. |

**Important semantic limit:** the unique triple is **not** "one answer per question per session". It is
"one answer per question *per player* per session". It does not replace `0034`'s session lock for the
shared-session race; it complements it.

**Error-handling gap to plan for:** if the constraint lands before the lock, a legitimate concurrent
retry with a *different* key now fails with SQLSTATE `23505`
(`detective_submissions_session_question_user_key`). The RPC should catch that and convert it to the
same `{ duplicate: true, submission_id: … }` shape it already returns in step 2, so the client sees a
replay rather than an error. This is a code change and needs its own approval.

## 6. Is the constraint safe?

| Check | Result |
| --- | --- |
| Column nullability allows a plain unique constraint | YES — all three `NOT NULL` |
| Existing constraint/index conflict | NONE — proposed key absent |
| Duplicate rows that would block creation | **0** |
| Historical rows needing remediation | **0** |
| Columns are stable (never rewritten) | YES — `session_id`, `question_id`, `submitted_by` are written once at insert |
| Migration would be blocked by orphan rows | NO — all three FKs are satisfied today (49/49 joined to a session) |
| Locking cost | Trivial: 49 rows; a plain `ALTER TABLE … ADD CONSTRAINT … UNIQUE` takes an `ACCESS EXCLUSIVE` lock for microseconds. `CREATE UNIQUE INDEX CONCURRENTLY` + `ADD CONSTRAINT … USING INDEX` is available if a zero-lock path is preferred. |
| Unique name available | `detective_submissions_session_question_user_key` |

**Verdict: SAFE.** Recommended sequence: deploy `0034` (lock + replay catching) **first**, then add the
constraint in a follow-up migration. Doing it in the other order risks surfacing raw `23505` to clients
under concurrency.

## 7. Explicitly *not* done

- No index or constraint created.
- No duplicate deleted or merged (there were none).
- No historical score or `detective_score_events` row updated.
- No migration file generated or applied.
- Nothing in production modified.

## 8. Findings

| ID | Finding | Classification | Severity |
| --- | --- | --- | --- |
| U-01 | `(session_id, question_id, submitted_by)` does not exist as constraint or index | PASS (nothing to reconcile) | — |
| U-02 | Duplicate groups in production | **PASS** — 0 groups, 0 affected rows | — |
| U-03 | NULLs in key columns | **PASS** — 0 rows; all `NOT NULL` | — |
| U-04 | Historical/legitimate rows blocking the constraint | **PASS** — 0 conflicts (49 = 49 = 49) | — |
| U-05 | Compatibility with the idempotency key | **PASS** — complementary, not conflicting | — |
| U-06 | Constraint replaces `0034`'s session lock | **WARNING** — it does not; shared-session race still needs the lock | High |
| U-07 | Raw `23505` surfacing if the constraint precedes the RPC's replay handling | **WARNING** — must map to `duplicate: true` | Medium |
| U-08 | Production `0034` deployment state | **FAIL** (from the audit) — the lock is not live, so the constraint is the *only* defence today | Critical |

**Overall: SAFE TO PROCEED with the unique constraint, gated on `0034` + replay error mapping.**
Awaiting explicit approval before any migration is written.
