# Detective Mode — Remaining Issues

Updated 2026-11-30 after the verification and reproducibility phase. Full evidence is in
`DETECTIVE_FINAL_ACCEPTANCE_REPORT.md`. Ordered by what a human should look at first.

## 1. The observatory draft's two scene paths — fixed 2026-11-30

`the-missing-observatory-lens-mx0byx21` scene 1 and scene 2 pointed at
`/demo/detective/missing-observatory-lens/scene-{1,2}.webp`. Those files do not exist (the
site answers those routes with the SPA shell, `200 text/html`), and the leading `/` violated
gate 2. Both rows now point at `media/detective/the-missing-observatory-lens-mx0byx21/scene-{1,2}.jpg`.

* The repair is `supabase/migrations/0054_detective_observatory_scene_paths.sql`: two
  updates keyed by scene id, guarded on the current value, so re-running is a no-op. It was
  applied to production on 2026-11-30 (second run: `UPDATE 0`).
* Re-running `sh scripts/audit_detective_images.sh` resolves both rows: `200 image/jpeg`,
  155 245 and 154 022 bytes, identical to the files in the repository, with a non-empty
  local file. `verified_ok` went from 108 to 110 of 111; the two observatory `scene-*.jpg`
  files are no longer reported as orphans. (Verified: `reports/detective_image_manifest.json`.)
* Nothing player-facing changed: the case is still `DRAFT`.

## 2. Two completed cases are still drafts

* `the-locked-room-mwyz1ypv` and `the-missing-observatory-lens-mx0byx21` stay `DRAFT`.
* Verified this phase: both are hidden from players (the case route answers "this case is
  not available"), so they cannot be played without publishing.
* To unblock: play both once in the app, confirm stage unlocking, scoring and the verdict
  screen, then flip `detective_cases.status` to `PUBLISHED` (needs approval).

## 3. The Midnight Blueprint is archived and unfinished

3 questions, 2 suspects, `ARCHIVED`, cover present, scene rows still `.svg`.
Decide whether to finish it or leave it archived.

## 4. Playtesting is one case deep

`the-missing-trophy` was played end to end in the deployed app (9/9 answers, 185 points,
solution screen, reload persistence, Arabic RTL). The other 11 published cases, the
evidence-link board write path and the accusation/verdict panel have not been exercised
through the UI — the verdict path is covered only by `supabase/tests/detective_room_307.sql`.

## 5. A from-scratch rebuild has no case library

Resolved for the question repair: `supabase/migrations/0052_detective_question_options_rebalancing.sql`
now carries the 96 affected question rows and is replay-tested
(`supabase/tests/run_0052_replay.sh`). Still open: cases, scenes, evidence, suspects,
solutions and confrontations exist only as production rows, so a database rebuilt from
`supabase/migrations` has zero cases and the content gates pass trivially there.

## 6. CI and the local harness — closed

* CI read from the GitHub API: SQL tests, Cloudflare Pages Production (unit tests + build +
  deploy steps) and Android APK all `success` for `5e8e3a5` and `b8533ff`.
* `sh supabase/tests/run_all.sh t` re-run on the final tree: exit 0, eight gates pass.
* `npm test` 239 passed, `npm run build` exit 0.

## 7. The archived test case has no cover

`test-mwx3ongl` is `ARCHIVED` with `cover_image_path = NULL`. Harmless; set a cover or
leave it.

## 8. Evidence prose in the older cases

All 143 evidence rows carry bilingual public text, but the English descriptions of the ten
older cases came from the original content, not a rewrite. A voice pass is optional.
