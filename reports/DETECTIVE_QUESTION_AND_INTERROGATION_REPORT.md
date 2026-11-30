# Detective Mode — Questions and Interrogation Report

## Questions

| Metric | Before | After |
| --- | --- | --- |
| Rows | 115 | 124 |
| Questions with no linked evidence | 0 | 0 |
| Multiple-choice questions with four options | partly (3 or fewer) | 100 % |
| True/false rows with two labelled options | 0 (empty array) | 100 % |
| Placeholder "yes is always correct" questions | 21 | 0 |
| Max share of one answer id in a published case | up to 100 % | ≤ 45 % in every case |

Rewritten sets:

* **Room 307 v2** — 9 questions rebuilt around the encoder log, camera shutdown,
  card-reader entry, blood direction, shoe print and the audited invoices.
* **The Last Painting** — 9 questions rebuilt around clock drift, the corrected
  access interval, the separated traces and the ownership-transfer motive.
* **The Locked Room** — 3 questions rewritten (clip, shelf, key ledger) plus 3 new
  ones (means, threshold scuff direction, final reconstruction).
* **All other published cases** — 40 questions gained a fourth authored option and
  the answer letters were rebalanced.

Every question in every published case now has: a prompt in English and Arabic, an
explanation in English and Arabic, at least one linked evidence id, and an answer
key that resolves to one of its own options (or a `from/relation/to` triple for
evidence-relationship questions).

## Interrogation

| Metric | Before | After |
| --- | --- | --- |
| Confrontation rows | 24 | 129 |
| Cases with interrogation content | 2 | 13 (all published + the draft observatory) |
| Rows that reveal a contradiction | few | 46 |
| Statements | 0 for most cases | 6 for the locked room, 3 for the observatory |

Design rules followed for each confrontation row:

1. The evidence used belongs to the same case as the suspect.
2. The response is written in the suspect's voice and stays plausible — an innocent
   suspect answers with a reason their alibi holds, a guilty one defends the
   indefensible.
3. `reveals_contradiction` is set only where a record actually contradicts the
   claim; purely defensive answers are marked `false` and carry fewer points.
4. Nothing in a response tells the player the answer outright; the player has to
   connect the dossier, the evidence and the response.
