# DETECTIVE COMPLETION REPORT

**Mode status:** playable end to end on 12 published cases; two classes of defect closed in code this session.

## 1. Investigation journey — what exists

| Step | Implementation | State |
| --- | --- | --- |
| Case introduction | `DetectiveSession` intro overlay + `briefing`/`objective` from the catalogue | working |
| Crime-scene inspection | `SceneViewer` + `detective_inspect` (40 taps/min guard), warm/cold feedback | working |
| Evidence discovery | `detective_discoveries` + `detective_add_score('DISCOVERY')` | working (race fixed in `0036`) |
| Witness interviews | `detective_statements` via `get_detective_session_payload` | working |
| Suspect investigation | `InterrogationPanel` + `detective_confront` | working |
| Timeline reconstruction | `detective_timeline_events` (+ `timeline_hidden`), verdict timeline grading | working; one case lacks data |
| Forensic laboratory | `LabPanel` + `detective_lab_request` (release countdown) | working |
| Contradiction analysis | `detective_contradictions` surfaced in report | working |
| Evidence board | `Board.tsx`, relations `SUPPORTS/CONTRADICTS/TEMPORAL/CONTEXTUAL` | working |
| Confrontation | `detective_confront` with evidence selection | working |
| Final accusation | `VerdictPanel` + `detective_submit_verdict` (captain-only) | working |
| Verdict / resolution / report | `detective_report`, `DetectiveReport` | working |

## 2. Question types — completed this session

Server grading existed only for `option_id`, `TRUE_FALSE`, `EVIDENCE_RELATIONSHIP` and free text. The
following were therefore **mis-graded as free text** (always wrong) and are now implemented in
`0036` (SQL) and `src/pages/DetectiveSession.tsx` (player UI):

| Type | Answer shape | UI |
| --- | --- | --- |
| `MULTIPLE_SELECT` | `{option_ids:[…]}` order-insensitive set match | checkbox group |
| `EVIDENCE_IDENTIFICATION` | `{evidence_ids:[…]}` set match (or `option_id` when authored with options) | evidence checkboxes / radio |
| `EVENT_ORDERING` | `{order:[…]}` exact sequence | ordered list with ↑/↓/remove |
| `EVIDENCE_COMPARISON` | `{a,b}` unordered pair of discovered evidence | two selects |
| `CONFIDENCE` | `{value:'FACT'|'INFERENCE'|'PROBABILITY'|'ASSUMPTION'}` | four buttons |

The SQL and the client agree on these shapes; existing types keep their exact previous behaviour, so no
published question changes meaning.

## 3. Studio — still incomplete

Present: case create/edit, scenes, hotspot editor, evidence, suspects, questions, hints, publish/validate
RPCs (`validate_detective_case`, `publish_detective_case`), lab/confrontation/verdict authoring tables.

Missing (not built this session):
* Full-investigation preview for staff.
* Readiness dashboard (timeline empty, answers missing, cover missing, verdict criteria incomplete).
* Case-pack import/export **in the UI** (the pack library and SQL generator exist in `scripts/`).
* Bulk evidence/suspect spreadsheet import.

## 4. Scoring

`detective_add_score` writes `detective_score_events` and is **not** client-executable. `0036` makes every
mutating RPC serialise on the session row and prevents double awards; `0037` adds the DB-level invariant.

## 5. Known content gaps

* **File Number 09** — published with 0 timeline events (9 evidence, 10 questions, 4 suspects). Timeline
  grading for it is effectively empty; needs authoring or archiving.
* Three empty drafts ("Test", "The Locked Room", "The Missing Observatory Lens").
* "The Midnight Blueprint" archived mid-authoring (2 scenes / 3 evidence).
* "Room 307" and "Room 307 – Version 2" are near-duplicates; one should be archived.

## 6. Tests

`src/detective/validation.test.ts` covers the client matcher (including `MULTIPLE_SELECT`). Server-side
grading is written in SQL and **not executed** here (no Postgres binary). Verification steps are the first
unchecked item in `PROGRESS.md`.
