# Phase 0.9 — Release Decision

**Branch:** `phase-0.9/engineering-remediation` (from `b53e174`) · **HEAD:** `b53e174` with uncommitted changes
**Date:** 2026-11-29

> ## Decision: **CONDITIONAL — USER ACTION REQUIRED**
> All remediation that can be done safely and locally is **done and verified**. The branch is ready for a staging deploy; it is **not** ready to be pushed to `main`, because `main` is the production deploy trigger and three prerequisites are still outside engineering's control: a staging environment, PITR confirmation, and approval to apply Package B.
>
> Production remains **NO-GO** until the conditions in §H are closed.

---

## A. Engineering status — every Phase 0.8 issue

| # | Phase 0.8 issue | Status now | Evidence |
| --- | --- | --- | --- |
| 1 | Client sends structured answers the production grader does not support | **FIXED AND VERIFIED** (in the artefact; not deployed) | `0036` corrected + `detective_grading_contract.sql`, 9/9 assertion blocks |
| 2 | `0036` implements the missing grading | **FIXED AND VERIFIED** — it did **not** work for `EVENT_ORDERING` (raw `42803`) and had no malformed-input guards | suite reproduced the error before the fix, passes after |
| 3 | `0037` must ship with `0036` | **DOCUMENTED** — order enforced in the runbook and staging guide | constraint assertion in `migration_privileges.sql` |
| 4 | `0040` fixes `join_room` rejoin | **VERIFIED (local)** — unchanged by this phase | `rooms_lifecycle` + HTTP 38/38 |
| 5 | `supabase db push` unsafe | **DOCUMENTED / PROHIBITED** — never executed | runbook §0, staging guide §0/§5 |
| 6 | No verified staging environment | **BLOCKED** — guide + workflow prepared, nothing created | `PHASE_0_9_STAGING_SETUP_GUIDE.md` |
| 7 | PITR / backup unconfirmed | **REQUIRES USER ACTION** | runbook §1 |
| 8 | Pages rollback undocumented | **FIXED** (documented, unrehearsed) | runbook §5 |
| 9 | `npm audit` critical/high (`tar`) + runtime `react-router` | **FIXED AND VERIFIED** — prod surface 9 → 2 moderate | `PHASE_0_9_SECURITY_FINDINGS.md` |
| 10 | Android version hard-coded | **FIXED BUT NOT FULLY VERIFIED** — no JDK/SDK to compile | `android/version.properties` |
| 11 | Keystore formats not ignored | **FIXED AND VERIFIED** | `git check-ignore` 18/19 (`.env.example` intentionally visible) |
| 12 | `project.zip` (516 MB) at risk of being committed | **FIXED AND VERIFIED** — now ignored, still on disk, never staged | `git status` clean of it |
| 13 | Suites re-grant TRUNCATE, masking `0039` | **FIXED AND VERIFIED** — isolated runner, 172 → 0 grants, wired into CI | `migration_privileges.sql`, `run_migration_checks.sh` |
| — | **New:** Detective Studio has no asset uploader | **NOT APPLICABLE / product gap** | `grep storage.from src` → only `story-originals` |

Two Phase 0.8 statements are corrected here: the Detective asset bucket is **`detective-case-assets`**, not `detective-cases`; and the smoke test cannot upload case art because no uploader exists.

---

## B. Security status

| Finding | Severity | Exposure | Action |
| --- | --- | --- | --- |
| `react-router` open redirect (GHSA-wrjc-x8rr-h8h6) | moderate | Was latent — no user-controlled path reached `navigate` | **Fixed**: v7.18.7 + tested `safeNav` guard |
| `react-router` `deserializeErrors` (GHSA-337j-9hxr-rhxg) | moderate | No SSR in this app | **Fixed** by the same upgrade |
| `tar` (13 advisories, 1 critical) | critical | Build-time only, via `@capacitor/cli` | **Fixed**: dev-only CLI + `tar@7.5.24`, extraction verified |
| `uuid` via `exceljs` | moderate | **Unreachable** — exceljs calls `uuid.v4()` without a buffer | **Accept** (approval) |
| `vitest`/`tinypool` | critical | Dev/test only; UI server never started | **Accept for now**, separate upgrade task (approval) |
| `vite` | high | Dev server only; not shipped | Same |
| `glob`/`minimatch`/`rimraf`/`esbuild` | moderate | Tooling only | Same |
| `wrangler-action@v3` mutable tag holding the Cloudflare token | supply chain | Production deploy path | **REQUIRES APPROVAL** to pin (would modify the release path) |

Secrets: no keystore, private key, JWT or `.env` value exists in the working tree or anywhere in history. Nothing to rotate.

---

## C. Database status

* **No production migration was applied.** No connection to any Supabase project was made in this phase.
* **No SQL write of any kind reached a remote database.** The only PostgreSQL touched is the local disposable harness (`127.0.0.1:5433`).
* **`supabase db push` was not run**, and the repository now documents why it must never be.
* `0036` was edited in place: it is applied **nowhere** (production runs `0001–0033` plus the 2026-11-28 hotfixes), all its functions are `create or replace`, and the file's header records the change. Package B remains five files: `0035 → 0036 → 0037 → 0038 → 0039`.
* Local state verified after the change: Stage 1 134 assertions, Stage 2 39 assertions, migration privilege checks 9/9, PostgREST 38/38.
* **Not verified:** real Supabase Storage policies, real Realtime, real PostgREST role grants — all still need staging.

---

## D. Deployment status

* **No Cloudflare Pages deployment occurred.** No workflow was dispatched; nothing was pushed, so the `push: main` trigger never fired.
* The production workflow was **not modified** in any way — trigger, guard, concurrency, command and secrets are exactly as audited.
* One **new** workflow was added: `cloudflare-pages-staging.yml`. It is manual-only, skipped on `refs/heads/main`, deploys `--branch=staging`, and reads only `STAGING_*` secrets. It cannot publish production and has never run.
* Rollback procedure is documented; **never rehearsed** (needs dashboard access).

---

## E. Android status

| Item | Status |
| --- | --- |
| Version single source of truth | **Implemented** (`android/version.properties`), statically verified |
| `versionCode` / `versionName` | `1` / `1.0.0`, read by Gradle with validation |
| Debug build executed | **NO** — no JDK and no Android SDK in this environment |
| Release build executed | **NO** — no SDK, and no keystore secrets available |
| APK signed / published | **NO** — nothing was signed, uploaded or distributed |
| Signing configuration | Unchanged: env-var only, no secret in the repo, debug builds work without any signing material |
| Installability / compatibility | **NOT VERIFIED** |

---

## F. Git status

| Item | Value |
| --- | --- |
| Current branch | `phase-0.9/engineering-remediation` |
| Base / HEAD SHA | `b53e17470c6643b9563d15bd2485edca2e4806a9` (no commit was made) |
| Working tree | 12 modified tracked files, +345/−153; 12 untracked new files (see report §2) |
| `origin/main` | `7f1e472db2d70c8d48f0394593617f35592dfb95` — unchanged, still an ancestor of the base |
| Push | **none** |
| Branch deleted / rewritten | **none** — no branch was created remotely, deleted or rebased |
| Staging area | nothing staged; no `git add` was run |
| `project.zip` | ignored, preserved on disk, never staged |
| Backup | `backup/phase0.9-20261129T113145Z/` — SHA-256 verified 3/3 |

Nothing is committed, per the instruction to report the SHA without committing.

---

## G. Staging readiness

| Resource | Status |
| --- | --- |
| Supabase staging project | **REQUIRES USER ACTION** |
| Staging database + migrations | **PREPARED BUT NOT CREATED** (ordered procedure + rollback table) |
| Staging Auth configuration | **PREPARED BUT NOT CREATED** |
| Staging Storage buckets | **PREPARED BUT NOT CREATED** (`0035` creates `detective-case-assets`; the two private buckets are manual) |
| Staging Realtime configuration | **PREPARED BUT NOT CREATED** |
| Staging environment variables | **REQUIRES USER ACTION** (`STAGING_VITE_SUPABASE_URL`, `STAGING_VITE_SUPABASE_ANON_KEY`) |
| Cloudflare Pages `staging` environment | **PREPARED BUT NOT CREATED** — workflow written, never dispatched |
| Android staging build config | **BLOCKED** — needs a toolchain; flavour decision is a product call |
| PITR / backup capability | **BLOCKED** — dashboard access required |
| Isolation proof (staging ⇏ production) | **PREPARED BUT NOT CREATED** (4 checks in guide §9) |

---

## H. Conditions to close

| # | Condition | Owner | Blocks |
| --- | --- | --- | --- |
| H1 | Create the staging Supabase project and apply migrations manually in order | User | Staging |
| H2 | Confirm PITR / backup tier; capture Package A and B rollback artifacts | User | Production |
| H3 | Add the three staging secrets and dispatch the staging workflow once | User | Staging |
| H4 | Approve the `uuid`/`exceljs` and dev-toolchain advisory acceptance | User | Production |
| H5 | Approve pinning the production workflow's action tags by SHA | User | Hardening |
| H6 | Compile and sign an Android build on a machine with JDK 17 + SDK 34 | User / CI | APK channel |
| H7 | Run `PHASE_0_9_STAGING_SMOKE_TEST.md` (R1–R29) and sign it | User | Production |
| H8 | Commit this branch, open a PR, and get review — **the commit is intentionally not made** | User | Any merge |
| H9 | Decide whether a Detective Studio asset uploader is in scope | Product | Feature completeness |

**H1–H3 and H7 must close before any staging validation. H2, H4 and H7 must close before a production release.** H5, H6, H9 can be accepted in writing and deferred.

---

## What this decision is not

It is **not** a claim that the project is production-ready. Local SQL, PostgREST and unit tests all pass, and that is precisely the class of evidence that says nothing about real Supabase Storage policies, Realtime authorisation, browser behaviour or an installed APK. Those are what staging exists for — and staging does not exist yet.
