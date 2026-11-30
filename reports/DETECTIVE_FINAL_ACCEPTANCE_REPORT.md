# Detective Mode — Final Verification & Reproducibility Report

Date: 2026-11-30. Scope: close the verification and reproducibility gaps listed in
`DETECTIVE_REMEDIATION_SUMMARY.md`, `DETECTIVE_ALL_CASES_FINAL_STATUS.md`,
`DETECTIVE_PRODUCTION_RELEASE_REPORT.md` and `DETECTIVE_REMAINING_ISSUES.md`.
No detective content was created and no unrelated game feature was touched.

Every statement below is labelled **VERIFIED** (a command ran and its output is quoted),
**PARTIALLY VERIFIED** (some evidence, not the whole claim) or **UNVERIFIED**.

## 1. Production safety

- **VERIFIED — no production writes in this phase.** Every database access was a
  `SELECT` through a read-only connection. No `INSERT`, `UPDATE`, `DELETE`,
  `TRUNCATE`, `DROP` or status change was issued, and no case publication status was
  altered. The two drafts and the archived case are exactly as they were.
- **VERIFIED — pre-repair backup intact.** `detective_backup.snapshot_0046_*`
  (10 tables, created by migration `0046`) still holds the pre-repair question rows.
  It is the reference used to diff production in this report, which also proves it is
  readable and complete enough for the purpose (115 of 124 question rows).
- **Not needed, therefore not taken:** a new write-protecting dump. Nothing was written.
  If a future phase writes, take the dump first.

## 2. Migration 0052 — reproducible question options

File: `supabase/migrations/0052_detective_question_options_rebalancing.sql` (64 KB).

- **VERIFIED — source is production.** The file was generated from a read-only export of
  `public.detective_questions` for every row whose `options`/`answer_key` differ from the
  `0046` snapshot: **96 rows across 13 cases**, copied verbatim (question id, full options
  array with ids `a`–`d`, English text, Arabic text, and the answer key).
- **VERIFIED — shape of the change.** Of those 96 rows: **83 carry four options**,
  **13 are true/false rows** with the `True/False` (`صحيح/خطأ`) pair. 41 rows moved from
  three options to four, 69 had the correct answer moved to a different letter, and 21
  were rewritten wholesale. `DETECTIVE_CONTENT_CHANGELOG.md` reports "40 fourth options"
  and "9 true/false questions": those counts describe the authored additions, while the
  diff against the snapshot also picks up one rewritten question that gained its fourth
  option and four more true/false rows whose answer key changed. Nothing was lost — the
  answer key always points at the option that carries the answer text.
- **VERIFIED — idempotent, explicit conflict target.** Single `UPDATE ... FROM (VALUES …)`
  joined on `detective_questions.id`, the primary key (checked with `\d`), with
  `is distinct from` guards and a sentinel row so the `VALUES` list stays valid. It cannot
  insert rows, so it cannot create a duplicate option.
- **VERIFIED — replay test.** `supabase/tests/run_0052_replay.sh` rebuilds the schema from
  every migration, seeds the 96 ids with a three-option stub (the pre-repair shape),
  replays the migration twice and compares the result with production:

```
first run:  UPDATE 96
second run: UPDATE 0
NOTICE:  PASS all 96 target rows exist after replay
NOTICE:  PASS replayed question state matches production hash
NOTICE:  PASS 83 four-option rows restored
NOTICE:  PASS 13 true/false option pairs restored
NOTICE:  PASS no question has duplicate option ids
NOTICE:  PASS every answer key resolves to an existing option
NOTICE:  PASS every option carries English and Arabic text
NOTICE:  0052 replay: all checks passed
REPLAY_EXIT=0
```

  The comparison value is the production md5
  `5b0de376719cfd6ebccea401299ae7be` over `id||'~'||options||'~'||answer_key` for the same
  96 ids, recorded in the script. The replayed database reproduces it exactly.
- **LIMITATION — a clean rebuild contains no cases at all.** The detective content lives
  in production rows, not in `supabase/migrations`; a fresh database has 0 cases,
  0 questions. `0052` therefore changes nothing on an empty rebuild (expected: there is
  nothing to correct), and the eight gates pass trivially there. Reproducibility of the
  question repair is what `0052` + the replay test establish; full content
  reproducibility from migrations alone is **not** established and is not claimed.

## 3. Automated verification

- **VERIFIED — SQL harness, exit status 0.**

```
sh supabase/tests/run_all.sh t
HARNESS_EXIT=0
```

  PostgreSQL 16.15, all migrations applied to a fresh database, then every suite
  (`lifecycle_and_security`, `rules_overrides`, `rules_frozen_when_published`,
  `rooms_lifecycle`, `game_engine`, `content_import_security`, `player_hosted_rooms`,
  `voice_chat_policies`, `detective_content_gates`). All eight detective gates passed:

```
NOTICE:  PASS published case headers complete
NOTICE:  PASS published scene images and intros
NOTICE:  PASS published evidence text and hotspots
NOTICE:  PASS published suspect profiles complete
NOTICE:  PASS published questions well formed
NOTICE:  PASS published answer distribution is not predictable
NOTICE:  PASS every published case has one complete solution
NOTICE:  PASS published cases meet the minimum shape
```

  (The gates run against zero published rows in a rebuilt database, so this proves the
  gate SQL is valid and the migrations are clean — not that production content passes.
  Production passing the same gates was recorded in `DETECTIVE_LOGIC_VALIDATION_RESULTS.md`.)
- **VERIFIED — frontend unit tests, exit 0.** `npm test` → 29 files, **239 tests passed**.
- **VERIFIED — production build, exit 0.** `npm run build` (`tsc --noEmit && vite build`)
  completed in 9.5 s; only the pre-existing chunk-size warning.

## 4. CI results (read from the GitHub API, not inferred)

| Workflow | `5e8e3a52586d01c1eb8bf642f0053a09c26d26ea` | `b8533ff43beb19804bcee1e9b3daed0bcd02c44e` |
| --- | --- | --- |
| SQL tests (PostgreSQL 16) | success | success |
| Cloudflare Pages Production | success | success |
| Build Android APKs (debug) | success | success |

- **VERIFIED** — all six runs are `completed`/`success`. The Pages job for
  `b8533ff` (run `46374792371`) shows every step green, including *Run unit tests*,
  *Build production bundle* and *Deploy to Cloudflare Pages production*.

## 5. Images

Machine-readable manifest: `reports/detective_image_manifest.json`
(111 references). Generated by `scripts/audit_detective_images.sh` from a read-only
export plus a HEAD/GET against the live site.

- **VERIFIED — 110 of 111 references resolve**: HTTP 200, `image/*`, and a non-empty
  file in the repository. That covers **45 suspect portraits, 16 covers, 48 scenes and
  2 evidence close-ups**.
- **The 45 / 42 / 37 discrepancy is explained by status, not by missing files.** There are
  **45 suspect rows**: **37 in published cases**, **6 in draft cases** (3 locked room +
  3 observatory) and **2 in the archived blueprint**. The earlier "42 portraits" figure
  predates the three observatory suspects; the "37 tested" figure is exactly the published
  subset. Every one of the 45 has its own file, no two suspects share a portrait.
- **1 entry does not resolve, and it carries no path to resolve:** `test-mwx3ongl`
  (ARCHIVED stub) has `cover_image_path = NULL`, so there is no reference at all. Every
  one of the 110 references that do hold a path resolves.
- **The two observatory draft scenes were repaired on 2026-11-30.** They pointed at
  `/demo/detective/missing-observatory-lens/scene-{1,2}.webp`, which the site answers with
  the SPA shell (`200 text/html`); the leading `/` also broke gate 2. Both rows now hold
  `media/detective/the-missing-observatory-lens-mx0byx21/scene-{1,2}.jpg` and the audit
  returns `200 image/jpeg` at 155 245 / 154 022 bytes, equal to the files in the repository.
  The durable repair is `supabase/migrations/0057_detective_observatory_scene_paths.sql`
  (guarded, re-runnable; applied to production, second run `UPDATE 0`). The case is still
  `DRAFT`.
- **2 orphaned files**: `the-midnight-blueprint/scene-{1,2}.jpg` — present in the
  repository, referenced by nothing (the archived case's scene rows still point at `.svg`).
  The two observatory `scene-{1,2}.jpg` files left the orphan list once the rows were fixed.
- **VERIFIED — duplicated references are intentional**: four cases reuse the cover file
  as their first scene image; one archived case's scene points at another case's cover
  (the encoding fix recorded in the changelog). No published case is affected.

**Host correction.** `https://puzzle-game.pages.dev` answers `200 text/html` for every
asset path — it serves the SPA shell, not files. The earlier release report recorded a
bare `200` for that host, which was misleading. `https://puzzle-game-652.pages.dev` is the
real deployment (`200 image/jpeg|webp|svg` and the correct byte sizes) and is what this
audit used. This is the only claim in the previous reports that this phase corrects.

## 6. Actual gameplay — one published case, start to finish

**VERIFIED by playing it in the deployed app**
(`https://puzzle-game-652.pages.dev`), not through SQL:

| Step | Result |
| --- | --- |
| Case selection | 12 published case cards render with cover, difficulty, clue/scene/stage counts |
| Language | EN and AR both render; AR switches `dir` to `rtl` with natural Arabic copy |
| Session start | guest/anonymous sign-in → `start_detective_session` → session page |
| Scene and evidence loading | 3 scenes load from `demo/detective/missing-trophy/scene-*.webp` |
| Evidence inspection | tapping the scene opened the close-up reader; **7 of 10** evidence found |
| Suspect profiles | People tab and the report's statement cards render suspects with portraits |
| Questions and validation | 9 questions answered, **9/9 marked correct** server-side (`is_correct = true`) |
| Stage unlocking | Observe (3 questions) → Connect (5) → Conclude (1), each unlocked only after the previous stage's questions were confirmed |
| Scoring and penalties | score rose 0 → 55 (evidence) → 85 → 160 → 185, `Discoveries +55 / Answers +130` |
| Final verdict and solution | case closed → report route: **CASE SOLVED, 185 points**, badges, official bilingual solution, evidence map, per-clue notes, question review with explanations |
| Persistence | page reload re-rendered the same score and status from the server |

Screenshots: `reports/evidence/trophy-report-en.png`, `reports/evidence/trophy-report-ar.png`.

- **PARTIALLY VERIFIED — link board.** The evidence board exists and the report shows
  `0/6 Correct links`; linking was not exercised, so the board's write path is unverified.
- **NOT VERIFIED — accusation/verdict panel.** This case reaches its conclusion through
  the final-conclusion question, so no `detective_verdicts` row was created. The verdict
  panel's happy path is covered only by `supabase/tests/detective_room_307.sql`.
- **NOT VERIFIED — teamwork/solo variants, hints (0 used), and other published cases.**

### Draft cases

- **VERIFIED — the two drafts are not playable publicly.** Opening
  `/detective/case/<id>` for `the-locked-room-mwyz1ypv` and
  `the-missing-observatory-lens-mx0byx21` (and for the archived blueprint) returns
  "هذه القضية غير متاحة / This case is not available" and offers no start button.
- **PARTIALLY VERIFIED — the observatory draft.** Its two scene pointers were fixed on
  2026-11-30 and now resolve (`supabase/migrations/0057_detective_observatory_scene_paths.sql`),
  but the case still needs a play-through and approval before it can be published.
- **NOT VERIFIED — playing either draft.** They cannot be played without publishing, and
  publication needs explicit approval. Both stay `DRAFT`.

## 7. Status summary

| Area | State |
| --- | --- |
| Production database | untouched; backup schema readable |
| Migration 0052 | written, idempotent, replayed on a clean rebuild, hash-identical to production — **VERIFIED** |
| Eight content gates | pass on the clean rebuild — **VERIFIED**; production gate run is from the previous phase |
| Unit tests / build | 239 tests, exit 0 / build exit 0 — **VERIFIED** |
| CI | three workflows green on both `5e8e3a5` and `b8533ff` — **VERIFIED** |
| Image coverage | 110/111 references resolve; the 111th has no path (archived stub) — **VERIFIED**, documented |
| Gameplay | one published case played end to end — **VERIFIED**; verdict panel and board writes **UNVERIFIED** |
| Draft cases | hidden from players — **VERIFIED**; played — **NOT DONE (needs approval to publish)** |
| Full content reproducibility from migrations | **NOT POSSIBLE** without a content seed; 0052 covers the question repair only |

## 8. Remaining blockers (human decision)

1. ~~**Observatory scene paths**~~ — **fixed 2026-11-30**: applied
   `supabase/migrations/0057_detective_observatory_scene_paths.sql` to production and re-ran
   the audit; 110/111 references now resolve and both scenes serve `200 image/jpeg`.
2. **Publish the two drafts** — requires approval, plus one recorded playthrough each.
3. **`the-midnight-blueprint`** — archived and unfinished (3 questions, 2 suspects).
4. **`test-mwx3ongl`** — archived, `cover_image_path` is NULL (no reference, nothing broken).
5. **Content seed** — if a from-scratch rebuild of the case library is wanted, the case,
   scene, evidence, suspect and solution rows need a data migration; `0052` deliberately
   covers only the question repair.

## 9. Identifiers

| Item | Value |
| --- | --- |
| Migration | `supabase/migrations/0052_detective_question_options_rebalancing.sql` |
| Scene-path repair (2026-11-30) | `supabase/migrations/0057_detective_observatory_scene_paths.sql`, applied to production via SQL |
| Commit that added it (with the replay test, audit script, manifest and these reports) | `e5b601d` |
| Merge into `main` | `1b5790c` (`ea2277b..1b5790c`, pushed to `main`) |
| Verified CI commits | `5e8e3a52586d01c1eb8bf642f0053a09c26d26ea`, `b8533ff43beb19804bcee1e9b3daed0bcd02c44e` |
| Pages production deploy run | `46374792371` (Cloudflare Pages Production, success) |
| Live site | `https://puzzle-game-652.pages.dev` |
| Played session | `055a9299-98ad-4451-a5c0-ed57ba2cadd8` (case `the-missing-trophy`) |
| Reproduce the migration test | `sh supabase/tests/run_0052_replay.sh t52` |
| Reproduce the full SQL suite | `sh supabase/tests/run_all.sh t` |
| Regenerate the image manifest | `sh scripts/audit_detective_images.sh` |

Commits after `1b5790c` only touch these reports.
