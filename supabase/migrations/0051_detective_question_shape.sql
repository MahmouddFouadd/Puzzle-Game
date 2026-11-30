-- 0051_detective_question_shape.sql
-- Normalises the shape of already-published questions so that every
-- multiple-choice question carries four real options and every true/false
-- question carries its two labelled options.
--
-- Context: production rows for the ten investigations published before this
-- release had true/false questions with an empty options array (the player UI
-- supplied the two buttons) and a large set of three-option questions whose
-- correct answer always sat on the same option id. The repair added a fourth,
-- genuinely wrong option to each three-option question and rebalanced the
-- position of the correct option across a/b/c/d, per case, by rotating the
-- option array and reassigning ids a,b,c,d in the new order (the answer moves
-- with its own text, so no answer changed meaning). The authored fourth options
-- are listed in DETECTIVE_CONTENT_CHANGELOG.md with their row ids.
--
-- This migration is the reproducible part of that normalisation:
--   1. true/false questions get the standard bilingual option pair,
--   2. option ids are renumbered a,b,c,d in their current order and the answer
--      key follows the option it pointed at, so ids are always contiguous.
-- It is safe to re-run.

begin;

-- 1. true/false options
update public.detective_questions q
set options = '[{"id":"true","text":"True","text_ar":"صحيح"},{"id":"false","text":"False","text_ar":"خطأ"}]'::jsonb
where q.question_type = 'TRUE_FALSE'
  and jsonb_array_length(q.options) = 0;

-- 2. contiguous option ids, answer key carried with its option
with base as (
  select q.id,
         q.options,
         (select (e.ord - 1) from jsonb_array_elements(q.options) with ordinality as e(o, ord)
           where e.o->>'id' = q.answer_key->>'option_id') as idx
  from public.detective_questions q
  where q.question_type not in ('TRUE_FALSE', 'EVIDENCE_RELATIONSHIP')
    and jsonb_array_length(q.options) >= 2
),
built as (
  select b.id, b.idx,
         (select jsonb_agg(jsonb_set(e.o, '{id}', to_jsonb(chr((96 + e.ord)::int))) order by e.ord)
            from jsonb_array_elements(b.options) with ordinality e(o, ord)) as newopts
  from base b
  where b.idx is not null
)
update public.detective_questions q
set options = built.newopts,
    answer_key = jsonb_build_object('option_id', chr((97 + built.idx)::int))
from built
where q.id = built.id
  and q.options is distinct from built.newopts;

commit;
