# PHASE 7 — Test report (Phase 0 baseline + fixes)

Date: 2026-11-28 · Commit audited: `2a37726` · Environment: this chat's cloud workspace, PostgreSQL 19 (embedded binaries, `initdb`/`pg_ctl`), Node 24, npm 11.

Everything below was executed. A result is only listed as passing if the command ran and exited successfully.

## 1. Environment

| Item | Value |
|---|---|
| Database | PostgreSQL 19.0, cluster on `127.0.0.1:55432`, database `t` (and `t_old` for the negative control) |
| Supabase stand-ins | `supabase/tests/stub_supabase_schemas.sql` (auth/storage schemas, `anon`/`authenticated`/`service_role`, `auth.uid()` reading `app.uid`) |
| Migrations applied | `0001` … `0034` in order |
| Seeds | `detective_blue_ring_heist`, `detective_clock_that_stopped`, `detective_missing_180`, `detective_blue_moonflower_seed`, `detective_room_307`, `tests/fixtures/hybrid_mini.sql` |
| Client tests | `npm ci`, `npm run typecheck`, `npx vitest run` |

`psql` is not installed and `sudo` is disabled here, so the suites were driven through a small Node runner (`pg`) that splits statements and stops on the first error — the same failure semantics as `psql -v ON_ERROR_STOP=1`.

## 2. Migration application

| Run | Result |
|---|---|
| `0001` … `0033` (before fix) | 0032 files OK, **0033 FAILED**: `invalid reference to FROM-clause entry for table "c"` |
| `0001` … `0033` (after fix), then seeds | all OK |
| `0001` … `0034` + seeds | all OK |

## 3. Detective SQL suites (end-to-end case playthroughs)

| Suite | Before 0034 | After 0034 |
|---|---|---|
| `supabase/tests/detective_case_packs.sql` (5 packs: publish → tap every hotspot → answer every question → finish → no answer leakage) | PASS | PASS |
| `supabase/tests/detective_hybrid.sql` (14 hybrid checks: lab, confrontations, verdict, captain rule, live topic) | PASS | PASS |
| `supabase/tests/detective_room_307.sql` (timeline reveal + full playthrough) | PASS | PASS |
| `supabase/tests/detective_concurrency.sql` (new) | **FAIL** — `overlapping discovery scored 2 time(s) for 20 points` | **PASS** |

The negative control matters: the new suite was run against `t_old` (migrations `0001`–`0033`, i.e. the code being fixed) and it failed with the reproduced defect; on `t` (`0034`) it passes. The test therefore detects a regression instead of merely passing.

The concurrency suite uses `dblink` to hold one transaction open while a second connection touches the same hotspot/question, which is what makes the race deterministic.

## 4. Adversarial probes (real functions, real concurrency)

| Probe | Before fixes | After fixes |
|---|---|---|
| 10 concurrent `detective_inspect` on one hotspot | 1 row, 1 event, +10 (a *later* deterministic interleaving produced 2 events / +20) | 1 row, 1 event, second call `{already:true}` |
| Overlap A-open / B-blocked discovery | 2 `DISCOVERY` events, score 20 for a 10-point clue | 1 event, score 10 |
| 6 concurrent `submit_detective_answer` (3 unique keys + 3 identical keys) | 4 submissions, 4 events, +40; same-key requests returned a raw unique-constraint error | 1 submission, 1 event; late request returns `{duplicate:true, submission_id:<original>}` |
| Retry with the same key after success | unique-violation | same `submission_id`, `duplicate: true`, no new event |
| `get_detective_session_payload` / `detective_report` / `get_detective_investigation` on another user's session | — | `session_forbidden` |
| Outsider `get_detective_session_payload` / `detective_inspect` on a cooperative party session | — | `session_forbidden` |
| Party member `detective_submit_verdict` | — | `captain_only` |
| `start_detective_session` for a second user | — | new session (no hijack); SOLO resume is scoped to `created_by` |

## 5. Grants and RLS probes

| Probe | Result |
|---|---|
| `information_schema.role_table_grants` where privilege = `TRUNCATE` and grantee ∈ {anon, authenticated} | **0 rows** (after 0034; 0031 already covered `detective_%`) |
| `has_function_privilege('authenticated','public.apply_score(uuid,text,int,uuid,uuid,text)','execute')` | `false` |
| `has_table_privilege('authenticated','public.detective_solutions','select')` | `false` |
| `has_table_privilege('authenticated','public.detective_evidence_relations','select')` | `false` |
| Answer-key tokens (`answer_key`, `admin_explanation`, `truth_status`, `public_reveal`) in the player payload | absent (asserted by `detective_case_packs.sql`) |

These results describe the **migrations applied to a clean database**. The production database was not reachable from this environment and was not modified.

## 6. Client checks

| Command | Result |
|---|---|
| `npm ci` | exit 0 |
| `npm run typecheck` (`tsc --noEmit`) | exit 0, no diagnostics |
| `npx vitest run` | **21 files, 148 tests, all passing** (includes `casePack.test.ts`, `hotspotGeometry.test.ts`, `validation.test.ts`, `hybrid.test.tsx`) |

## 7. Not run here (reported as gaps, not passes)

| Check | Reason |
|---|---|
| `lifecycle_and_security.sql`, `rules_overrides.sql`, `rules_frozen_when_published.sql`, `rooms_lifecycle.sql`, `game_engine.sql`, `content_import_security.sql`, `player_hosted_rooms.sql`, `voice_chat_policies.sql` | depend on `psql` meta-commands (`\gset`, `\set`) and on fixtures created by the first of them; no `psql` binary and no root in this environment |
| Supabase Realtime delivery / private channel authorisation | requires a live Supabase project |
| Production DB state (grants, policies, applied migrations) | no read-only production access in this environment; must not be inferred |
| Android APK build / install | no Android SDK/emulator here |
| Cloudflare Pages deploy | not requested, and deployment is behind the approval gate |

## 8. How to reproduce

```sh
# with a Postgres superuser available
sh supabase/tests/run_all.sh t
sh supabase/tests/run_detective.sh t     # now includes detective_concurrency

npm ci && npm run typecheck && npx vitest run
```

`run_detective.sh` expects `run_all.sh t` to have prepared the database and a `SUPER_ADMIN` test user.
