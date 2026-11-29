# Phase 0.9 — Engineering Remediation Report

**Repository:** `MahmouddFouadd/Puzzle-Game`
**Branch:** `phase-0.9/engineering-remediation` (created from `main` @ `b53e17470c6643b9563d15bd2485edca2e4806a9`)
**Base commit:** `b53e174` · **HEAD:** `b53e174` (changes are **uncommitted working-tree changes**, as instructed)
**Date:** 2026-11-29
**Production touched:** no. No push, no deploy, no migration, no APK publication, no branch deletion.

---

## 0. Baseline verification (before any edit)

| Check | Result |
| --- | --- |
| `git fetch --all --tags --prune` | no new refs, no tags in the repository |
| Current branch / HEAD | `main` / `b53e17470c6643b9563d15bd2485edca2e4806a9` |
| Local `main` | `b53e174` |
| `origin/main` | `7f1e472db2d70c8d48f0394593617f35592dfb95` — **unchanged**, matches Phase 0.7/0.8 |
| Ancestry | `origin/main` **is** an ancestor of `main`; ahead 4, behind 0 |
| Working tree | no tracked modifications; untracked: `.verify-tools/`, `backup/`, `PHASE_0_6/0_7/0_8` reports, `docs/release/`, `project.zip` |
| Stashes / worktrees | 0 stashes; one worktree (the bare `repo.git` + this chat's checkout) |
| Phase 0.7 backup | `sha256sum -c` → 3/3 OK; `git bundle verify` → "records a complete history" |
| Phase 0.6/0.7/0.8 reports | present and preserved unmodified |
| New backup | `backup/phase0.9-20261129T113145Z/` — `all-refs.bundle` (41 MB), `workspace-source.tar.gz` (7.2 MB), `untracked-reports.tar.gz` (37 KB), `SHA256SUMS` verified 3/3 |

**`project.zip` inspection (not extracted, not committed, not deleted):** 1,037,280,522 bytes uncompressed, 22,492 entries, of which 21,892 are `.verify-tools/` (micromamba packages, the PostgreSQL 16.16 binary tree and its CA bundle). No `.git`, no keystore, no `.env` with real values, no production dump. The only credential-shaped file is `.verify-tools/postgrest.env`, the local harness connection to the disposable PostgreSQL on `127.0.0.1:5433`, created in Phase 0.5. Verdict: a generated workspace snapshot, not source of record. It is now git-ignored and remains on disk.

---

## 1. Findings

Each finding: original issue → root cause → files changed → fix → tests → actual result → remaining risk → approval.

### F-01 · `react-router` open-redirect advisory  — **FIXED AND VERIFIED**

* **Original issue:** `npm audit` reported `react-router` / `react-router-dom` moderate, GHSA-wrjc-x8rr-h8h6 (open redirect via backslash in `<Link>` / `useNavigate`) and GHSA-337j-9hxr-rhxg (`deserializeErrors` constructor injection).
* **Root cause:** `react-router-dom@6.30.6`, which is the newest 6.x. The advisory range is `>=6.0.0 <7.18.0` — **there is no patched 6.x release**, so staying on 6.x can never clear it.
* **Files changed:** `package.json`, `package-lock.json`.
* **Fix:** upgraded to `react-router-dom@7.18.7` (exact). Every API the app imports exists unchanged in v7 declarative mode — the full list is `BrowserRouter, MemoryRouter, Link, NavLink, Navigate, Outlet, Route, Routes, useLocation, useNavigate, useParams`; no v6-only API is used (`useHistory`, `Switch`, `json`, `defer` are absent).
* **Tests:** `tsc --noEmit` exit 0 · Vitest 22 files / **178 tests** exit 0 (was 148; +30 new) · production build exit 0 · `npm audit --omit=dev` no longer lists either package.
* **Actual result:** advisory gone from the dependency graph, not merely re-labelled. Route table (`src/App.tsx`) unchanged: player, admin, `/play/:roomId`, `/detective/*`, `/join/:code` and the `*` fallback all still present with the same guards.
* **Remaining risk:** the library upgrade is proven by typecheck + unit tests + build, **not** by a browser session. Deep links and history behaviour need one manual pass (smoke test R1–R3).
* **Approval:** none required.

### F-02 · `tar` critical/high chain via `@capacitor/cli` — **FIXED AND VERIFIED**

* **Original issue:** 13 advisories on `tar <=7.5.20` (1 critical, 7 high) reached through `@capacitor/cli@6.2.3 → tar@6.2.1`, and `@capacitor/cli` itself sat in **`dependencies`** even though it is a build tool.
* **Root cause:** two independent mistakes — a build-time CLI declared as a runtime dependency, and a transitive `tar` pinned to a 6.x line that will not accept the 7.x fixes.
* **Files changed:** `package.json` (`@capacitor/cli` → `devDependencies`, `overrides: { "tar": "^7.5.21" }`), `package-lock.json`.
* **Fix:** `tar` resolves to **7.5.24** under `@capacitor/cli@6.2.3`; the CLI is no longer part of the production install surface.
* **Tests:** `npm ls tar` → `@capacitor/cli@6.2.3 └── tar@7.5.24` · a real extraction using **the exact call the CLI makes** (`tar.extract({file, cwd})`, `node_modules/@capacitor/cli/dist/util/template.js:9`) → `EXTRACT_OK hi` · `npm ci`-equivalent install exit 0 · full build/test suite green.
* **Actual result:** `npm audit --omit=dev` drops from 9 findings to **2 moderate** (see F-12); `tar` no longer appears in any audit output.
* **Remaining risk:** the override moves a major version under a tool that only uses `extract()` — verified for that entry point, not for `cap add <platform>` template unpacking, which the project does not run (the `android/` platform is already generated and committed). Capacitor stays on v6, so Android compatibility is untouched.
* **Approval:** none required; a future Capacitor 7/8 upgrade is a separate decision.

### F-03 · Detective grading contract (`0036`) — **FIXED AND VERIFIED** *(the critical functional issue)*

* **Original issue:** the client sends `{option_ids}`, `{evidence_ids}`, `{order}`, `{a,b}`, `{value}` for five question types; the production grading function understands none of them, and Phase 0.8 could only prove that by reading code.
* **Root cause:** two layers.
  1. Production's `submit_detective_answer` (migration `0021` body) grades only `option_id`, `EVIDENCE_RELATIONSHIP`, `TRUE_FALSE`, else free text — so the five structured types were always graded wrong.
  2. **`0036`, the migration meant to fix that, did not work:** its `EVENT_ORDERING` branch emitted

     ```sql
     select coalesce(array_agg(lower(trim(x))), '{}')
       into v_list from jsonb_array_elements_text(...) with ordinality t(x, n) order by n;
     ```

     The `order by n` sits **outside** `array_agg`, next to an aggregate, which PostgreSQL rejects with `42803 column "t.n" must appear in the GROUP BY clause`. Every ordering answer raised a raw SQL error. The other four branches additionally had no `jsonb_typeof` guard, so a scalar payload raised `cannot extract elements from a scalar` instead of failing safely.
* **Files changed:** `supabase/migrations/0036_detective_scoring_integrity.sql` (grading block + header note), `supabase/tests/detective_grading_contract.sql` (new), `supabase/tests/run_detective.sh`.
* **Fix:** moved the ordinality into the aggregate (`array_agg(x order by n)`) for both the answer and the key, wrapped every array branch in a `jsonb_typeof(...) = 'array'` guard, made each comparison null-safe, and made `EVIDENCE_COMPARISON` explicitly `coalesce(..., false)`. `0036` is applied **nowhere** (production runs `0001–0033` plus the 2026-11-28 hotfixes) and every function in it is `create or replace`, so correcting it in place is safe and keeps Package B at five files instead of adding a `0041` that would immediately re-body the same function.
* **Tests:** new suite `detective_grading_contract.sql` builds a published case with one question of each structured type and asserts 9 blocks:
  1. all five types graded server-side, +10 each, exactly one `DETECTIVE_ANSWER` score event each;
  2. `MULTIPLE_SELECT` and `EVIDENCE_COMPARISON` order-insensitive; `EVENT_ORDERING` order-sensitive;
  3. duplicate submission replays the stored result (`duplicate:true`), never re-grades the new payload, adds no event;
  4. client-supplied `is_correct` / `points_delta` / `score` are ignored (wrong answer → authored penalty −2);
  5. **10 malformed payloads** (`{}`, `option_ids:"a"`, empty arrays, non-uuid ids, `evidence_ids:7`, `order:"e1"`, numeric order, half a comparison, self-comparison, `value:null`) each grade incorrect with **no SQL error and no extra event**;
  6. a non-member session is refused (`session_forbidden`);
  7. an unknown question is refused (`question_forbidden`);
  8. `get_detective_investigation` never carries `answer_key` or `admin_explanation`;
  9. fixture validated and published through the real admin path.
* **Actual result:** suite exit 0 — `ok all five structured types graded server-side (+10 each, one event each)`, `ok 10 malformed/partial payloads are graded incorrect without SQL errors or extra events`. Before the fix the suite failed at the first ordering answer with `ERROR: column "t.n" must appear in the GROUP BY clause`.
* **Remaining risk:** grading is proven in PostgreSQL 16 with stubbed `auth`, not against Supabase itself. `0036` is still undeployed — the bug is fixed in the artefact, the artefact is not live.
* **Approval:** required to apply Package B (unchanged from Phase 0.8), not to keep the fix.

### F-04 · Repository hygiene / `.gitignore` — **FIXED AND VERIFIED**

* **Original issue:** the root `.gitignore` had 6 lines and covered none of `.env.*`, `*.jks`, `*.keystore`, `*.p12`, `*.pfx`, `key.properties`, generated APK/AAB, `android/app/build/`, caches, dumps or archives. `android/.gitignore` keeps its keystore rules commented out.
* **Root cause:** Capacitor's generated ignore file was trusted to cover signing material; it does not.
* **Files changed:** `.gitignore`.
* **Fix:** 13 rule groups (environments with a `!.env.example` exception, signing material, Android output, harness/backup/archives, OS noise).
* **Tests:** `git check-ignore` over 19 paths.
  * **IGNORED:** `.env`, `.env.local`, `.env.production`, `.env.staging`, `release.jks`, `app.keystore`, `key.p12`, `key.pfx`, `key.properties`, `android/key.properties`, `project.zip`, `dist`, `.verify-tools`, `backup`, `android/app/build`, `app.apk`, `app.aab`, `node_modules`.
  * **VISIBLE (intended):** `.env.example` — CI needs it and it contains placeholders only.
* **Actual result:** `project.zip` disappeared from `git status` without being deleted. No CI-relevant source file is ignored.
* **Remaining risk:** rules cannot retroactively protect history; the history scan (F-05) found nothing to protect.
* **Approval:** none.

### F-05 · Secret / signing-material scan — **FIXED AND VERIFIED (nothing found)**

* **Original issue:** unknown whether a keystore or credential had ever been committed.
* **Root cause:** n/a — control gap, not a defect.
* **Files changed:** none.
* **Fix:** none needed; the scan is now repeatable (command list in `PHASE_0_9_TEST_EVIDENCE.md` §6).
* **Tests:** `git log --all --diff-filter=A --name-only` for `*.jks|*.keystore|*.p12|*.pfx|key.properties|google-services.json` → **NONE**. `git ls-files` for `.env*` → only `.env.example`. `git grep` for JWT / `sbp_` / `sk-` / `BEGIN … PRIVATE KEY` in tracked non-Markdown files → **no hits**. `service_role` appears only in `supabase/migrations/0011_content_studio.sql` (grant statement) and `supabase/tests/stub_supabase_schemas.sql` (test stub).
* **Actual result:** no secret, key or credential in the working tree or in history.
* **Remaining risk:** none observed. GitHub Actions secrets cannot be inspected from here (names only in the workflows).
* **Approval:** none.

### F-06 · Android version management — **FIXED BUT NOT FULLY VERIFIED**

* **Original issue:** `versionCode 1` / `versionName "1.0.0"` hard-coded in `android/app/build.gradle`, both flavors, no upgrade path.
* **Root cause:** values were inlined in `defaultConfig`.
* **Files changed:** `android/version.properties` (new, single source of truth), `android/app/build.gradle`.
* **Fix:** Gradle loads `rootProject.file('version.properties')` and fails the build (`GradleException`) if the file is missing, if `VERSION_CODE` is not a positive integer, or if `VERSION_NAME` is not `MAJOR.MINOR.PATCH[-pre]`. `versionCode`/`versionName` now come only from that file. Application ids, flavors, `.admin` suffix and env-var-only signing are unchanged; debug still builds without any signing secret.
* **Tests:** static verification only — properties file parses (`codeOK=true nameOK=true`), no remaining hard-coded `versionCode`/`versionName` literals, no `1.0.0` in the manifest or `variables.gradle`.
* **Actual result:** configuration is correct by inspection; **not executed**.
* **Remaining risk:** **not compiled.** This environment has no JDK (`java: command not found`) and no Android SDK (`ANDROID_HOME` unset), so `./gradlew` cannot run — not even configuration-only, because AGP needs `compileSdk`. A malformed Groovy block would only surface in CI.
* **Approval:** none for the change; the verification gap needs a machine with JDK 17 + Android SDK 34.

### F-07 · `0039` masked by test fixtures — **FIXED AND VERIFIED**

* **Original issue:** `lifecycle_and_security`, `rooms_lifecycle`, `game_engine` and `player_hosted_rooms` each begin with `grant all on all tables in schema public to authenticated`, re-granting TRUNCATE and hiding whether `0039` worked.
* **Root cause:** privilege setup and privilege assertion shared one database.
* **Files changed:** `supabase/tests/migration_privileges.sql` (new), `supabase/tests/run_migration_checks.sh` (new), `.github/workflows/sql-tests.yml`.
* **Fix:** a disposable database that applies every migration, then reproduces Supabase's default client grants (`grant all … to anon, authenticated`), then re-applies `0039`, and only then asserts. The re-grant is deliberate: on a bare PostgreSQL there is nothing to revoke, so a plain build would pass vacuously. The runner fails hard if the precondition finds no TRUNCATE grant to remove.
* **Tests:** 9 assertion blocks — no `anon`/`authenticated` TRUNCATE survives; `0039` is surgical (SELECT/INSERT/UPDATE/DELETE intact, ≥80 SELECT grants remain); RLS enabled on every public table; 86 public tables; `apply_score` and `detective_lock_session` not client-executable; `join_room` and `submit_detective_answer` still executable; `0037` unique constraint present; `detective-case-assets` bucket public; function grants unchanged by `0039`.
* **Actual result:** exit 0 for all nine. Precondition reported **172 TRUNCATE grants before `0039`**, **0 after** — the check is not vacuous. Wired into CI as a new job step on its own database (`ci_mig`), plus a coverage guard so the new Detective suite cannot silently disappear.
* **Remaining risk:** the local `grant all` simulation is a faithful but not identical stand-in for Supabase's `alter default privileges`; it grants the same privileges to the same roles, which is what `0039` targets.
* **Approval:** none.

### F-08 · Cloudflare Pages rollback — **FIXED (documented, unrehearsed)**

* **Original issue:** no repo document explained how to revert a Pages deployment.
* **Root cause:** never written.
* **Files changed:** `docs/release/PHASE0_8_DEPLOYMENT_RUNBOOK.md` (Phase 0.8), carried forward.
* **Fix:** rollback is now a numbered procedure (record the live deployment ID before pushing, promote the previous deployment, verify served assets, note that DB changes are not reverted by it) with a `wrangler pages deploy` fallback and per-migration rollback table.
* **Tests:** documentation review only.
* **Actual result:** the procedure exists and matches the workflow's actual deploy command.
* **Remaining risk:** never rehearsed, and Cloudflare's dashboard labels differ across account versions ("Rollback" vs "Promote to production").
* **Approval:** Cloudflare dashboard access is required to rehearse it.

### F-09 · Detour risk: `supabase db push` — **NOT APPLICABLE (documented, prohibited)**

* No command was run against any remote database. The mismatch (repo versions `0001…0040` vs production timestamps) is documented as a hard prohibition in the runbook and the staging guide.
* **Approval:** n/a.

### F-10 · Staging environment — **BLOCKED** (see §3)

* **Files changed:** `docs/release/PHASE_0_9_STAGING_SETUP_GUIDE.md` (new), `docs/release/PHASE_0_9_STAGING_SMOKE_TEST.md` (new), `.github/workflows/cloudflare-pages-staging.yml` (new, manual-only, cannot target production).
* **Actual result:** the package is complete and the workflow is isolated; **no staging resource exists** and none was pretended to exist.
* **Approval / user action:** create the Supabase staging project, the Pages `staging` branch and the three secrets listed in the guide.

### F-11 · PITR / backup capability — **REQUIRES USER ACTION**

Unchanged from Phase 0.8. Plan tier and PITR availability can only be read in the Supabase dashboard. Rollback artifacts must be captured per package before any migration (§ runbook §2).

### F-12 · Remaining npm advisories — **REQUIRES APPROVAL**

Production surface is now **2 moderate**, both `uuid` reached through `exceljs`. Full tree also carries dev-only findings (`vitest`/`tinypool` critical, `vite` high, `esbuild`/`glob`/`minimatch`/`rimraf` moderate). Exposure analysis and the acceptance decision are in `PHASE_0_9_SECURITY_FINDINGS.md` §3.

### F-13 · Production deploy trigger / actions pinning — **REQUIRES APPROVAL (unchanged)**

`.github/workflows/cloudflare-pages-production.yml` was **not modified**. Its trigger, guard, concurrency and command are exactly as audited in Phase 0.8. Pinning its mutable action tags (`wrangler-action@v3` holds the Cloudflare token) changes the production release path, so it needs explicit approval.

### F-14 · New finding: Detective Studio has no asset upload — **NOT APPLICABLE (product gap)**

* **Original issue:** Phase 0.8 listed "case asset upload" as a smoke-test step.
* **Root cause:** there is no uploader. `src/pages/admin/DetectiveCaseEditor.tsx` (94 lines) inserts a scene with an `image_path` **string** typed by the admin; `grep -rn "storage.from" src` matches only `story-originals` in `src/content/api.ts`. Nothing in the client ever touches the `detective-case-assets` bucket that `0035` publishes.
* **Fix:** none — building an uploader is a feature, not remediation. `0035` remains correct and necessary (it makes existing pack assets readable).
* **Actual result:** the smoke test now says "enter an asset path / verify an existing asset renders" instead of "upload".
* **Remaining risk:** admins must place case art out-of-band (pack scripts or dashboard) until an uploader exists.
* **Approval:** product decision.

---

## 2. Diff summary (uncommitted)

```
 .github/workflows/sql-tests.yml                    |  24 +-
 .gitignore                                         |  57 ++++
 android/app/build.gradle                           |  26 +-
 package-lock.json                                  | 299 ++++++++++------
 package.json                                       |   7 +-
 src/pages/{CreateRoom,DetectiveCase,DetectiveParty,DetectiveReport,DetectiveSession}.tsx | 25 +-
 supabase/migrations/0036_detective_scoring_integrity.sql | 58 ++--
 supabase/tests/run_detective.sh                    |   2 +-
 12 files changed, 345 insertions(+), 153 deletions(-)
```

New files: `android/version.properties`, `src/lib/safePath.ts`, `src/lib/safePath.test.ts`, `supabase/tests/detective_grading_contract.sql`, `supabase/tests/migration_privileges.sql`, `supabase/tests/run_migration_checks.sh`, `.github/workflows/cloudflare-pages-staging.yml`, plus the six Phase 0.9 documents.

---

## 3. What is still not true

1. `0036` is fixed but **not deployed**; the Detective ordering bug is live in production until Package B ships.
2. No staging environment exists, so nothing has been exercised against real Supabase Storage, Realtime or PostgREST role grants.
3. Android configuration is **not compiled** — no JDK, no SDK here.
4. The redirect guard and the router upgrade are proven by typecheck and unit tests, not by a browser.
5. No manual smoke test of this branch has been performed by a human.
