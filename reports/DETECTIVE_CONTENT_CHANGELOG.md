# Detective Mode — Content Changelog

All changes are targeted `UPDATE`/`INSERT` statements. No row was deleted, no
UUID changed, and no player progress, session, score or submission row was
touched. A snapshot of the pre-repair state was taken into the
`detective_backup` schema (`snapshot_0046_*` tables) before the first write.

## Migrations added

| File | Contents |
| --- | --- |
| `0046_detective_complete_content.sql` | backup snapshot, 42 portraits, covers and case copy, scene intros, 12 English evidence descriptions, 21 admin Arabic explanations |
| `0047_detective_suspect_profiles.sql` | all 42 suspect dossiers (bilingual relationship/alibi/motive, background, timeline) |
| `0048_detective_question_quality.sql` | 9 rewritten questions for Room 307 v2, 9 for the painting case, 3 for the locked room, 3 new locked-room questions |
| `0049_detective_interrogations.sql` | confrontation sets for every case, locked-room statements, file-09 timeline |
| `0050_detective_observatory_lens.sql` | the full observatory case rebuild |
| `0051_detective_question_shape.sql` | reproducible part of the question-shape normalisation (true/false option pairs, contiguous option ids) |
| `0052_detective_question_options_rebalancing.sql` | the 96 question rows whose options/answer keys changed in the rebalancing (VALUES + PK update, re-runnable) |
| `0057_detective_observatory_scene_paths.sql` | the two observatory draft scenes moved off the non-existent `/demo/...webp` routes onto `media/detective/the-missing-observatory-lens-mx0byx21/scene-{1,2}.jpg` (guarded, re-runnable). Numbered 0057 because `main` took `0053_detective_phase1_content_integrity_guard.sql` and then 0054–0056 while this repair was in flight. |

## Applied to production

1. **Case copy** — titles, briefings, objectives and cover paths for the three
   cases whose covers were missing; four scene introductions for the locked room.
2. **Portraits** — 42 rows updated to `media/detective/<case>/suspects/<name>.jpg`.
3. **Suspect dossiers** — 42 rows: `background`, `description`/`_ar`,
   `relationship`/`_ar`, `alibi`/`_ar`, `motive`/`_ar`, `timeline`.
4. **Questions**
   * 21 placeholder questions replaced with case-specific four-option questions
     that require a specific piece of evidence; explanation added in both
     languages.
   * 3 new locked-room questions inserted (total 6 for that case).
   * 40 three-option multiple-choice questions received a fourth, wrong but
     plausible option written against the case's own evidence. The authored text
     lives in production rows; the reproducible part is migration `0051`.
   * 9 true/false questions with an empty option array received the standard
     `True/False` (صحيح/خطأ) option pair.
   * Correct-option positions were rotated per case so that answer letters are
     spread across `a`–`d`; the answer key moved with its own option text, so no
     answer changed meaning.
5. **Interrogation** — 111 new confrontation rows (129 total). Each points at an
   evidence row of the same case; most mark a real contradiction and carry points.
6. **Observatory** — 3 stages, 7 evidence rows, 3 suspects, 3 statements,
   4 timeline events, 6 questions, 3 hints, 1 solution, 9 confrontations.
   Draft status deliberately left `DRAFT`.
7. **Archive** — `test-mwx3ongl` status set to `ARCHIVED`; its broken image path
   corrected.

## Not changed

Suspect, evidence, question, stage, scene and case ids; every published status
except the archived test case; all game, session and progress tables.
