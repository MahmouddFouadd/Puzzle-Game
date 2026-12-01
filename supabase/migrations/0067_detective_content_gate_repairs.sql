-- 0067_detective_content_gate_repairs.sql
-- Repairs content-gate defects in the published 0064/0065 case data.
--
-- The migration keeps each correct answer text unchanged. It only adds the missing
-- fourth distractor to 0064's suspect-selection question and rotates option IDs so
-- the correct answer is not guessable from a repeated position. It is idempotent
-- and applies both to a clean migration database and to projects where 0064/0065
-- have already been recorded.

begin;

-- 0064 question 1009 had only three options. Add a fourth, clearly incorrect,
-- suspect so the published-question contract is satisfied.
update public.detective_questions
   set options = options || $j$[{"id":"d","text":"The night guard, because he had the service-door keys.","text_ar":"الحارس الليلي، لأنه يملك مفاتيح باب الخدمة."}]$j$::jsonb
 where id = '5c0a0000-0000-4000-8000-000000001009'::uuid
   and not exists (
     select 1 from jsonb_array_elements(options) option
      where option->>'id' = 'd'
   );

-- Swap the IDs of the correct option and a distractor, preserving their text.
-- This makes the answer distribution balanced without changing the questions.
with swaps(question_id, correct_id, replacement_id) as (
  values
    ('5c0a0000-0000-4000-8000-000000001001'::uuid, 'b', 'c'),
    ('5c0a0000-0000-4000-8000-000000001002'::uuid, 'b', 'c'),
    ('5c0a0000-0000-4000-8000-000000001003'::uuid, 'b', 'c'),
    ('5c0a0000-0000-4000-8000-000000001004'::uuid, 'b', 'a'),
    ('5c0a0000-0000-4000-8000-000000001005'::uuid, 'b', 'd'),
    ('5c0a0000-0000-4000-8000-000000001007'::uuid, 'b', 'd'),
    ('5c0a0000-0000-4000-8000-000000001008'::uuid, 'b', 'c'),
    ('5c0a0000-0000-4000-8000-000000001010'::uuid, 'b', 'd'),
    ('5c0b0000-0000-4000-8000-000000001001'::uuid, 'b', 'c'),
    ('5c0b0000-0000-4000-8000-000000001002'::uuid, 'b', 'c'),
    ('5c0b0000-0000-4000-8000-000000001003'::uuid, 'b', 'c'),
    ('5c0b0000-0000-4000-8000-000000001004'::uuid, 'b', 'd'),
    ('5c0b0000-0000-4000-8000-000000001005'::uuid, 'b', 'd'),
    ('5c0b0000-0000-4000-8000-000000001006'::uuid, 'b', 'd'),
    ('5c0b0000-0000-4000-8000-000000001008'::uuid, 'b', 'c'),
    ('5c0b0000-0000-4000-8000-000000001009'::uuid, 'b', 'c'),
    ('5c0b0000-0000-4000-8000-000000001010'::uuid, 'b', 'a'),
    ('5c0b0000-0000-4000-8000-000000001012'::uuid, 'b', 'd')
), changed as (
  update public.detective_questions q
     set options = (
       select jsonb_agg(
                case
                  when option->>'id' = s.correct_id then jsonb_set(option, '{id}', to_jsonb(s.replacement_id))
                  when option->>'id' = s.replacement_id then jsonb_set(option, '{id}', to_jsonb(s.correct_id))
                  else option
                end
                order by ordinality
              )
         from jsonb_array_elements(q.options) with ordinality as items(option, ordinality)
     ),
     answer_key = jsonb_build_object('option_id', s.replacement_id)
    from swaps s
   where q.id = s.question_id
     and q.answer_key->>'option_id' = s.correct_id
  returning q.id
)
select count(*) from changed;

commit;
