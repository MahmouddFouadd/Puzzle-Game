# Detective Phase 1 — Production Remediation Report

Generated: 2026-11-30 (UTC)

## Scope

This phase covered only the three already-published investigations:

- `The Last Train Compartment`
- `The Sealed Manor`
- `The Vanished Telegram`

`The Locked Room` and `The Missing Observatory Lens` were protected as `DRAFT`; they were not published, edited, or included in the write scope.

## Starting point, backup, and safety

- Latest GitHub baseline was checked before execution: `9142f0bb1cf1a2f913b2b212cbb9148292b690f5`.
- Production was treated as authoritative. The fresh read-only baseline export is `reports/detective_phase1_content_audit.json`; its recorded SHA-256 is stored in `reports/detective_phase1_content_audit.sha256`.
- The previously verified readable Production backup is `detective_backup.snapshot_0046_*` and contains 10 snapshot tables. It predates this phase and remains the recovery reference. No destructive operation was performed.
- Player-data baseline remained unchanged: **17 sessions, 20 progress rows, 58 submissions**.
- UUIDs, foreign keys, room history, question rows, evidence rows, and player data were not deleted or recreated.

## Production migration

Migration applied successfully to Supabase Production:

- File: `supabase/migrations/0053_detective_phase1_content_integrity_guard.sql`
- Exact migration name: `detective_phase1_content_integrity_guard`
- Production version: `20261130102948`
- Behavior: transactional, explicit precondition guard; intentionally non-mutating.
- Checks: 3 published cases and versions, 27 questions, bilingual fields, four distinct options, answer-key resolution, same-case evidence links, valid stages, scoring/penalties, complete scenes/evidence, and protected drafts.
- Changed rows: **0**.
- Content defects proven by the individual 27-question audit: **0**. Therefore no content DML repair was justified.

## Automated verification

| Check | Result |
|---|---|
| `npm test -- --run` | **PASS**, exit 0; 29 test files and 240 tests passed |
| `npm run build` | **PASS**, exit 0 |
| `sh supabase/tests/run_all.sh t` | **BLOCKED**, exit 3: clean scratch schema has no published Detective seed rows, so non-mutating 0053 correctly raised `expected 3 target published cases, found 0` |
| `sh supabase/tests/run_0052_replay.sh t52` | **BLOCKED**, exit 3 for the same clean-scratch 0053 precondition before replay; never connected to Production |
| Detective content audit and Production guard | **PASS** |

The initial local SQL attempt was blocked because the local server role `ubuntu` did not exist. PostgreSQL was then started locally and the role was provisioned only in that local scratch instance. The rerun reached the migrations and failed only at the new 0053 guard because a clean scratch database intentionally has zero published Detective cases. This is a **BLOCKED** harness compatibility result, not a Production failure; no Production connection was used.

## Production gameplay verification

The deployment under test was `https://puzzle-game-652.pages.dev`.

### `The Last Train Compartment` — **PARTIALLY VERIFIED**

Production catalog and case loaded. A real session was created (`04b7f83c-d36b-41a9-afd2-8463db807875`) for `QA Detective`. The first question was submitted end-to-server and returned `is_correct = true`, `points_delta = 10`; the UI showed `Correct (+10)` and the explanation. Full stage-by-stage completion, all evidence discovery, evidence-board links, hints, final outcome, Arabic mode, and refresh/reconnect persistence were not completed.

### `The Sealed Manor` — **PARTIALLY VERIFIED**

The Production case page and a real session loaded with 3 scenes, 9 hidden clues, and 9 questions. The first question was confirmed correct and the UI showed `Correct (+10)` with the explanation. Full playthrough, evidence discovery/board links, hints, final outcome, Arabic mode, and refresh/reconnect persistence were not completed.

### `The Vanished Telegram` — **PARTIALLY VERIFIED**

The Production case page and a real session loaded with 3 scenes, 9 hidden clues, and 9 questions. The first-stage questions and scenes were visible. No complete playthrough or first-question submission was completed.

### Cross-cutting checks

- Case loading and published content presence: **VERIFIED** for all three.
- Observed mobile layout during case/session checks: **VERIFIED**.
- Evidence discovery and evidence-board linking: **NOT TESTED** end-to-end.
- Hints: **NOT TESTED**.
- Final outcome: **NOT TESTED**.
- Refresh/reconnect persistence: **NOT TESTED**.
- Arabic gameplay: **NOT TESTED**.

Accordingly, this report does not claim full end-to-end gameplay acceptance.

## Delivery state

- Deployment URL: `https://puzzle-game-652.pages.dev`
- Pre-change commit: `9142f0bb1cf1a2f913b2b212cbb9148292b690f5`
- Final commit SHA: to be filled after the reviewed commit and push.
- Cloudflare Pages production deployment for the new commit: to be confirmed after push.
- Only these task files are intended for commit: migration `0053`, audit JSON/SHA, content audit Markdown, and this remediation report.

## Acceptance conclusion

The published Production content passed the evidence-backed structural audit and the new non-mutating guard was applied successfully with zero changed content rows. Automated unit/build gates passed. SQL harness completion and full gameplay coverage remain separate verification items and are explicitly classified above rather than being overstated.
