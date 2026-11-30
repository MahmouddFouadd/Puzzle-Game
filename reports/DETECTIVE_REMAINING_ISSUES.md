# Detective Mode — Remaining Issues

Ordered by what a human should look at first. Nothing here blocks the published
cases from being played; each item is either a deliberate deferral or a gap in what
could be verified from this environment.

## 1. Two completed cases are still drafts

* `the-locked-room-mwyz1ypv` — content complete (portraits, 7 evidence, 6 questions,
  9 confrontations, solution) but the case row is `DRAFT`.
* `the-missing-observatory-lens-mx0byx21` — rebuilt from nothing to complete and
  still `DRAFT`.
* Why: neither has been played end to end. Publishing an untested case is exactly
  what the release rules forbid.
* To unblock: play both once in the app, confirm stage unlocking, scoring and the
  verdict screen, then flip `detective_cases.status` to `PUBLISHED`.

## 2. The Midnight Blueprint is archived and unfinished

It has 3 questions and 2 suspects, is `ARCHIVED`, and was not written out. A cover
and two scene images now exist for it. Decide whether to finish it (needs suspect
dossiers, evidence text, questions, solution) or leave it archived.

## 3. Playtesting

No case has been played through by this work. Everything claimed about difficulty,
pacing and question fairness rests on reading the content, plus the automated gates.
The most valuable next step is one recorded playthrough per case.

## 4. Questions authored directly in production

The 40 fourth options that turned every three-option question into a four-option
question exist in production rows and are listed by id in the changelog, but they
are not in a migration: `0051` only carries the reproducible part (true/false option
pairs and contiguous option ids). A database rebuilt from `supabase/migrations`
alone would need those 40 option texts reapplied before gate 5 passes. Fixing this
properly means dumping those rows into a `0052` insert/update block.

## 5. CI results not read back

Workflows were triggered by the push to `main`; the live site and its assets were
verified over HTTP, but the SQL-tests job conclusion and the APK build were not
inspected, and `npm run build` / unit tests were not run locally after merging
upstream's `imageUrl` refactor.

## 6. Local migration harness

`sh supabase/tests/run_all.sh t` was last run green **before** `0050` was edited
(`FORENSIC`/`DOCUMENT` → `FACT`, hint penalties to negative) and before `0051`
and the gate changes. Those edits are small and were applied to production
successfully, but the harness has not been re-run against the final tree in this
session.

## 7. Evidence coverage

All 143 evidence rows carry bilingual public text, but the English descriptions for
the older cases came from the original content, not a rewrite. If the product wants
the same voice as the new cases everywhere, another pass over the 12 cases'
evidence prose is worth doing.
