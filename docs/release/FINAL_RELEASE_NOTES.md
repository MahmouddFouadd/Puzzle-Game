# Release notes — integration of Phases 0.5 → 0.9.1 (candidate)

**Status: release candidate on `ccr-1f8985e2-ivloi8`, draft PR into `main`. Not deployed.**
Production remains `7f1e472` until the database prerequisites in DEPLOYMENT_REPORT.md §5 are done.

## Included
### Database (apply manually, in order, after a backup)
- `0040` — existing room members can rejoin again (fixes `column "id" does not exist`).
- `0041` — Detective Studio asset uploader: admin read policy + `cases/<uuid>/<kind>/<file>` upload namespace.
- `0042` — **new:** the upload policy's `..` guard now actually works.
- `0036` (Package B, unapplied) — EVENT_ORDERING answers no longer crash grading; malformed payloads grade incorrect instead of erroring.
- (Package B `0035`–`0039` were already in `main`, still unapplied.)

### Application
- Detective Studio: upload cover, scene and clue close-up images (PNG/JPEG/WebP ≤ 5 MB, deduplicated by SHA-256) instead of typing paths.
- react-router 6 → 7 (security advisory); safe navigation guard on all dynamic `nav()` calls.
- Android: `android/version.properties` is the single source for version code/name.

### Tooling / CI
- Strict SQL CI on PostgreSQL 16 (migration privileges, asset RLS, concurrency, assertion-count floors, no allowlisted unknown errors).
- Manual-only staging deploy workflow.
- **New:** vite 6.4.6 + vitest 4.1.12 — removes 2 critical and 1 high dev-only advisories.

### Docs
Phase 0.6–0.9 reports, staging guide, runbook, and the `docs/release/*` reports in this folder.

## Verification
24 test files / 208 tests, clean typecheck, build, 30/30 routes, all SQL stages green, 48/48 UI checks (EN/AR, phone → desktop). Details: TEST_RESULTS.md.

## Upgrade notes
Apply `0035`–`0042` **before** merging; merging deploys the frontend immediately.
