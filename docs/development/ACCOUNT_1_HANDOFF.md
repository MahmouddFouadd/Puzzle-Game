# Account 1 handoff — continue from `shared/development`

**Repository:** <https://github.com/MahmouddFouadd/Puzzle-Game>
**Shared development branch:** `shared/development`
**Handoff code commit:** `8a85467c77d75f37a256a8e144e968f5dadc99bc`
**Branch tip:** the commit that added this file — read it with `git log -1 --format=%H` on `shared/development`
**Date:** 2026-11-29
**Written by:** Account 2

> **Start by reading, not resetting.** Inspect `8a85467` and this document, then continue. Do not
> `git reset --hard`, do not re-clone over an existing workspace, and do not treat
> `b53e174` as the latest state — it is the Phase 0.5 baseline this branch builds on.

---

## 1. Why this branch exists

Account 1 developed the project through **Phase 0.5** and last pushed
`b53e17470c6643b9563d15bd2485edca2e4806a9` to `phase-0.5/sql-harness-repair`.

All work after that — Phases 0.6, 0.7, 0.8 and 0.9 — was done in Account 2's workspace and was
**never pushed anywhere**. Until this handoff the newer state existed in exactly one place. This
branch is that state, published so both accounts can continue from the same commit.

`shared/development` is branched **directly from `b53e174`**. No history was rewritten, rebased,
squashed or force-pushed, and `main` was not touched.

---

## 2. History map

| Phase | Where the work lives | State |
| --- | --- | --- |
| 0.1 – 0.5 | `b53e174` and its ancestors (`main` at `7f1e472`) | Pushed by Account 1 |
| 0.6 | `PHASE_0_6_INTEGRATION_REPORT.md` | In `8a85467` |
| 0.7 | `PHASE_0_7_INTEGRATION_REPORT.md`, `docs/release/PHASE0_7_*` | In `8a85467` |
| 0.8 | `PHASE_0_8_PRODUCTION_READINESS_REPORT.md`, `PHASE_0_8_RELEASE_CHECKLIST.md`, `docs/release/PHASE0_8_DEPLOYMENT_RUNBOOK.md` | In `8a85467` |
| 0.9 | `PHASE_0_9_*.md`, `docs/release/PHASE_0_9_*`, source/CI/SQL changes | In `8a85467` |

Commit graph:

```
8a85467  chore(handoff): publish the complete Account 2 state (Phases 0.6-0.9)   <- shared/development
b53e174  ci(sql): let the dblink suites authenticate inside the service container <- Phase 0.5 baseline
beebcd4  fix(sql): repair room member rejoin and enforce strict CI
...
7f1e472  feat(security): harden Detective scoring, apply_score, and case assets   <- origin/main
```

`main` on the remote is `7f1e472db2d70c8d48f0394593617f35592dfb95` and remains an ancestor of
`b53e174`, so this branch is a **fast-forward relationship to `main`, not a divergence**. It has not
been merged into `main` and must not be until the conditions in §8 are closed.

---

## 3. What changed in this handoff

33 files, +3699 / −153.

### Application

* **`react-router-dom` 6.30.6 → 7.18.7.** No patched 6.x exists for GHSA-wrjc-x8rr-h8h6, so the
  major upgrade was the only path. Every router API this app imports was checked against v7.
* **`src/lib/safePath.ts` + `safePath.test.ts`.** `safeNav` rejects off-origin / protocol-relative /
  `javascript:` destinations, with 30 tests. Applied to all 10 `nav()` call sites in `CreateRoom`,
  `DetectiveCase`, `DetectiveParty`, `DetectiveReport` and `DetectiveSession`. This is
  defence-in-depth: the upgrade already removed the advisory.
* **`@capacitor/cli` moved to `devDependencies`** and `overrides: { "tar": "^7.5.21" }` resolves to
  `tar@7.5.24`. `npm audit --omit=dev` went from **9 findings to 2 moderate**.
* **`android/version.properties`** is now the single source of truth for `versionCode`/`versionName`
  (`1` / `1.0.0`); `android/app/build.gradle` reads it and fails fast with `GradleException` on a
  missing or malformed value.
* **`.gitignore`** rewritten into 13 rule groups covering env files, signing material, Android build
  output, local harness/backups and archives.

### Database

* **`0036_detective_scoring_integrity.sql` corrected in place.** It previously failed for
  `EVENT_ORDERING` with raw `42803` (`column "t.n" must appear in the GROUP BY clause…`) and had no
  guard against a scalar payload (`cannot extract elements from a scalar`). Fixes: normalisation
  inside `array_agg(lower(trim(x)) order by n)`, `jsonb_typeof(...) = 'array'` guards on
  `MULTIPLE_SELECT` / `EVIDENCE_IDENTIFICATION` / `EVENT_ORDERING`, and null-safe comparisons. The
  file header records the defect. Every function remains `create or replace`, `0036` is applied
  nowhere, and **Package B is still the same five files** (`0035 → 0036 → 0037 → 0038 → 0039`).
* **`supabase/tests/detective_grading_contract.sql`** — 9 assertion blocks pinning the
  client/server answer contract, including 10 malformed or partial payloads.
* **`supabase/tests/migration_privileges.sql` + `run_migration_checks.sh`** — reproduces Supabase's
  default client grants, re-applies `0039`, then asserts. This was necessary because the behavioural
  suites start with `grant all on all tables` and re-granted `TRUNCATE`, hiding what `0039` did
  (precondition: 172 `TRUNCATE` grants → 0 after `0039`).

### CI

* **`sql-tests.yml`** now runs the migration-privilege stage and the 5th Detective suite (4 → 5) and
  fails if a suite's assertion count shrinks.
* **`cloudflare-pages-staging.yml`** added — manual dispatch only, skipped on `refs/heads/main`,
  deploys `--branch=staging` with `STAGING_*` variables. The **production workflow is untouched**.

---

## 4. Migration status

| Item | Status |
| --- | --- |
| Migrations in repo | `0001` – `0040` |
| Applied to Production | `0001` – `0033` plus the 2026-11-28 hotfixes — **unchanged by this handoff** |
| Package A / Package B | Documented, **not applied anywhere** |
| `0035` – `0039` (Package B) | Prepared; apply in order, `0036` before `0037` |
| `supabase db push` | **Never run. Must never be run** — see runbook §0 |
| Remote database writes | **None.** Only the local disposable harness at `127.0.0.1:5433` was used |

`0036` was edited in place rather than superseded by a `0041`, because it has never been applied in
any environment and all its functions are `create or replace`. That keeps Package B at five files.

---

## 5. Test evidence (re-run on this exact tree before the handoff commit)

| Suite | Result |
| --- | --- |
| Vitest | **22 files / 178 tests passed** |
| `tsc --noEmit` | clean (exit 0) |
| `vite build` | success (exit 0) |
| Route manifest against built preview on `:4173` | all routes **200**, 0 failures |
| SQL Stage 1 (`run_all.sh`) | exit 0 — 134 assertions, 31 expected denials |
| SQL Stage 2 (`run_detective.sh`) | exit 0 — 39 assertions |
| Migration privilege checks (`run_migration_checks.sh`) | exit 0 — 9/9, 172 → 0 `TRUNCATE` grants |
| PostgREST HTTP suite | 38/38 |
| `npm audit --omit=dev` | 2 moderate (both accepted, see §7) |

Full detail: `PHASE_0_9_TEST_EVIDENCE.md`.

---

## 6. How to get the branch

```bash
git clone https://github.com/MahmouddFouadd/Puzzle-Game.git
cd Puzzle-Game
git switch shared/development
git log -1 --format='%H %s'
```

To add it to an existing clone **without touching your current work**:

```bash
git fetch origin shared/development
git log --oneline -3 origin/shared/development
git switch -c shared/development --track origin/shared/development
```

Verify you have the same commit:

```bash
git rev-parse HEAD                      # 8a85467... for the code commit or the tip commit
git log --oneline --graph -5
```

Then:

```bash
npm ci
npm test          # expect 22 files / 178 tests
npm run typecheck # expect clean
```

The SQL suites need a PostgreSQL 16 superuser:

```bash
sh supabase/tests/run_all.sh t
sh supabase/tests/run_detective.sh t
sh supabase/tests/run_migration_checks.sh mig
```

Direct links:
[commit](https://github.com/MahmouddFouadd/Puzzle-Game/commit/8a85467c77d75f37a256a8e144e968f5dadc99bc) ·
[commits on branch](https://github.com/MahmouddFouadd/Puzzle-Game/commits/shared/development) ·
[branch tree](https://github.com/MahmouddFouadd/Puzzle-Game/tree/shared/development) ·
[pull requests](https://github.com/MahmouddFouadd/Puzzle-Game/pulls)

---

## 7. Known limitations — do not over-read the evidence

* **Nothing was deployed.** No Cloudflare Pages build, no Supabase change, no APK.
* **Android was never compiled.** No JDK 17 and no Android SDK exist in Account 2's environment.
  `version.properties` wiring is statically correct but **unbuilt and unverified**.
* **No staging environment exists.** Real Storage policies, Realtime authorisation, PostgREST role
  grants and browser behaviour are all **unverified**; the local harness cannot model them.
* **PITR / backup tier unconfirmed** — requires dashboard access.
* **Smoke test R1–R29 was not run.** `docs/release/PHASE_0_9_STAGING_SMOKE_TEST.md` is unsigned.
* **Accepted advisories.** `uuid` via `exceljs` is unreachable in this code path; the remaining
  criticals (`vitest`/`tinypool`) and the `vite` high are dev/test-only and not shipped. These
  acceptances need written sign-off (H4).
* **`wrangler-action@v3` is a mutable tag** holding the Cloudflare token in the production path.
  Pinning it by SHA would modify the release path and needs approval (H5).
* **Detective Studio has no asset uploader** — `grep -rn "storage.from" src` matches only
  `story-originals`. Editorial enters an `image_path` string. Product gap, not a regression.
* **`project.zip`** (1,037,280,522 B, 22,492 entries) is preserved, git-ignored and excluded from
  this handoff. It was never committed.

---

## 8. Remaining tasks

### Phase 0.9.1 — verification (blocks any release)

1. Create the staging Supabase project and apply migrations manually, in order
   (`PHASE_0_9_STAGING_SETUP_GUIDE.md`).
2. Confirm PITR / backup tier; capture Package A and B rollback artifacts.
3. Add `STAGING_VITE_SUPABASE_URL`, `STAGING_VITE_SUPABASE_ANON_KEY`, `CLOUDFLARE_API_TOKEN`;
   dispatch `cloudflare-pages-staging.yml` once.
4. Run `PHASE_0_9_STAGING_SMOKE_TEST.md` R1–R29 against staging and sign it.
5. Prove staging cannot reach production (4 isolation checks, guide §9).
6. Compile and sign an Android build on a machine with JDK 17 + SDK 34.
7. Decide whether a Detective Studio asset uploader is in scope.

### Conditions carried from Phase 0.9

| # | Condition | Blocks |
| --- | --- | --- |
| H1 | Staging Supabase project + ordered migrations | Staging |
| H2 | PITR confirmation + rollback artifacts | Production |
| H3 | Three staging secrets + one dispatch | Staging |
| H4 | Sign-off on accepted advisories | Production |
| H5 | Approval to pin production workflow action tags by SHA | Hardening |
| H6 | Android build with a real toolchain | APK channel |
| H7 | R1–R29 executed and signed | Production |
| H8 | Review and merge of this branch | Any merge |
| H9 | Asset-uploader scope decision | Feature completeness |

### What must NOT be done yet

* **Do not push to `main`.** `main` is the production deploy trigger.
* **Do not merge `shared/development` into `main`.**
* **Do not deploy Cloudflare Pages** (production or preview) until staging is validated.
* **Do not run `supabase db push`** or any migration against a remote database.
* **Do not apply Package A or Package B** to Production before H2 and H7 close.
* **Do not publish, sign or upload an APK.**
* **Do not force-push, delete or rewrite any branch** — `phase-0.5/sql-harness-repair`,
  `phase-0.9/engineering-remediation` and the `feature/*` branches are all still meaningful.
* **Do not commit secrets**, `project.zip`, backups or build output.

---

## 9. Workflow safety (verified before publishing this branch)

| Workflow | Trigger | Reachable from `shared/development`? |
| --- | --- | --- |
| `cloudflare-pages-production.yml` | push `main` + manual with `PUBLISH PRODUCTION` | **No** — job guard requires `refs/heads/main` |
| `android-apk.yml` | push `main` + manual | **No** |
| `android-release.yml` | manual only, requires `refs/heads/main` | **No** |
| `cloudflare-pages-preview.yml` | manual only, requires `refs/heads/feature/content-studio` | **No** |
| `cloudflare-pages-staging.yml` | manual only, skipped on `main` | Only if a human dispatches it deliberately |
| `sql-tests.yml` | push, PR to `main`, manual | **Yes — expected.** Tests only, `permissions: contents: read`, disposable container |

Pushing `shared/development` therefore triggers **only the SQL test suite**. No production deploy and
no APK publication is reachable from this branch.

---

## 10. Safe next steps

1. Read this file and `PHASE_0_9_RELEASE_DECISION.md` (decision: **CONDITIONAL — USER ACTION
   REQUIRED**).
2. Diff the branch against your baseline: `git diff b53e174..shared/development`.
3. Re-run the four local suites in §6 and confirm the numbers.
4. Open a **draft** pull request from `shared/development` into `main` for review. Do not merge.
5. Work through H1–H3, then H7, on staging.
6. Only after H2, H4 and H7 close should anyone consider production.

---

## 11. Where the artefacts are

| File | Contents |
| --- | --- |
| `PHASE_0_6_INTEGRATION_REPORT.md` | Phase 0.6 integration |
| `PHASE_0_7_INTEGRATION_REPORT.md` | Phase 0.7 integration |
| `docs/release/PHASE0_7_MOBILE_OVERHAUL_PLAN.md` | Mobile overhaul plan |
| `docs/release/PHASE0_7_PACKAGE_A.md` / `PACKAGE_B.md` | Migration packages |
| `PHASE_0_8_PRODUCTION_READINESS_REPORT.md` | Phase 0.8 readiness audit |
| `PHASE_0_8_RELEASE_CHECKLIST.md` | Release checklist |
| `docs/release/PHASE0_8_DEPLOYMENT_RUNBOOK.md` | Deployment + rollback runbook |
| `PHASE_0_9_ENGINEERING_REMEDIATION_REPORT.md` | Every Phase 0.9 fix, before/after |
| `PHASE_0_9_SECURITY_FINDINGS.md` | Advisory triage and exposure analysis |
| `PHASE_0_9_TEST_EVIDENCE.md` | Suite-by-suite output |
| `docs/release/PHASE_0_9_STAGING_SETUP_GUIDE.md` | How to build staging |
| `docs/release/PHASE_0_9_STAGING_SMOKE_TEST.md` | R1–R29 |
| `docs/release/PHASE_0_9_RELEASE_DECISION.md` | Gate table A–H |

---

*Handoff produced by Account 2 on 2026-11-29. No production push, deployment, migration or APK
publication occurred at any point in Phases 0.6–0.9.*
