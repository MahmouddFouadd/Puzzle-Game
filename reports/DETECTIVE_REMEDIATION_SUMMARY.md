# Detective Mode — Remediation Summary

Scope: the full Detective Mode content repair requested for MYSTO / Friends Zone
(investigations, suspect dossiers, interrogation, images, bilingual copy, QA,
release), executed against the production Supabase project `zrbvgtqspekxrnnzegwh`
and the repository `MahmouddFouadd/Puzzle-Game`.

## What was wrong before the repair

| Area | State found in production |
| --- | --- |
| Cases | 16 rows: 12 published, 3 draft, 1 archived test case |
| Suspects | 42 rows, **none** had a portrait; most had no Arabic relationship/alibi/motive |
| Questions | 115 rows; 21 of them were placeholder "yes" questions where the same option was always correct, and only a stable option id was ever correct across the rest |
| Interrogation | Confrontations existed for two cases only; 24 rows in total |
| Drafts | `the-missing-observatory-lens-mx0byx21` had two scenes and broken image paths, no stages, evidence, suspects, questions, hints or solution |
| Test row | `test-mwx3ongl` was a published-looking empty case pointing at a nonsense image path |

## What the repair changed

1. **Images** — 45 suspect portraits and 8 scene/cover images were generated and
   committed under `public/media/detective/<case>/…` and written into the rows.
   Every published suspect now has its own portrait; no portrait is reused.
2. **Suspect dossiers** — all 42 suspects now carry description, relationship,
   alibi and motive in English *and* Arabic, a written background and a timeline.
3. **Questions** — 9 questions rewritten for `room-307-v2`, 9 for the painting
   case, 3 for the locked room, 3 new ones added to the locked room, and:
   * every multiple-choice question now has four real options (40 authored
     fourth options were added),
   * every true/false question carries its two labelled options,
   * the correct option position was rebalanced per case so that no option id
     accounts for more than 45 % of a case's answers.
4. **Interrogation** — 111 evidence-linked confrontations were added (129 total),
   most of them carrying `reveals_contradiction` and a point value, plus six
   statements for the locked room and timeline anchors for the file-09 case.
5. **Observatory draft** — rebuilt end to end (3 stages, 7 evidence rows,
   3 suspects with portraits, 3 statements, 4 timeline events, 6 questions,
   3 hints, a solution and 9 confrontations). It remains **DRAFT** because it has
   not been played.
6. **Test case** — archived instead of deleted, and its image path corrected.
7. **Gates** — `supabase/tests/detective_content_gates.sql` added to
   `supabase/tests/run_all.sh`; run against production, all eight checks pass.

## Status

* Production content: **repaired and verified by query** (gates g1–g8 = 0 failures).
* Code/manifest: committed (`1c59665`) and merged with `main` (`5e8e3a5`), pushed.
* Case playthrough inside the running app: **not performed** (no browser session
  was used to play a case start to finish).
* Images: produced with the built-in image generator, **not with Canva**.

---

## Follow-up — 2026-11-30

The verification and reproducibility gaps recorded here are closed or explicitly listed in
`DETECTIVE_FINAL_ACCEPTANCE_REPORT.md`: migration `0052` plus a replay test, a full image
manifest, the SQL harness and unit tests re-run, CI conclusions read from the API, and one
published case played end to end. `DETECTIVE_REMAINING_ISSUES.md` lists what is left.
