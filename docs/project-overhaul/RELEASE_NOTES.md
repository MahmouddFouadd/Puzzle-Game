# RELEASE NOTES — Overview increment 1 (unreleased)

**Branch:** `freebuff/6d6e50c4b44bec44416cd770` · **Base:** `main` @ `2a37726`
**Status:** code complete for the security increment; **not deployed**. See `DEPLOYMENT_REPORT.md`.

## Added

* **`0036_detective_scoring_integrity.sql`** — Detective scoring integrity, rebased onto the live
  production hotfixes: session-level locking, `23505` → idempotent replay, `LINK_BONUS` guard, and
  server-side grading for `MULTIPLE_SELECT`, `EVIDENCE_IDENTIFICATION`, `EVENT_ORDERING`,
  `EVIDENCE_COMPARISON`, `CONFIDENCE`.
* **`0037_detective_submissions_unique.sql`** — one answer per `(session, question, user)`, fail-closed if
  duplicates exist.
* **`0038_apply_score_authorization.sql`** — removes client execution of the Story Puzzle score writer and
  authorises it in-function (captain-or-`game.control`, bounded amount, existing team required).
* **`0039_revoke_truncate_public.sql`** — removes `TRUNCATE` from `anon`/`authenticated` on every public table.
* **`0035_detective_public_case_assets.sql`** — recreates the public case-asset bucket and replaces the upload
  policy that referenced the non-existent `detective.manage` permission.
* **Player UI** for the five previously unimplemented Detective answer types (checkbox set, ordered list,
  evidence pair comparison, confidence selector, evidence multi-select).
* **Documentation**: `docs/project-overhaul/` (audit, security, migration, tests, deployment, per-mode reports,
  progress checkpoint).

## Changed

* Detective `submit_detective_answer` keeps every existing branch byte-compatible and adds the new ones, so
  already-published questions keep their meaning.
* `detective_finish` no longer awards a `LINK_BONUS` it cannot prove, and no longer fails when the caller has
  no progress row.

## Fixed

* Any signed-in user could move any team's Story Puzzle score via `POST /rest/v1/rpc/apply_score`.
* Concurrent Detective taps could award discovery/answer points more than once.
* Concurrent same-key answer retries surfaced a raw unique-violation to players.
* Detective case image uploads were impossible for ADMIN/CONTENT_EDITOR.

## Not included (open work)

* Bakasa word library expansion (611 words today; target 3,000/1,500) and the missing `difficulty` column.
* Detective Studio preview / readiness validation / pack import-export UI.
* Detective content repair (File Number 09 timeline, 3 empty drafts, duplicate Room 307).
* Story Puzzle completeness verification.
* Playwright/E2E, ESLint, monitoring, bundle splitting.
* Android release builds; any production deployment.

## Upgrade notes

* **Do not apply `0034`.** `0036` supersedes it; applying `0034` would revert production hotfix behaviour.
* Apply `0036` before `0037` so duplicate answers replay instead of erroring.
* Capture the six Detective function bodies before deploying (rollback artifact).

## Verification actually performed

`tsc --noEmit` 0 · `vitest run` 148/148 · `vite build` 0 · route smoke all 200.
SQL migrations were **not** executed anywhere; no deployment; no UI click-through. Details in `TEST_RESULTS.md`.
