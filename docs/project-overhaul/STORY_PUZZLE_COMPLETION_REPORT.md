# STORY PUZZLE COMPLETION REPORT

## 1. What was verified

| Area | Evidence | Result |
| --- | --- | --- |
| Jigsaw geometry | `src/puzzle/engine.ts` + `engine.test.ts` (area-sum and per-pixel coverage over 7 sizes × 4 seeds) | **PASS** (in the 148-test run) |
| Scoring constants | `0008_game_engine.sql` (`decide_card`, `submit_answer`) + room settings snapshot | **PASS** by definition inspection |
| Wrong-answer modes | `MINUS` / `RETRY` / `SKIP` in `submit_answer` | **PASS** by definition inspection |
| Idempotency | `idem_start`/`idem_done` on every gameplay action | **PASS** by definition inspection |
| Softlock recovery | `check_softlock` + recycling/rescue | **PASS** by definition inspection |
| Team isolation | RLS `tgs_read`/`ledger_read` = `is_team_member OR game.control` | **PASS** (live schema) |
| Captain-only actions | `lock_team_for_action` (captain, room PLAYING, team ACTIVE) | **PASS** by definition inspection |
| Score integrity | `apply_score` was callable by any user | **FAIL** → fixed in `0038` |
| Story content completeness | query attempted with a non-existent column | **NOT VERIFIED** (query in `PROGRESS.md` §2) |

## 2. Scoring rules — preserved, not changed

| Rule | Value |
| --- | --- |
| Correct answer + correct placement | `points_correct_place` (default +10) |
| Correct answer + wrong placement | `points_wrong_place` (default −10) |
| Correct answer + discard | `points_correct_discard` (default 0) |
| Wrong answer | `points_wrong_answer` (default −10) |
| Wrong answer + discard | `points_wrong_discard` (default −10) |

Values come from the room's immutable `settings_snapshot`, which is frozen when the room starts; story-level
overrides are frozen at publish. **Nothing in this session changed a scoring constant.**

## 3. Multiplayer

Server-authoritative: dice-free deck per team, sequential actions serialised by `lock_team_for_action`, and
`FOR UPDATE` on the room during rank assignment. Reconnection uses `get_team_state` +
`heartbeat` + realtime. Local-host ("paused") functionality was **not** activated anywhere.

## 4. Content

19 stories, 330 questions, 43 images. Per-story completeness (images without pieces, published questions
without answers, unanswered mappings, missing Arabic, missing hints) is the **first open item** in
`PROGRESS.md`; no story was published or unpublished in this session, and no content was deleted.

## 5. Admin and reports

Present: room control (approve/start/pause/resume/cancel, captain, remove), story editor (images, pieces,
questions, assignments, rules, publish), users, reports with PDF/Excel export (`exceljs` lazily imported),
platform settings, content studio/import/review/analytics.

Missing/weak: reports lack server-side pagination for very large rooms; audit history is queryable but has no
dedicated screen; story duplication and full-experience preview are still open (as documented in
`README.md`).

## 6. Tests actually run

`tsc --noEmit` (0), `vitest run` (148/148), `vite build` (0), route smoke (all 200). No Playwright, no load
test, no real-device test. SQL suites under `supabase/tests/` were **not** executed (no Postgres server in
this sandbox).
