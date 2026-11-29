# Deployment report

## 1. What is live (verified this session)
- `https://puzzle-game-652.pages.dev/` and `/admin` → HTTP 200 (SPA fallback works).
- Cloudflare Pages project `puzzle-game`, production branch `main`, deployed by `.github/workflows/cloudflare-pages-production.yml` (build `npm run build`, output `dist`, `wrangler pages deploy dist --branch=main`).
- **The live JS bundle `assets/index-BgyEwh0T.js` is byte-identical to a local rebuild of `origin/main` @ `7f1e472`** with the same public build inputs. Production = `7f1e472`, deployed by run [46196854019](https://github.com/MahmouddFouadd/Puzzle-Game/actions/runs/46196854019).

## 2. Configuration review
| Item | Value |
| --- | --- |
| Trigger | push to `main`, or manual dispatch with `PUBLISH PRODUCTION`; job guarded to `refs/heads/main` |
| Secrets used | `VITE_SUPABASE_URL`, `VITE_SUPABASE_ANON_KEY`, `CLOUDFLARE_API_TOKEN` (names only; values not inspected) |
| Pre-deploy gates | `npm ci`, `npm test`, `npm run build` |
| SPA routing | deep links return 200 (verified on live `/admin`) |
| Other workflows | `android-apk.yml` (debug, on `main` push), `android-release.yml` (manual, `main`), `cloudflare-pages-preview.yml` (manual, `feature/content-studio`), `cloudflare-pages-staging.yml` (manual, never `main`), `sql-tests.yml` |

## 3. (Superseded 2026-11-29) Why this release was initially held back

> Migrations `0035`–`0042` have since been applied and verified in production — see PRODUCTION_MIGRATION_REPORT.md. The hold below no longer applies.
Merging into `main` deploys to production automatically. That would be unsafe now, for verified reasons:
1. **The new frontend depends on migrations that production does not have.** The Detective Studio uploader writes to `detective-case-assets`; in production that bucket exists with hotfix policies requiring a permission no role holds, so every upload would fail until `0035`/`0041`/`0042` are applied. (Note: `main` itself already ships client code written for Package B — commit `7f1e472` "matching player UI" — while Package B is unapplied; that pre-existing mismatch is listed in KNOWN_ISSUES.md.)
2. **Applying migrations needs database credentials and a backup.** This session has neither; PITR/backup tier is unconfirmed (H2). The project's own runbook forbids `supabase db push` and requires ordered, manual application with captured rollback artifacts.
3. **No staging exists** (H1/H3), so the R1–R29 smoke test cannot run (H7).

The user's rules for this task ("do not publish a failing build", "do not destroy production data", "if a task requires credentials, complete every safe prerequisite and identify the blocker") point the same way. Production was left at the known-good `7f1e472`.

## 4. Delivered instead
- Integration branch `ccr-1f8985e2-ivloi8`, pushed, with a **draft PR into `main`** (link in FINAL_RELEASE_NOTES.md).
- Pushing this branch triggers only `sql-tests.yml` (read-only, disposable container). No deploy or APK workflow can run from it.

## 5. Exact steps to publish (owner)
1. Confirm PITR / take a database backup; capture the "before" queries in `PHASE0_7_PACKAGE_B.md`.
2. In the Supabase SQL editor apply, in order: `0035 … 0042`. Run each verification query.
3. (Recommended) create staging per `PHASE_0_9_STAGING_SETUP_GUIDE.md` and run R1–R29 first.
4. Mark the PR ready, wait for checks, merge (merge commit — no force-push).
5. The production workflow deploys automatically; confirm the new `assets/index-*.js` matches a local build of the merge commit; run the smoke tests in §6.
6. If anything breaks: ROLLBACK_GUIDE.md.

## 6. Post-deploy smoke checklist
Home, login, registration, `/admin` (each role), story load, puzzle play (place/discard scoring +10/−10/0/−10), Detective case incl. EVENT_ORDERING answer, Detective Studio upload, Bakasa round, Realtime sync between two devices, Arabic + English, phone layout. Browser console must be clean.
