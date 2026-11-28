# PHASE 7 — Detective Mode audit (current state, measured)

Date: 2026-11-28 · Repository: `MahmouddFouadd/Puzzle-Game` @ `2a37726` (`fix: complete published detective case media`)
Branch of this audit: `freebuff/6d6e50c4b44bec44416cd770` · Scope: **Detective Mode only** (Story Puzzle and Bakasa untouched).

This is Phase 0 of the master prompt: inspect first, measure, and report. Nothing here is deployed, published or migrated to production.

## 0. How this audit was produced (what is actually verified)

| Check | How | Result |
|---|---|---|
| All migrations apply from scratch | PostgreSQL 19 (local embedded binaries), `stub_supabase_schemas.sql` then `0001…0034` in order | **0001–0032 OK, 0033 FAILED** before the fix; all OK after |
| Detective SQL suites | same DB, seed packs + `detective_case_packs.sql`, `detective_hybrid.sql`, `detective_room_307.sql` | all pass (before and after the fixes) |
| New concurrency suite | `supabase/tests/detective_concurrency.sql` (two real connections through `dblink`) | **FAILS on `0033`-only schema** (`overlapping discovery scored 2 time(s) for 20 points`), **passes with `0034`** |
| Adversarial probes | Node + `pg` with several concurrent connections against the real functions | duplicate scoring reproduced, then fixed and re-measured |
| Grant/RLS probes | `has_table_privilege`, `has_function_privilege`, `information_schema.role_table_grants` | TRUNCATE absent, `apply_score` not executable, answer-key tables not readable by `authenticated` |
| Frontend | `npm ci`, `npm run typecheck`, `npx vitest run` | typecheck clean, **148/148 tests pass** |

**Not verified here, and therefore not claimed:** the production Supabase database (`zrbvgtqspekxrnnzegwh`) state, the Supabase Realtime service end to end, Cloudflare Pages deployment, Android/APK on a device, and the four core (non-detective) SQL suites — those need `psql` meta-commands (`\gset`) that this environment cannot run.

## 1. Headline findings

| # | Severity | Finding | Status in this branch |
|---|---|---|---|
| F1 | **CRITICAL** | `detective_inspect` awarded discovery points after `insert … on conflict do nothing` without checking whether it inserted. Two overlapping taps on one hotspot scored the same clue twice (measured: 1 discovery row, 2 `DISCOVERY` events, **+20 points** for a 10-point clue). | **Fixed** in `0034`, regression test added |
| F2 | **CRITICAL** | `submit_detective_answer` was check-then-insert. Concurrent retries with different idempotency keys produced **4 submissions and 4 score events** for one question; retries with the *same* key surfaced a raw `duplicate key value violates unique constraint` instead of an idempotent replay. | **Fixed** in `0034` (session lock + replay by key), tested |
| F3 | **HIGH** | `supabase/migrations/0033_detective_published_media_catalog.sql` is not valid SQL (`UPDATE … FROM LATERAL` cannot reference the target table alias). Any fresh/staging database fails at 0033, so `get_detective_case_catalog()` would never exist there. | **Fixed** (correlated subquery); applies cleanly |
| F4 | **HIGH** | 7 of the 12 `question_type` values have no grading rule and no UI: `MULTIPLE_SELECT`, `EVIDENCE_IDENTIFICATION`, `EVIDENCE_COMPARISON`, `EVENT_ORDERING`, `SUSPECT_SELECTION`, `CONTRADICTION_IDENTIFICATION`, `CONFIDENCE` are graded as free-text equality and rendered as a text box. | Open — plan below |
| F5 | **HIGH** | Admin Detective Studio cannot author a case: it creates a case, adds scenes, and edits hotspot boxes. No suspects, statements, questions, hints, timeline, lab procedures, confrontations, verdict criteria, assets upload, JSON/ZIP import, preview, or import history. Packs are imported by a CLI script only. | Open — plan below |
| F6 | **MEDIUM** | Evidence board is evidence↔evidence only (`detective_board_links`), no suspect/event/hypothesis nodes and no notes — Phase 1 of the earlier prompt is not built. | Open — plan below |
| F7 | **MEDIUM** | `detective_use_hint` and `detective_finish` computed counts/bonuses before writing, so overlapping calls could exceed `max_hints` or award `LINK_BONUS` twice. | **Fixed** in `0034` |
| F8 | **LOW** | Documentation contradicted the repository: `docs/detective-hybrid/PHASES_2_6_REPORT.md` says 0029/0030 are "not applied yet", while 0033 (later media fix) is present and the site is live. Production migration state must be read, not inferred. | Open — needs read-only production check |

## 2. Feature matrix

Classification: **IMPLEMENTED** / **PARTIALLY_IMPLEMENTED** / **MISSING** / **BROKEN** / **NEEDS_VERIFICATION**.

### Security & data integrity

| Feature | Current state | Existing implementation | Missing | Risk |
|---|---|---|---|---|
| Answer keys / solutions hidden | IMPLEMENTED | `detective_solutions`, `detective_evidence_relations`, `admin_explanation*` are staff-only; player data only via `security definer` RPCs. `detective_case_packs.sql` asserts no `answer_key`/`truth_status`/`public_reveal` in the payload. | — | Verified by suite |
| `apply_score` abuse | IMPLEMENTED | `apply_score` revoked from `public, anon, authenticated` (0008); only RPCs call it | — | Verified with `has_function_privilege` = false |
| TRUNCATE privileges | IMPLEMENTED (schema) | 0031 revokes on `detective_%`; **0034 now revokes on every `public` table** | Production grant state unverified | Production may still differ from migrations |
| RLS / no direct table access | IMPLEMENTED | runtime tables `revoke all` from `anon, authenticated`; staff policies use `has_permission('story.manage')` | — | Locally verified |
| Session isolation (user↔user) | IMPLEMENTED | `detective_session_version` = creator ∨ room member ∨ active party member | — | Probe: `session_forbidden` for payload/report/investigation |
| Party isolation (team↔team) | IMPLEMENTED | `detective_party_members` + `detective_shared` | — | Probe: outsider forbidden, member allowed |
| Captain enforcement | IMPLEMENTED | `detective_is_captain` checked inside `detective_submit_verdict` / `detective_finish` (0030) | — | Probe: member → `captain_only` |
| Idempotent discovery | **BROKEN → FIXED** | unique `(session,evidence,discovered_by)` + `returning` check | — | F1 |
| Idempotent answers | **BROKEN → FIXED** | per-key replay + session lock | — | F2 |
| Hint limits / cooldown | **BROKEN → FIXED** | serialised check + insert | — | F7 |
| Finish bonus exactly once | **BROKEN → FIXED** | session lock + `for update` on progress | — | F7 |

### Gameplay

| Feature | Current state | Existing implementation | Missing | Risk |
|---|---|---|---|---|
| Briefing, scenes, zoom/pan, tap-to-find | IMPLEMENTED | `DetectiveSession.tsx`, `SceneViewer.tsx`, server-validated `detective_inspect` | — | — |
| Evidence inventory, notebook, statistics | IMPLEMENTED | `detective_discoveries`, payload | — | — |
| Stages & unlocking | IMPLEMENTED | `detective_stages`, `detective_stage_unlocked` | — | — |
| Questions | PARTIALLY_IMPLEMENTED | 5 types graded/rendered: MCQ/option_id, TRUE_FALSE, EVIDENCE_RELATIONSHIP, SHORT_TEXT/FINAL_CONCLUSION | 7 types (F4) | Cases using them score nonsensically |
| Forensic lab (request → pending → report) | IMPLEMENTED | `detective_lab_procedures/requests`, `detective_lab_request`, `LabPanel.tsx` | Duplicate-request idempotency is enforced by PK (verified by code, not by a test) | — |
| Interrogation / confrontation | IMPLEMENTED | `detective_confrontations`, `detective_confront`, `InterrogationPanel.tsx` | Conditional dialogue branches (truthful/evasive/…) from the later prompt | — |
| Evidence board | PARTIALLY_IMPLEMENTED | `detective_board_link`, `Board.tsx` (71 lines) | Suspect/event/hypothesis nodes, notes, timeline lane (F6) | — |
| Structured accusation + graded resolution | IMPLEMENTED | `detective_verdict_criteria/verdicts`, `detective_grade_verdict`, `VerdictPanel.tsx`, `ResolutionPanel.tsx`; correctness only after finishing | — | — |
| Hints (levelled, penalty, cooldown) | IMPLEMENTED | `detective_use_hint` (0029 + 0034) | — | — |
| Team sync | IMPLEMENTED | Realtime "changed" pings on private topic `detective:<session>` + 4 s polling fallback + backoff (`useInvestigation.ts`) | Realtime itself unverified without a live project | Ping carries no data, so no leak path |
| Reconnect / resume | IMPLEMENTED | `start_detective_session` resumes; payload re-fetch | — | — |

### Content & admin

| Feature | Current state | Existing implementation | Missing | Risk |
|---|---|---|---|---|
| Published catalog | IMPLEMENTED (after F3 fix) | `get_detective_case_catalog()` (0033) | — | Broken on any DB where 0033 failed |
| Case pack v2 parser/validator | IMPLEMENTED | `scripts/detective-pack-lib.mjs`, `CASE_PACK_V2.md` | — | — |
| Pack importer | PARTIALLY_IMPLEMENTED | `scripts/detective-pack-to-sql.mjs` emits idempotent DRAFT SQL | ZIP import, asset upload, duplicate detection by checksum, import history, rollback (F5) | CLI-only, operator error prone |
| Admin studio | PARTIALLY_IMPLEMENTED | create case, add scene, `HotspotEditor` (draw/move/resize boxes) | everything else (F5) | Cannot produce a playable case without SQL |
| Preview / validation panel | PARTIALLY_IMPLEMENTED | `publish_detective_case` runs `validate_detective_case` and refuses invalid cases | Admin UI preview, per-error messages | — |
| Localization ar/en | PARTIALLY_IMPLEMENTED | bilingual columns everywhere, `LangToggle`, RTL | English fallbacks in some admin strings ("Add scene", "Reveal") | Cosmetic |
| Reports / exports | IMPLEMENTED | `detective_report`, `detective_resolution`, `DetectiveReport.tsx`, Excel export in reports | Board hypotheses in the report | — |

## 3. Defect evidence (reproduced, then re-tested)

### F1 — duplicate discovery scoring

Code path before the fix (`0021`, unchanged by 0029/0030):

```sql
insert into detective_discoveries(...) values (...) on conflict do nothing;
v_points := 5 + case when e.importance >= 4 then 5 else 0 end;
v_score := detective_add_score(p_session, 'DISCOVERY', v_points);
```

Deterministic repro: connection A opens a transaction and taps the hotspot; connection B taps the same hotspot and blocks on the unique index; A commits; B resumes with the stale `v_found` it computed before blocking, ignores the conflict, and adds points again.

Measured before the fix: `events: [DISCOVERY 10, DISCOVERY 10]`, `score: 20`, `discovery_rows: 1`.
Measured after the fix: second call returns `{found:true, already:true}`, one event, `score: 10`.

Fix: `insert … returning id into v_disc`, `if v_disc is null then return already end if;`, plus a session-level lock so the "already found" check and the insert cannot interleave.

### F2 — duplicate answers / non-idempotent retries

Before: 6 concurrent submissions of one question, 3 different keys and 3 identical keys → **4 submission rows, 4 `DETECTIVE_ANSWER` events, +40 points**. The same-key requests returned `duplicate key value violates unique constraint "detective_submissions_idempotency_key_key"` — a 500-class error for what is a normal retry.

After: 1 submission, 1 event; the late request returns `{duplicate:true, submission_id:<original>}`; a retry with the same key returns the stored result; a different payload under the same key raises `idempotency_conflict`.

Fix details in `0034`:
1. `detective_lock_session(p_session)` — `detective_sessions … for update` at the start of every mutating RPC (inspect, answer, hint, verdict, finish). Lock order is always session → progress → verdict.
2. Answer: look up `idempotency_key` first, verify `(session, question, submitted_by, payload)` and replay.
3. Discovery: award points only for the row this call inserted.

### F3 — migration 0033

```
FAIL 0033_detective_published_media_catalog.sql: invalid reference to FROM-clause entry for table "c"
```

`UPDATE public.detective_cases c SET … FROM LATERAL (… where v.case_id = c.id …)` — PostgreSQL does not allow `LATERAL` in an `UPDATE … FROM` to reference the target table. Replaced with a scalar subquery plus an `EXISTS` guard so the statement is still a no-op when a published case has no scenes. `get_detective_case_catalog()` is unchanged.

Because this file could not have applied anywhere, it was corrected in place rather than superseded — a "corrective migration" would still leave every fresh environment broken at 0033. If production *did* apply an equivalent hand-written hotfix, `0033` is idempotent and safe to re-run.

### F7 — hint/finish races

`detective_use_hint` read `count(*)` and `max(created_at)` and then inserted, so two overlapping calls both saw "under the limit". `detective_finish` read `bonus_awarded` without locking, so two overlapping finishes could both award `LINK_BONUS`. Both now take the session lock; `finish` also locks the progress row before reading `bonus_awarded`.

## 4. Documentation contradictions

| Document | Claim | Reality |
|---|---|---|
| `docs/detective-hybrid/PHASES_2_6_REPORT.md` | "Production database: migrations 0029/0030 are not applied yet" | 0033 exists (a later fix), so at least one later deployment happened. Cannot be resolved without a read-only production query — do not repeat the claim. |
| Same document | "Board: suspect/event nodes are not built (see limitations)" | Still true (F6). |
| `docs/detective-hybrid/CASE_PACK_V2.md` | "Importer now refuses a pack that fails validation" | True for the CLI; the admin studio has no importer (F5). |
| `docs/PROJECT_STATUS.md` / `docs/SECURITY_AUDIT.md` | Pre-Detective baselines | Not re-validated here; treat as historical. |

## 5. Remaining risks (unverified, not defects)

1. **Production schema drift.** Every statement about grants, RLS and migrations in this document is about the files in this repository applied to a clean database. The live project may carry extra grants (the previously reported "19 tables with TRUNCATE") or missing migrations.
2. **Realtime delivery.** Triggers and the `realtime.messages` receive policy exist; actual delivery, private-channel authorisation and duplicate events need a live project and two devices.
3. **Android.** No APK was built or installed here.
4. **Core suites.** `lifecycle_and_security.sql` and the suites that depend on its fixtures use `psql` `\gset`; they were not run in this environment, so Story Puzzle/Bakasa regression is **not** re-proven by this audit (no code in those paths was touched).

## 6. Recommended order of work (next increments)

**Priority 1 — close the remaining integrity gaps (small, testable)**
1. Add the missing `unique (session_id, question_id, submitted_by)` index after checking production for duplicates (needs approval: it can fail on dirty data).
2. Lab request / confrontation: add the same session lock so concurrent requests cannot double-award (today the PK prevents the row, not the points).
3. A read-only production check of grants, `pg_policies` and `supabase_migrations.schema_migrations`.

**Priority 2 — the 7 unsupported question types**
Server: one grading rule per type (set equality for `MULTIPLE_SELECT`, sequence similarity for `EVENT_ORDERING`, id equality for `SUSPECT_SELECTION`/`EVIDENCE_IDENTIFICATION`, pair matching for `EVIDENCE_COMPARISON`, id+reason for `CONTRADICTION_IDENTIFICATION`, threshold for `CONFIDENCE`). Client: an editor per type. Validator: reject a question whose `answer_key` does not match its type.

**Priority 3 — Admin Studio (F5)**
Sections in the existing editor (case, scenes, evidence, suspects, questions, lab, confrontations, timeline, verdict, hints), asset upload to Storage with a stable asset id, JSON **and** ZIP import that reuses `detective-pack-lib.mjs` (never a second parser), preview that calls the same payload RPCs, import history keyed by pack checksum, draft-only, never auto-publish.

**Priority 4 — Board (F6)** suspect/event/hypothesis nodes, notes, deferred correctness.

**Priority 5 — final report polish, mobile pass, full regression, release readiness.**

Each increment: migration + SQL test + vitest + typecheck + build, then a single merge. No production migration, publish or deploy without explicit approval.

## 7. Files changed by this audit

| File | Change |
|---|---|
| `supabase/migrations/0033_detective_published_media_catalog.sql` | fixed invalid `UPDATE … FROM LATERAL` (F3) |
| `supabase/migrations/0034_detective_scoring_integrity.sql` | new: session lock, idempotent discovery/answer/hint/verdict/finish, TRUNCATE revoke on all public tables (F1, F2, F7) |
| `supabase/tests/detective_concurrency.sql` | new regression test (dblink, two real connections) |
| `supabase/tests/run_detective.sh` | runs the new suite |
| `docs/detective-evolution/*.md` | this audit and its evidence reports |

No frontend file, no table, no policy and no published case was changed.
