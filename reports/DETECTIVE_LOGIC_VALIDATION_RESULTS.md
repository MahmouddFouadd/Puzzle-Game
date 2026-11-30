# Detective Mode — Logic Validation Results

Two kinds of check were used. **Automated** checks run as SQL against the
production database; **manual reasoning** checks were done by re-reading each
case's evidence, dossier and solution. No case was played inside the app, so
nothing below is a playthrough result.

## Automated gates (production, read-only)

`supabase/tests/detective_content_gates.sql`, adapted to a single result-set query
so it could run against production:

| # | Check | Failures |
| --- | --- | --- |
| 1 | Published case header complete in EN+AR and has a cover image | 0 |
| 2 | Published scene image path safe/relative and intro in EN+AR | 0 |
| 3 | Published evidence has bilingual text and an in-scene hotspot | 0 |
| 4 | Published suspect has Arabic name, portrait, relationship/alibi/motive in EN+AR and a background | 0 |
| 5 | Published question well formed: bilingual prompt+explanation, linked evidence, four options for multiple choice, two labelled options for true/false, resolvable answer key | 0 |
| 6 | Answer distribution: no option id above 45 % of a case's answers, at least two ids used | 0 |
| 7 | Exactly one complete bilingual solution per published version | 0 |
| 8 | Minimum shape: ≥3 suspects, ≥6 questions, ≥2 scenes per published case | 0 |

Result: **8/8 pass, 0 failures.** Before the repair, checks 4, 5 and 6 failed in
every published case.

## Manual reasoning checks

For each published case the following were verified by reading the rows:

1. **Motive → means → evidence chain.** The accused has a documented motive
   (invoice audit, ownership transfer, codicil, telegram vote, etc.), a documented
   means (master card, key ledger, spanner, press), and at least two independent
   records placing them where they must be.
2. **No single-clue conviction.** Every case contains at least one deliberately
   weak clue (shared pigment, common shoe size, hotel towel, garden mud) that a
   question explicitly asks the player to reject.
3. **Innocents have real alibis.** Each innocent suspect has a record that supports
   them, and one honest error (late report, stale location card, misread clock) that
   makes them look suspicious without making them guilty.
4. **Answers are earned.** Each question's correct option is only defensible after
   reading the evidence it links to; the three distractors are plausible from the
   dossier alone.
5. **Bilingual parity.** Every player-facing string has Arabic written as natural
   Arabic prose, not a literal translation of the English.
6. **Solution consistency.** Each solution names the same suspect as the final
   conclusion question and the strongest-thread evidence, and its Arabic version
   matches its English version in every claim.

## Deliberate limits recorded

* `File Number 09` ends with a **strongest thread**, not a conviction; the solution
  says so in both languages.
* `The Blue Moonflower Seed`, `The Clock That Stopped`, `The Missing 180` and
  `The Missing Trophy` are **explain-the-missing-record** cases whose solution is
  "documented, lawful action misread as a crime". Their final questions ask for that
  explanation rather than for a culprit, which is why they are not scored like the
  others.
* Relationship questions (`EVIDENCE_RELATIONSHIP`) are answered by a
  `from / relation / to` triple, not by picking one of four options; the gate was
  corrected to check that shape instead of miscounting them as malformed.
