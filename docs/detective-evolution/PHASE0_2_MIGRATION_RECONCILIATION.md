# PHASE 0.2 — Migration Provenance Reconciliation

**Project:** `Puzzle-Game` — Supabase project ref `zrbvgtqspekxrnnzegwh` (PostgreSQL 17.12.0.000)
**Date:** 2026-11-28 · **Repository HEAD:** `2a37726` · **Branch:** `freebuff/6d6e50c4b44bec44416cd770`
**Mode:** read-only investigation + strategy. No migration applied, no file modified, no deploy.

---

## 0. Method

All production evidence comes from `SUPABASE_RUN_READ_ONLY_QUERY` (role `supabase_read_only_user`,
`SELECT` only). No `GRANT`/`REVOKE`/`ALTER`/`CREATE`/`DROP`/`INSERT` was issued, and **no row of
`supabase_migrations.schema_migrations` was written**. The rule "never fabricate history" is honoured
literally: nothing below proposes inserting a history row without a byte-level artifact that proves what
was executed.

**One finding changes the whole reconciliation strategy**, and it is the first thing in this report.

---

## 1. `schema_migrations.statements` still contains the lost SQL

```sql
select version, name,
       coalesce(array_length(statements,1),0) as stmt_count,
       coalesce(sum(length(s)),0) as chars
from supabase_migrations.schema_migrations m
left join lateral unnest(coalesce(m.statements, ARRAY[]::text[])) s on true
group by version, name, statements
order by version;
```

**Actual: 31 rows.** Two observations:

| Observation | Evidence |
| --- | --- |
| 29 of 31 entries retain their **full SQL text** in `statements` | `chars` > 0 for 29 rows, e.g. `detective_hybrid_foundation` = 32 277 chars |
| 2 entries retain **no** SQL at all | `player_hosted_rooms` (20261126230000) and `voice_chat_realtime` (20261126230100): `stmt_count = 0`, `chars = 0` |

**Consequence:** the four "production-only" Detective migrations plus `detective_revoke_truncate_all` are
**not lost**. Their exact SQL is recoverable, read-only, from the platform's own history table. The Phase
0.1 classification of these as `NOT VERIFIED` can therefore be **downgraded to FAIL-with-known-content**:
the drift is real, but it is fully documentable and reproducible without guessing.

Recovery query (safe, `SELECT` only, usable for every entry):

```sql
select version, name, array_to_string(statements, E'\n---\n') as sql
from supabase_migrations.schema_migrations
where version = '<version>';
```

---

## 2. Full provenance map (31 production rows)

| # | Version | Production name | Repo file | SQL captured? | Verdict |
| --- | --- | --- | --- | --- | --- |
| 1 | 20261125062407 | `grant_ai_generation_function_write_permissions` | *(none)* | yes (132 ch) | **Unrecorded in repo** — text recovered |
| 2 | 20261125062840 | `grant_ai_generation_job_write_permissions` | *(none)* | yes (72 ch) | **Unrecorded** — text recovered |
| 3 | 20261125063212 | `normalize_ai_multiple_choice_options` | *(none)* | yes (4 818 ch) | **Unrecorded** — recovered |
| 4 | 20261125065704 | `mark_ai_draft_questions_ready` | *(none)* | yes (4 768 ch) | **Unrecorded** — recovered |
| 5 | 20261125213905 | `detective_mode_foundation` | `0012` | yes | OK |
| 6 | 20261125221940 | `detective_mode_runtime` | `0013` | yes | OK |
| 7 | 20261125222057 | `detective_publish_validator` | `0014` | yes | OK |
| 8 | 20261126165837 | `import_image_hints` | `0015` | yes | OK |
| 9 | 20261126172617 | `bakasa_mode` | `0016` | yes | OK |
| 10 | 20261126172903 | `bakasa_rematch` | `0017` | yes | OK |
| 11 | 20261126173842 | `bakasa_unique_avatars` | `0018` | yes | OK |
| 12 | 20261126174138 | `bakasa_grants` | `0019` | yes | OK |
| 13 | 20261126174153 | `bakasa_revoke_truncate` | `0020` | yes | OK |
| 14 | 20261126180612 | `detective_v2` | `0021` | yes | OK |
| 15 | 20261126181332 | `detective_arabic_explanations` | `0022` | yes | OK |
| 16 | 20261126182316 | `bakasa_rules_v2` | `0023` | yes | OK |
| 17 | 20261126182832 | `bakasa_seen_on_scratch` | `0024` | yes | OK |
| 18 | 20261126183224 | `admin_kpis` | `0025` | yes | OK |
| 19 | 20261126183803 | `detective_parties` | `0026` | yes | OK |
| 20 | 20261126230000 | `player_hosted_rooms` | `0027` | **no** | **History row without SQL** |
| 21 | 20261126230100 | `voice_chat_realtime` | `0028` | **no** | **History row without SQL** |
| 22 | 20261127141646 | `detective_revoke_truncate` | `0031` | yes (639 ch) | OK — **applied before 0029/0030** |
| 23 | 20261127170000 | `detective_hybrid_foundation` | `0029` | yes | OK |
| 24 | 20261127170100 | `detective_realtime_captain` | `0030` | yes | OK |
| 25 | 20261127170200 | `detective_revoke_truncate_all` | *(none)* | yes (542 ch) | **Unrecorded — byte-identical to `0031`** |
| 26 | 20261128093800 | `detective_inspection_stage_and_score_guard_20261128` | *(none)* | yes (7 057 ch) | **Unrecorded — production-only behaviour** |
| 27 | 20261128093917 | `detective_area_hint_stage_guard_20261128` | *(none)* | yes (3 542 ch) | **Unrecorded — production-only behaviour** |
| 28 | 20261128100832 | `detective_case_public_media_20261128` | *(none)* | yes (729 ch) | **Unrecorded — production-only storage bucket** |
| 29 | 20261128173717 | `player_identity_and_detective_media` | *(none)* | yes (8 115 ch) | **Unrecorded — partly re-captured by `0032`** |
| 30 | 20261128173909 | `player_identity_fixes` | `0032` | yes (2 914 ch) | OK — **duplicates §29 in part** |
| 31 | 20261128175210 | `detective_published_media_catalog` | `0033` | yes (2 915 ch) | OK |

Plus: repository files `0001`–`0011` (11 files) have **no row at all** (§5).

---

## 3. The nine unrecorded entries — recovered content and what it means

### 3.1 `detective_revoke_truncate_all` (20261127170200) — benign duplicate

Recovered text is **byte-identical** to `supabase/migrations/0031_detective_revoke_truncate.sql`
(same header comments, same loop). It is the re-run that became necessary because `0031` was applied
*before* `0029`/`0030` created more `detective_%` tables.

**Verdict:** no drift in effect; a duplicate execution of an idempotent loop. **No action required.**

### 3.2 `detective_inspection_stage_and_score_guard_20261128` (20261128093800) — **real drift**

Recovered text = two `CREATE OR REPLACE FUNCTION` statements:

1. `detective_inspect(uuid,uuid,numeric,numeric)` — adds, relative to `0021`:
   `v_warm boolean := false`; a `p_x is null or p_y is null` guard; a `requires_stage_key` lock check
   (`detective_stages.stage_key` + `detective_stage_unlocked`) applied to **both** the found path and the
   warm/cold proximity probe; `on conflict (session_id, evidence_id, discovered_by) do nothing returning id`
   with an early `already` return; **per-evidence scoring** via `unlock_rule->'discovery_points'` with a
   numeric/integer validation and a `0..100` clamp; and a locked-hit response of `{found:false, warm:false}`
   instead of `{found:false, locked:true}`.
2. `discover_detective_evidence(uuid,uuid,uuid)` — requires a prior `detective_inspections` hit **within 5
   minutes** in the same scene (`evidence_not_inspected`), enforces `requires_evidence` and
   `requires_stage_key` (`evidence_locked`), and returns `{session_id, evidence_id, status}`.

**Why it matters:** none of these behaviours exist anywhere in the repository —
`grep -rn "requires_stage_key" supabase/ src/` → **0 hits**; `grep -rn "discovery_points" supabase/ src/`
→ **0 hits**. A database rebuilt from this repository would (a) let players discover stage-gated evidence
early, (b) ignore per-case discovery point values, and (c) allow `discover_detective_evidence` to brute-force
discovery without inspecting the scene.

### 3.3 `detective_area_hint_stage_guard_20261128` (20261128093917) — **real drift**

Recovered text = `CREATE OR REPLACE FUNCTION detective_use_hint(uuid)`, adding a `requires_stage_key`
filter to the **area-hint** evidence query (the text-hint path and the `max_hints`/`cooldown` logic are
unchanged from `0029`).

**Why it matters:** without it, an area hint can point at evidence belonging to a stage the player has not
unlocked — a content-spoiler leak, not a scoring bug.

### 3.4 `detective_case_public_media_20261128` (20261128100832) — **production-only storage object**

Recovered text (729 chars), verbatim:

```sql
-- Dedicated public images for published Detective scenes.
-- The existing story-originals and story-pieces buckets remain private and unchanged.
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES ('detective-case-assets','detective-case-assets',true,5242880,ARRAY['image/jpeg']::text[])
ON CONFLICT (id) DO NOTHING;

CREATE POLICY detective_case_assets_admin_upload
ON storage.objects FOR INSERT TO authenticated
WITH CHECK (bucket_id = 'detective-case-assets' AND public.has_permission('detective.manage'));
```

`grep -rn "detective-case-assets" supabase/ src/` → **0 hits**. A rebuilt database has **no cover-image
bucket**, so published Detective cases render without covers; and a rebuild would also fail any later
migration or policy that references the bucket.

### 3.5 `player_identity_and_detective_media` (20261128173717) — mostly superseded

Recovered text = 4 statements: `set_player_display_name`, `join_room`, `get_detective_case_catalog`,
`get_detective_session_payload`.

| Statement | Current status |
| --- | --- |
| `set_player_display_name` | re-captured verbatim by repo `0032` (applied 20261128173909, 2 minutes later) |
| `join_room` | re-captured verbatim by repo `0032` |
| `get_detective_case_catalog` | the hotfix version is a **reduced** payload (only `id…published_at`, no `scenes/stages/evidence/questions/best_score/completed/resume_session`); it was **superseded 2 minutes later** by `detective_published_media_catalog` (= repo `0033`), whose deployed body **does** contain the full payload (verified: `def_len = 2191`, contains `best_score`, `resume_session`, `scenes`, `stages`, `evidence`, `questions`) |
| `get_detective_session_payload` | **NOT VERIFIED** whether the hotfix body equals repo `0030`'s body — no diff was performed |

**Net drift from §29:** effectively none for the catalog (superseded by `0033`), none for identity
(`0032` copied it), and one open question (`get_detective_session_payload`). That is a much smaller
exposure than "an 8 115-character unrecorded migration" suggests — which is exactly why recovering the
statements was worth doing.

### 3.6 The four `ai_generation` entries (20261125*) — recovered

```sql
-- 20261125062407 grant_ai_generation_function_write_permissions
grant insert on table public.ai_generation_results to service_role;
grant update on table public.ai_generation_jobs to service_role;

-- 20261125062840 grant_ai_generation_job_write_permissions
grant insert, select on table public.ai_generation_jobs to service_role;
```

`normalize_ai_multiple_choice_options` and `mark_ai_draft_questions_ready` are both
`CREATE OR REPLACE FUNCTION public.create_ai_story_draft(uuid,uuid)`. Their only semantic difference is one
literal: the first writes `'published', false` when saving generated questions, the second writes
`'published', true`. The repo's `0011_content_studio.sql` has **neither** intermediate state; it has the
pre-fix version, so these four entries are the manual completion of `0011` in steps. They are Story-Puzzle
content-studio grants, unrelated to Detective Mode, and they explain why `0011` has no history row: its
content was applied by hand, in four recorded fragments, before history tracking started.

---

## 4. The `0034` compatibility question — answered, and the answer is "not compatible"

`0034_detective_scoring_integrity.sql` is verified **not applied** (`detective_lock_session` absent,
Phase 0.1 §5.1). The question asked here is different and more important: *would applying it be safe
against the definitions actually running in production?*

Because `0034` redefines whole functions with `create or replace`, it is safe only if its bodies contain
everything the deployed bodies contain. Comparing `0034` to the recovered production SQL:

| Function redefined by `0034` | Production body | `0034` body | Verdict |
| --- | --- | --- | --- |
| `detective_inspect` (0034:27) | hotfix 20261128093800 | `0021` body + session lock | **would DELETE 6 production behaviours** (§4.1) |
| `detective_use_hint` (0034:133) | hotfix 20261128093917 | `0029` body + session lock | **would DELETE the area-hint stage guard** |
| `submit_detective_answer` (0034:73) | pre-fix + key pre-check | pre-fix + key replay + lock | compatible (additive) |
| `detective_submit_verdict` (0034:172) | `0029`/`0030` body | same + lock | compatible (additive) |
| `detective_finish` (0034:194) | `0030` body (`def_len 3035`, no lock, no `v_bonus`) | same + session lock + `progress … for update` | compatible (additive) |
| `discover_detective_evidence` | hotfix 20261128093800 | **not redefined** | preserved |
| `get_detective_case_catalog` | `0033` | **not redefined** | preserved |

### 4.1 The six behaviours `0034` would silently remove from `detective_inspect`

| # | Production behaviour | `0034` |
| --- | --- | --- |
| 1 | `requires_stage_key` lock check on the **hit** path | absent |
| 2 | `requires_stage_key` gate on the **warm/cold** probe (prevents probing for stage-locked evidence) | absent |
| 3 | per-evidence `unlock_rule->'discovery_points'` scoring with `0..100` clamp | absent — falls back to `5 + (importance ≥ 4 ? 5 : 0)` |
| 4 | `p_x is null or p_y is null` → `invalid_point` | absent — NULL coordinates are written to `detective_inspections` |
| 5 | locked-hit response `{found:false, warm:false}` | `{found:false, locked:true}` (the client type still allows `locked?`, so this compiles but changes UI behaviour) |
| 6 | `on conflict (session_id, evidence_id, discovered_by) do nothing returning id` | `on conflict do nothing returning id` (equivalent in effect — a note, not a defect) |

Items 3 and 1 are **content-integrity regressions**: every case that sets explicit discovery points would
start scoring the old way, and stage-gated evidence would become discoverable early. Item 5 is a
**client-contract regression**.

**Verdict: FAIL.** `0034` must not be deployed as written. It must be rebased onto the recovered production
bodies. The rebase is mechanical and is specified, with line-by-line insertion points, in
`PHASE0_2_DETECTIVE_SCORING_DEPLOYMENT_PLAN.md` §3.

This is the single most consequential output of Phase 0.2: had `0034` been approved and pushed unchanged, it
would have *fixed* two scoring races while *reintroducing* two content-integrity defects that the team had
already fixed in production the same day.

---

## 5. Missing `0001`–`0011`: what actually happened, and what to do

### 5.1 Facts

* 11 repository files `0001_foundation` … `0011_content_studio` have **no** `schema_migrations` row.
* Their objects exist and are live: 86 relations in `public`, including `content_*`, `ai_generation_*`,
  `game_events`, `card_draws`, `score_ledger` (Phase 0.1 §1.4).
* The first recorded version is `20261125062407` (`grant_ai_generation_function_write_permissions`), whose
  SQL is a 2-line `GRANT` that can only make sense *after* `0011`'s tables exist.
* Therefore the timeline is: schema created **before** history tracking, then history tracking switched on
  mid-stream, then `0011`'s remaining bits applied as 4 small recorded fragments (§3.6).

**Confirmed:** this is not "migrations lost" but "history tracking started late". The repository is still the
best available description of that pre-history; the production objects are the ground truth.

### 5.2 Strategy — a **declared baseline**, never fabricated rows

Three rules:

1. **Never insert a `schema_migrations` row that the platform did not write.** Doing so would claim an
   execution that cannot be proven and would corrupt `supabase db push`'s diffing.
2. **Freeze the pre-history as a checked artifact.** Add `supabase/migrations/BASELINE.md` (documentation,
   not a migration) stating: versions `0001`–`0011` are *pre-history*; production is authoritative; the
   first version the CLI may apply on a fresh database is `0012`. Include the verification query in §5.3.
3. **Reproduce, don't replay.** For a fresh environment, the supported path is `supabase db dump` from
   production into a seed, or apply `0001`–`0011` **once** and then start the CLI's history at `0012`. Both
   produce a database that matches production *for the pre-history*; neither pretends a history row exists.

### 5.3 Verification queries for the baseline (read-only, no writes)

```sql
-- objects the pre-history must have produced (expect 0 rows)
select n.nspname||'.'||c.relname as missing
from (values ('public','questions'),('public','stories'),('public','rooms'),('public','teams'),
             ('public','team_game_states'),('public','score_ledger'),('public','game_events'),
             ('public','card_draws'),('public','content_assets'),('public','ai_generation_jobs'),
             ('public','profiles'),('public','user_roles'),('public','role_permissions')) v(nsp,name)
left join pg_class c on c.relname = v.name
left join pg_namespace n on n.oid = c.relnamespace and n.nspname = v.nsp
where c.oid is null;
```

Expected on production: **0 rows** (Phase 0.1 confirmed all are present). The same query run against a
freshly built database is the acceptance test for the baseline.

### 5.4 Same treatment for `0027`/`0028` (rows with no SQL)

`player_hosted_rooms` and `voice_chat_realtime` have history rows but `statements = '{}'`. Their repository
files exist and can be diffed against production object-by-object; treat them as "recorded but not stored"
and keep the repo files authoritative. **WARNING (Medium)** — a future `supabase db push` cannot compare them.

---

## 6. The ordering anomaly: `0031` → `0029`/`0030`

### 6.1 Facts

| Version | Applied at | Repository position |
| --- | --- | --- |
| `detective_revoke_truncate` (`0031`) | 2026-11-27 **14:16:46** | 31 |
| `detective_hybrid_foundation` (`0029`) | 2026-11-27 **17:00:00** | 29 |
| `detective_realtime_captain` (`0030`) | 2026-11-27 **17:01:00** | 30 |
| `detective_revoke_truncate_all` | 2026-11-27 **17:02:00** | *(none)* |

### 6.2 Is the out-of-order application harmful?

**No — verified by reading the recovered SQL.** `0031` contains only a `DO` block that loops over
`pg_class` for `relkind='r'` and `relname LIKE 'detective\_%'`, revoking `TRUNCATE`. It names **no table**,
so it is order-independent; running it at 14:16 revoked TRUNCATE on the tables that existed then, and the
17:02 re-run covered the ones `0029`/`0030` added. Net state is correct: 0/30 Detective tables grant
TRUNCATE (Phase 0.1 §2.2). **PASS on outcome, FAIL on record linearity.**

### 6.3 Why this matters beyond tidiness

A replay from scratch in repository order (`0029` → `0030` → `0031`) is also correct, because `0031`'s loop
is dynamic. So the file order is *already* replay-safe. The risk is purely historical: `supabase db push` on
a fresh database would produce a different `schema_migrations` shape than production has, and any future
"is production up to date?" comparison will disagree. Record the canonical order in `BASELINE.md` and stop
renumbering files — **do not** renumber `0031` to `0031b` or rewrite history.

---

## 7. Reconciliation plan (no fabrication, ordered)

| Step | Action | Evidence required | Risk |
| --- | --- | --- | --- |
| R1 | Recover all 9 unrecorded entries' SQL via the §1 query and commit them as **new** repository files with new version numbers (e.g. `0036_detective_inspection_stage_and_score_guard.sql`, `0037_detective_area_hint_stage_guard.sql`, `0038_detective_case_public_media.sql`, `0039_player_identity_and_detective_media.sql`, `0040_ai_generation_write_grants.sql`), each header stating the production version it reproduces | the `statements` text, verbatim | None — new files only, `create or replace` of already-live definitions |
| R2 | Verify each new file by diffing `pg_get_functiondef()` on production against the file's body | diff must be empty (modulo whitespace) | None (read-only) |
| R3 | Add `supabase/migrations/BASELINE.md` documenting pre-history `0001`–`0011`, the `0027`/`0028` empty-statement rows, and the canonical order (`0029`→`0030`→`0031`→`0032`→`0033`→`0034`→`0035`→…) | §5.3 query returning 0 rows on production | None |
| R4 | Do **not** insert any `schema_migrations` row by hand. If history must be made linear, do it only through the CLI on a **new, empty** environment | CLI-generated rows | Medium — never on production |
| R5 | Re-run the §5.3 object check against any rebuilt environment; only then claim "repo == production" | 0 rows | None |
| R6 | Treat `0031`'s early timestamp as accepted history; do not renumber | §6.2 | None |

**Do not** mark `detective_revoke_truncate_all` as a repo migration: it is byte-identical to `0031` and
adding it would make the repo apply the same loop twice.

**Do not** renumber or delete `0034`; rebase it (see the deployment plan).

---

## 8. Findings register

| ID | Finding | Expected | Actual | Class | Severity |
| --- | --- | --- | --- | --- | --- |
| P2-20 | Unrecorded migration SQL recoverable | lost | 29/31 rows retain full SQL in `statements` | **PASS** | — |
| P2-21 | `0001`–`0011` history | row per file | 0 rows, objects live (pre-history) | **FAIL** | High |
| P2-22 | 9 production-only entries | repo parity | 9 unrecorded; 5 Detective, 4 AI — **all recovered** | **FAIL** | High |
| P2-23 | `detective_inspect` stage guard / per-evidence points in repo | reproducible | **0 hits** for `requires_stage_key`/`discovery_points` | **FAIL** | **Critical** (affects `0034`) |
| P2-24 | `detective_use_hint` area-hint stage guard in repo | reproducible | absent from repo | **FAIL** | High |
| P2-25 | `detective-case-assets` bucket in repo | present | **0 hits** | **FAIL** | High |
| P2-26 | `0011` applied as 4 recorded fragments | single row | 4 `ai_generation` rows + no `0011` row | **WARNING** | Medium |
| P2-27 | `0027`/`0028` rows without SQL | SQL stored | `statements = '{}'` | **WARNING** | Medium |
| P2-28 | Out-of-order `0031` before `0029`/`0030` | linear | confirmed; harmless because the loop is dynamic | **WARNING** | Low |
| P2-29 | `0034` compatible with deployed bodies | no regression | would drop 6 behaviours from `detective_inspect` + 1 from `detective_use_hint` | **FAIL** | **Critical** |
| P2-30 | `get_detective_session_payload` hotfix vs repo `0030` | identical | not diffed | **NOT VERIFIED** | Medium |
| P2-31 | Whether a rebuilt-from-repo DB matches production | yes | no, until R1–R3 are done | **FAIL** | High |

**Totals: 1 PASS · 8 FAIL · 3 WARNING · 1 NOT VERIFIED.**

---

## 9. Bottom line

1. **Nothing is lost.** The five Detective/AI production-only migrations can be reproduced verbatim from
   `supabase_migrations.statements`. Phase 0.1's "NOT VERIFIED" for their content is now resolved.
2. **The real drift is semantic, not textual:** `requires_stage_key`, per-evidence `discovery_points`, the
   `evidence_not_inspected` rule and the `detective-case-assets` bucket exist **only** in production.
3. **`0034` is unsafe as written** — it is based on pre-hotfix code and would revert those behaviours.
4. **No history row may be fabricated.** The pre-history `0001`–`0011` is documented as a baseline, and
   history linearisation is only ever done by the CLI on a new environment.

**Nothing has been changed. Awaiting explicit approval before any repository or production action.**
