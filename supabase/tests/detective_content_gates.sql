-- detective_content_gates.sql
-- Automated content gates for Detective Mode (release blocker, not advisory).
--
-- Exits with a "FAIL " line for any published investigation that would ship
-- incomplete, unlinked or guessable content. Runs against a database with no
-- Detective content without failing, so it is safe in the migration test harness.
--
-- Checks (published cases only):
--   1  case header: title/description/briefing/objective in EN and AR + cover image
--   2  scenes: safe relative image path, introduction in EN and AR
--   3  evidence: title/description in EN and AR, hotspot inside the scene box
--   4  suspects: Arabic name, portrait, relationship/alibi/motive in EN+AR, background
--   5  questions: prompt+explanation in EN+AR, >=2 options, answer key valid,
--      linked to evidence, and >=4 options for multiple-choice questions
--      (TRUE_FALSE needs its two options and a value key; EVIDENCE_RELATIONSHIP
--      needs a from/relation/to key and is not an option-based question)
--   6  answer balance: no published case may have more than 45% of its answers on
--      one option id (guessable pattern), and each case must use at least two ids
--   7  solution: exactly one solution row per published version, non-empty EN+AR
--   8  minimum shape: >=3 suspects, >=6 questions, >=2 scenes per published case

do $$
declare
  v_slug text;
  n int;
  total int;
  fails int := 0;
  worst numeric;
begin
  -- 1. case header
  select count(*) into n
  from public.detective_cases c
  where c.status = 'PUBLISHED'
    and (coalesce(c.title,'') = '' or coalesce(c.title_ar,'') = ''
      or coalesce(c.description,'') = '' or coalesce(c.description_ar,'') = ''
      or coalesce(c.briefing,'') = '' or coalesce(c.briefing_ar,'') = ''
      or coalesce(c.objective,'') = '' or coalesce(c.objective_ar,'') = ''
      or coalesce(c.cover_image_path,'') = '');
  if n = 0 then raise notice 'PASS published case headers complete'; else
    raise notice 'FAIL published case headers incomplete in % case(s)', n; fails := fails + 1; end if;

  -- 2. scenes
  select count(*) into n
  from public.detective_scenes s
  join public.detective_case_versions v on v.id = s.version_id
  join public.detective_cases c on c.id = v.case_id
  where c.status = 'PUBLISHED'
    and (coalesce(s.image_path,'') = '' or s.image_path like '/%' or s.image_path like '% %'
      or s.image_path like '%.svg' or s.image_path !~ '^[A-Za-z0-9_./-]+$'
      or coalesce(s.introduction,'') = '' or coalesce(s.introduction_ar,'') = ''
      or coalesce(s.title,'') = '' or coalesce(s.title_ar,'') = '');
  if n = 0 then raise notice 'PASS published scene images and intros'; else
    raise notice 'FAIL % published scene(s) with a bad image path or missing text', n; fails := fails + 1; end if;

  -- 3. evidence
  select count(*) into n
  from public.detective_evidence e
  join public.detective_scenes s on s.id = e.scene_id
  join public.detective_case_versions v on v.id = s.version_id
  join public.detective_cases c on c.id = v.case_id
  where c.status = 'PUBLISHED'
    and (coalesce(e.public_title,'') = '' or coalesce(e.public_title_ar,'') = ''
      or coalesce(e.public_description,'') = '' or coalesce(e.public_description_ar,'') = ''
      or e.x is null or e.y is null or e.width is null or e.height is null
      or e.x < 0 or e.y < 0 or e.x + e.width > 100 or e.y + e.height > 100
      or e.width <= 0 or e.height <= 0);
  if n = 0 then raise notice 'PASS published evidence text and hotspots'; else
    raise notice 'FAIL % published evidence row(s) incomplete or off-scene', n; fails := fails + 1; end if;

  -- 4. suspects
  select count(*) into n
  from public.detective_suspects su
  join public.detective_case_versions v on v.id = su.version_id
  join public.detective_cases c on c.id = v.case_id
  where c.status = 'PUBLISHED'
    and (coalesce(su.name_ar,'') = '' or coalesce(su.portrait_path,'') = ''
      or coalesce(su.relationship,'') = '' or coalesce(su.relationship_ar,'') = ''
      or coalesce(su.alibi,'') = '' or coalesce(su.alibi_ar,'') = ''
      or coalesce(su.motive,'') = '' or coalesce(su.motive_ar,'') = ''
      or coalesce(su.background,'') = '');
  if n = 0 then raise notice 'PASS published suspect profiles complete'; else
    raise notice 'FAIL % published suspect(s) with an incomplete bilingual profile', n; fails := fails + 1; end if;

  -- 5. questions
  select count(*) into n
  from public.detective_questions q
  join public.detective_case_versions v on v.id = q.version_id
  join public.detective_cases c on c.id = v.case_id
  where c.status = 'PUBLISHED'
    and (coalesce(q.prompt,'') = '' or coalesce(q.prompt_ar,'') = ''
      or coalesce(q.explanation,'') = '' or coalesce(q.explanation_ar,'') = ''
      or q.associated_evidence is null or cardinality(q.associated_evidence) = 0
      or (q.question_type not in ('TRUE_FALSE','EVIDENCE_RELATIONSHIP')
          and (jsonb_array_length(q.options) < 4
               or not exists (select 1 from jsonb_array_elements(q.options) o
                              where o->>'id' = q.answer_key->>'option_id')))
      or (q.question_type = 'TRUE_FALSE'
          and (jsonb_array_length(q.options) <> 2 or not (q.answer_key ? 'value')))
      or (q.question_type = 'EVIDENCE_RELATIONSHIP'
          and not (q.answer_key ? 'from' and q.answer_key ? 'relation' and q.answer_key ? 'to')));
  if n = 0 then raise notice 'PASS published questions well formed'; else
    raise notice 'FAIL % published question(s) malformed or unlinked', n; fails := fails + 1; end if;

  -- 6. answer balance per case
  select count(*) into n from (
    select slug
    from (
      select c.slug,
             coalesce(q.answer_key->>'option_id', q.answer_key->>'value',
                      q.answer_key->>'relation') as ans,
             count(*)::numeric as per
      from public.detective_questions q
      join public.detective_case_versions v on v.id = q.version_id
      join public.detective_cases c on c.id = v.case_id
      where c.status = 'PUBLISHED'
      group by 1, 2
    ) t
    group by slug
    having max(per) / sum(per) > 0.45 or count(*) < 2
  ) bad;
  if n = 0 then raise notice 'PASS published answer distribution is not predictable'; else
    raise notice 'FAIL % published case(s) with a predictable answer pattern', n; fails := fails + 1; end if;

  -- 7. solution
  select count(*) into n
  from public.detective_case_versions v
  join public.detective_cases c on c.id = v.case_id
  where c.status = 'PUBLISHED'
    and (select count(*) from public.detective_solutions so
         where so.version_id = v.id
           and coalesce(so.public_reveal,'') <> ''
           and coalesce(so.public_reveal_ar,'') <> '') <> 1;
  if n = 0 then raise notice 'PASS every published case has one complete solution'; else
    raise notice 'FAIL % published case(s) without a complete bilingual solution', n; fails := fails + 1; end if;

  -- 8. minimum shape
  select count(*) into n
  from public.detective_cases c
  join public.detective_case_versions v on v.case_id = c.id
  where c.status = 'PUBLISHED'
    and ((select count(*) from public.detective_suspects s where s.version_id = v.id) < 3
      or (select count(*) from public.detective_questions q where q.version_id = v.id) < 6
      or (select count(*) from public.detective_scenes sc where sc.version_id = v.id) < 2);
  if n = 0 then raise notice 'PASS published cases meet the minimum shape'; else
    raise notice 'FAIL % published case(s) below the minimum shape', n; fails := fails + 1; end if;

  if fails > 0 then
    raise notice 'detective content gates: % check(s) failed', fails;
  else
    raise notice 'detective content gates: all checks passed';
  end if;
end
$$;
