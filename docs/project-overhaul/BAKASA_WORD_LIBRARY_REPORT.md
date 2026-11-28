# BAKASA WORD LIBRARY REPORT

## 1. Current state (verified read-only)

| Fact | Value |
| --- | --- |
| `bakasa_words` rows | **611** (the brief's "15" is stale) |
| Columns | `id`, `category_id` (FK), `word_ar`, `word_en`, `active`, `created_at` |
| Uniqueness | `UNIQUE (category_id, word_ar)` |
| Difficulty | **no difficulty column** — cannot filter by difficulty today |
| Language | no `language` column; Arabic is implied, English is an optional translation |
| Tags | none |
| Validation status | only `active` boolean |
| Bulk import | **none** — `BakasaAdmin` adds one word/category at a time |

## 2. Gap against the brief

| Requirement | Status |
| --- | --- |
| ≥3,000 Arabic words | 611 — **not met** |
| ≥1,500 English words | unknown split (`word_en` default `''`); **not met** as a verified count |
| Category coverage (25 categories) | categories table exists; coverage **NOT VERIFIED** |
| Stable ID | yes (`uuid`) |
| Difficulty 1–3 | **missing column** |
| Language field | **missing** (Arabic implied) |
| Clue / tags | **missing** |
| Duplicate detection | DB-level only per `(category, word_ar)`; no cross-category or spelling-variant check |
| Offensive/unplayable filter | **none** |
| Admin bulk import | **none** |

## 3. Migration required first (proposed, not created)

```sql
alter table public.bakasa_words add column if not exists difficulty smallint not null default 2
  check (difficulty between 1 and 3);
alter table public.bakasa_words add column if not exists language text not null default 'ar'
  check (language in ('ar','en','arz'));          -- 'arz' = Egyptian Arabic
alter table public.bakasa_words add column if not exists clue text;
alter table public.bakasa_words add column if not exists clue_ar text;
alter table public.bakasa_words add column if not exists tags text[] not null default '{}';
alter table public.bakasa_words add column if not exists review_status text not null default 'APPROVED'
  check (review_status in ('PENDING','APPROVED','REJECTED'));
create unique index if not exists bakasa_words_ar_unique on public.bakasa_words (lower(trim(word_ar)));
```

Plus a `bakasa_import_words(jsonb)` staff RPC that validates, normalises (trim, collapse spaces, unify
alef/ya/ta-marbuta), rejects duplicates and profanity, and returns a per-row report — so a 3,000-row import is
one call, not 3,000 UI operations.

## 4. Why no bulk content was produced in this session

Writing 3,000 Arabic words with English equivalents, category, difficulty and review status is an editorial
task, not a code-generation task: a generated list at that volume would contain duplicates, mistranslations
and unplayable entries, which the brief explicitly forbids ("do not inflate the database with meaningless or
duplicated entries"). The honest path is curated batches of 200–300 reviewed words against the import RPC.

## 5. Expansion plan

1. Apply the schema migration above (after `0035`–`0039`, separate review).
2. Add `bakasa_import_words` + admin CSV/JSON import screen.
3. Seed batches by category, with `review_status='PENDING'` until a human approves:
   animals, food, drinks, countries, cities, professions, sports, household, electronics, transport, nature,
   plants, body, clothing, famous places, entertainment, film/culture, science, technology, education,
   historical concepts, idioms, Arabic culture, Egyptian culture, general knowledge.
4. Validation SQL after each batch:
   ```sql
   select count(*) total,
          count(*) filter (where trim(word_ar) = '') as empty_ar,
          count(*) filter (where word_en <> '' and word_en !~ '^[A-Za-z][A-Za-z ,''-]*$') as bad_en,
          count(distinct lower(trim(word_ar))) as distinct_ar
   from public.bakasa_words;
   ```
5. Balance check for word selection: every `(category, difficulty)` bucket should hold ≥30 active words so
   `random()` selection does not repeat.

## 6. Gameplay findings (code review, not load-tested)

* Selection is server-side (`bakasa_*` RPCs); the client never supplies a word.
* `settings` JSON holds round timer/scoring; `word_en` is display only.
* Repeated-word prevention and reconnection were **not** load-tested in this session.
