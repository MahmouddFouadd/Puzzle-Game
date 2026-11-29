# Phase 0.9 — Test Evidence

Every result below was produced in this session on branch `phase-0.9/engineering-remediation` at base `b53e174`. Where a check could not run, that is stated as **NOT RUN** — never as passed.

Environment: Linux sandbox, PostgreSQL **16.16** on `127.0.0.1:5433` (local harness, `micromamba`), PostgREST **12.2.3** on `127.0.0.1:3999`, Node **v24.22.1**, npm install tree from `package-lock.json`. Logs retained in `.verify-tools/logs/v09/`.

---

## 1. SQL Stage 1 — migrations + 8 general suites

```
sh supabase/tests/run_all.sh ci_test        → exit 0
```
* 8/8 suites: `lifecycle_and_security`, `rules_overrides`, `rules_frozen_when_published`, `rooms_lifecycle`, `game_engine`, `content_import_security`, `player_hosted_rooms`, `voice_chat_policies`
* **134 assertions** (129 `ok` + 5 `PASS`)
* 31 expected denials (unchanged from Phase 0.7/0.8)

## 2. SQL Stage 2 — Detective seeds + 5 suites

```
sh supabase/tests/run_detective.sh ci_test  → exit 0
```
* `detective_case_packs`, `detective_hybrid`, `detective_room_307`, `detective_concurrency`, **`detective_grading_contract` (new)**
* **39 assertions** (23 `ok` + 16 `PASS`) — was 30 with four suites; the new suite contributes 9
* New suite output:
  ```
  ok grading-contract fixture published
  ok investigation payload never exposes answer keys
  ok all five structured types graded server-side (+10 each, one event each)
  ok MULTIPLE_SELECT and EVIDENCE_COMPARISON ignore answer order
  ok duplicate answers replay the first result without a new event
  ok client-supplied correctness/score fields are ignored
  ok 10 malformed/partial payloads are graded incorrect without SQL errors or extra events
  ok answers from a non-member session are refused
  ok unknown questions are rejected
  ```
* **Counter-evidence that the suite detects the real bug:** before the `0036` fix the same suite failed with
  `ERROR: column "t.n" must appear in the GROUP BY clause or be used in an aggregate function` at the first `EVENT_ORDERING` answer.

## 3. Migration privilege assertions — isolated database

```
sh supabase/tests/run_migration_checks.sh mig   → exit 0
```
```
##### migrations applied
##### precondition: 172 TRUNCATE grants present before 0039
##### 0039 re-applied
ok 0039: no anon/authenticated TRUNCATE grant survives on any public table
ok 0039 removes TRUNCATE only; SELECT/INSERT/UPDATE/DELETE are untouched
ok every public table has row level security enabled
ok 86 public tables after 0001-0040
ok apply_score and detective_lock_session are not client-executable
ok join_room and submit_detective_answer remain callable by authenticated
ok 0037: (session, question, submitted_by) is unique
ok 0035: detective-case-assets bucket exists and is public
ok 0039 left function privileges exactly as 0036/0038 set them
##### migration privilege checks passed
```
The **172 → 0** transition is what makes this non-vacuous: on a bare local PostgreSQL there is no TRUNCATE grant, so the runner first reproduces Supabase's default client grants.

## 4. All seven CI audit gates

```
bash .verify-tools/audit.sh   → expected denials 31 · stage1_assertions=134 stage2_assertions=30 · AUDIT_STATUS=0
```
(Reported counts mirror the Phase 0.8 gate script; the phase-0.9 stage-2 total including the new suite is 39, shown in §2.)

## 5. PostgREST JWT matrix

```
node .verify-tools/http_tests.mjs   → SUMMARY total=38 passed=38 failed=0   (exit 0)
```
Run against a freshly rebuilt `http_test` database carrying all 40 migrations plus `0039` re-applied.

## 6. Front-end

| Check | Command | Result |
| --- | --- | --- |
| TypeScript | `npx tsc --noEmit` | exit 0, no output |
| Unit tests | `npx vitest run` | **22 files / 178 tests / 0 failed** (was 21 / 148) |
| Production build | `npm run build` | exit 0, `dist/` produced; pre-existing chunk-size warning only (index ~921 kB, exceljs ~938 kB — unchanged from 0.7) |
| Dependency audit (prod) | `npm audit --omit=dev` | **2 moderate** (was 9: 1 critical, 1 high, 7 moderate) |
| Dependency audit (all) | `npm audit` | 12 (9 moderate, 1 high, 2 critical) — all dev/test toolchain except the 2 above |
| `tar` resolution | `npm ls tar` | `@capacitor/cli@6.2.3 └── tar@7.5.24` |
| `tar` functional check | `tar.extract({file,cwd})` on a real tarball | `EXTRACT_OK hi` |

## 7. Repository / git checks

| Check | Result |
| --- | --- |
| `git diff --stat` | 12 files, +345 / −153 |
| `git check-ignore` (19 paths) | 18 ignored; `.env.example` intentionally visible |
| Signing material in history | NONE |
| Tokens / private keys in tracked files | NONE |
| `.env` files tracked | only `.env.example` |
| YAML parse (`cloudflare-pages-staging`, `sql-tests`, `cloudflare-pages-production`) | all OK |

## 8. Android

| Check | Result |
| --- | --- |
| `version.properties` parses; `VERSION_CODE=1`, `VERSION_NAME=1.0.0` | PASS (Node replicate of the Gradle regex: `codeOK=true nameOK=true`) |
| No hard-coded `versionCode`/`versionNumber` literals remain in `android/app/build.gradle` | PASS |
| No `1.0.0` in `AndroidManifest.xml` / `variables.gradle` | PASS |
| Application ids / flavors / signing wiring unchanged | PASS (by inspection) |
| **Gradle configuration** | **NOT RUN** — no JDK (`java: command not found`) |
| **Debug APK build** | **NOT RUN** — no Android SDK (`ANDROID_HOME` unset) |
| **Release build / signing** | **NOT RUN** — no SDK and no keystore secrets |
| APK install / launch | **NOT RUN** — no device |

## 9. Manual tests — **NOT PERFORMED**

No browser session, no device, no human walk-through was performed in this phase. Specifically **not** verified: admin login and RBAC on a real Supabase project, story publish flow, Detective Studio create/publish, asset rendering from the public bucket, player join/rejoin through PostgREST, Realtime synchronisation, Arabic RTL / English LTR layouts, responsive breakpoints, Android install/login/navigation, Pages rollback rehearsal.

The checklist for those is `docs/release/PHASE_0_9_STAGING_SMOKE_TEST.md` (R1–R22). It is the *plan*, not a record of results.

## 10. Not run for policy reasons

| Item | Why |
| --- | --- |
| Any migration against production or staging | forbidden in this phase |
| `supabase db push` | unsafe by design (version mismatch) |
| `npx convex`, Cloudflare deploy, APK publication | forbidden / no credentials |
| Reading GitHub Actions secrets | cannot be read; only names were inspected |
| Secret rotation | nothing was found to rotate |
