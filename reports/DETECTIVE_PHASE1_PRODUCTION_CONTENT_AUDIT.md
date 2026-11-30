# Detective Phase 1 — Production Content Audit

Generated: 2026-11-30 10:28 UTC; final verification notes added 2026-11-30.

Repository baseline before this task commit: `9142f0bb1cf1a2f913b2b212cbb9148292b690f5`.
Deployment under test: `https://puzzle-game-652.pages.dev`.

## Scope and safety

This was a read-only audit of the three published investigations followed by a non-mutating Production guard. UUIDs, foreign keys, sessions, progress, submissions, room history, and both draft statuses were not changed. No content DML repair was performed because the individual audit proved zero content defects.

## The Sealed Manor

Counts: 3 scenes, 9 evidence, 3 stages, 9 questions, 3 hints, 1 solution row.
Question checks: 72 checks across 9 questions. Findings: 0.
Status: **VERIFIED** for structural, relational, bilingual, answer-resolution, stage, and scoring checks.
Gameplay status: **PARTIALLY VERIFIED** — Production case/session loaded; first question confirmed correct and UI showed `Correct (+10)`. Full playthrough and cross-cutting gameplay checks remain incomplete.

## The Vanished Telegram

Counts: 3 scenes, 9 evidence, 3 stages, 9 questions, 3 hints, 1 solution row.
Question checks: 72 checks across 9 questions. Findings: 0.
Status: **VERIFIED** for structural, relational, bilingual, answer-resolution, stage, and scoring checks.
Gameplay status: **PARTIALLY VERIFIED** — Production case/session loaded with scenes, clues, and questions visible; no full playthrough was claimed.

## The Last Train Compartment

Counts: 4 scenes, 12 evidence, 3 stages, 9 questions, 3 hints, 1 solution row.
Question checks: 72 checks across 9 questions. Findings: 0.
Status: **VERIFIED** for structural, relational, bilingual, answer-resolution, stage, and scoring checks.
Gameplay status: **PARTIALLY VERIFIED** — Production catalog/case/session loaded; question `44ca41e7-f224-4351-a24c-3b84a45ca333` returned `is_correct=true`, `points_delta=10`, and the UI showed `Correct (+10)` with explanation. Full playthrough was not claimed.

## Backup and player-data baseline

The existing `detective_backup.snapshot_0046_*` schema was confirmed readable in the prior Production check and contains 10 snapshot tables. The fresh baseline export is `reports/detective_phase1_content_audit.json`, with its SHA-256 recorded in `reports/detective_phase1_content_audit.sha256`.

Player-data baseline and post-guard counts are unchanged: **17 sessions, 20 progress rows, 58 submissions**. Changed content rows: **0**.

## Production guard

Applied successfully:

- Migration file: `0053_detective_phase1_content_integrity_guard.sql`
- Exact migration name: `detective_phase1_content_integrity_guard`
- Production version: `20261130102948`
- Result: **PASS**, transactional explicit preconditions; non-mutating.

The guard verifies three published cases and versions, 27 questions, bilingual fields, four distinct options, answer-key resolution, same-case evidence links, valid stages, scoring/penalties, complete scenes/evidence, and protected draft status.

Applicability: the guard now detects whether this Production content is present before asserting on it. On a database built from migrations alone (the SQL test harness and CI) no Detective cases exist, so the guard skips with an explicit `0053 SKIP` notice and the suite continues; with any Detective cases present it runs every check above, and partial content (some but not all three target cases, a target case demoted below `PUBLISHED`, or a missing version/question/scene/evidence row) still fails the migration. The Production result above is unchanged: the guard was applied where all three cases exist and returned PASS.

## Draft protection

`The Locked Room` and `The Missing Observatory Lens` remain `DRAFT`. No draft content was modified, published, or included in the write scope.

## Gameplay coverage limits

- Case loading and observed mobile layout: **VERIFIED** for all three checks performed.
- Evidence discovery and evidence-board links: **NOT TESTED** end-to-end.
- Hints: **NOT TESTED**.
- Final outcome: **NOT TESTED**.
- Refresh/reconnect persistence: **NOT TESTED**.
- Arabic gameplay: **NOT TESTED**.

This report intentionally does not claim full end-to-end gameplay acceptance.
