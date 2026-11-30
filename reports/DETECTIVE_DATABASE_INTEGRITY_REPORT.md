# Detective Mode — Database Integrity Report

Project: `zrbvgtqspekxrnnzegwh` (production). All figures below were read from
production after the repair.

## Row counts

| Table | Rows |
| --- | --- |
| `detective_cases` | 16 (12 published, 2 draft, 2 archived) |
| `detective_case_versions` | 16 |
| `detective_scenes` | 48 |
| `detective_evidence` | 143 |
| `detective_suspects` | 42 |
| `detective_questions` | 124 |
| `detective_confrontations` | 129 |
| `detective_statements` | 51 |
| `detective_stages` | 48 |
| `detective_hints` | 50 |
| `detective_timeline_events` | 71 |
| `detective_solutions` | 15 |
| `detective_sessions` | 15 (untouched) |
| `detective_player_progress` | 18 (untouched) |
| `detective_submissions` | 49 (untouched) |

## Integrity statements

* **No deletions.** Every write was `UPDATE` or `INSERT … WHERE NOT EXISTS`. No
  `DELETE`, `TRUNCATE`, `DROP` or cascade was issued against a content table.
* **Ids preserved.** Case, version, scene, evidence, suspect, question and stage
  ids are unchanged. The only ids introduced are new rows (three locked-room
  questions, the observatory rows) and the archive status of one test case.
* **Player data untouched.** Sessions, progress, submissions and score events were
  counted before and after and were not written to.
* **Referential integrity.** Every confrontation points at an evidence row of its
  own case version; every question links at least one existing evidence id; every
  portrait path resolves inside `public/media/detective/`.
* **Backup.** `schema detective_backup` holds `snapshot_0046_questions`,
  `snapshot_0046_suspects` and the related tables captured before the first write
  (115 questions, 42 suspects at that moment). They are still present and are the
  rollback source.
* **Bilingual completeness.** 0 evidence rows missing English description, 0
  missing Arabic description, 0 published suspects missing any Arabic dossier
  field, 0 published questions missing an Arabic prompt or explanation.
* **Path hygiene.** 0 published image paths that are absolute, contain spaces, or
  end in `.svg`.

## Known gaps

* One case version has no solution row — the archived test case, which is expected.
* Migration `0051` records only the reproducible part of the question-shape
  normalisation. The 40 authored fourth options and the answer-letter rebalance
  were applied to production directly; a database rebuilt from migrations alone
  would need that block reapplied (see `DETECTIVE_REMAINING_ISSUES.md`).
