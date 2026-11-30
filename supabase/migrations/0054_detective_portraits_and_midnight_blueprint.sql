-- 0054_detective_portraits_and_midnight_blueprint.sql
-- Adds suspect portraits to the player session payload and completes the archived
-- Midnight Blueprint narrative without publishing it or changing player records.
begin;
create or replace function get_detective_session_payload(p_session uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare v_version uuid; v_found uuid[]; v_cur uuid;
begin
  v_version := detective_session_version(p_session);
  if v_version is null then raise exception 'session_forbidden'; end if;
  v_found := detective_found_ids(p_session);
  v_cur := detective_current_stage(p_session);
  return jsonb_build_object(
    'session', (select jsonb_build_object('id', s.id, 'mode', s.mode, 'sharing', s.sharing, 'status', s.status, 'version_id', s.version_id) from detective_sessions s where s.id = p_session),
    'case', (select jsonb_build_object('id', c.id, 'slug', c.slug, 'title', c.title, 'title_ar', c.title_ar, 'description', c.description, 'description_ar', c.description_ar,
        'briefing', c.briefing, 'briefing_ar', c.briefing_ar, 'objective', c.objective, 'objective_ar', c.objective_ar, 'category', c.category,
        'estimated_minutes', c.estimated_minutes, 'difficulty', c.difficulty, 'cover_image_path', c.cover_image_path, 'case_type', c.case_type,
        'age_min', c.age_min, 'age_max', c.age_max)
      from detective_cases c join detective_case_versions v on v.case_id = c.id where v.id = v_version),
    'stages', coalesce((select jsonb_agg(jsonb_build_object('id', st.id, 'stage_key', st.stage_key, 'position', st.position, 'title', st.title, 'title_ar', st.title_ar,
        'unlocked', detective_stage_unlocked(p_session, st.id), 'current', st.id = v_cur,
        'questions_total', (select count(*) from detective_questions q where q.stage_id = st.id)) order by st.position)
      from detective_stages st where st.version_id = v_version), '[]'::jsonb),
    'scenes', coalesce((select jsonb_agg(jsonb_build_object('id', sc.id, 'position', sc.position, 'title', sc.title, 'title_ar', sc.title_ar, 'image_path', sc.image_path,
        'introduction', sc.introduction, 'introduction_ar', sc.introduction_ar,
        'evidence_total', (select count(*) from detective_evidence e where e.scene_id = sc.id),
        'evidence', coalesce((select jsonb_agg(jsonb_build_object('id', e.id, 'evidence_key', e.evidence_key, 'public_title', e.public_title, 'public_title_ar', e.public_title_ar,
            'x', e.x, 'y', e.y, 'width', e.width, 'height', e.height, 'public_description', e.public_description, 'public_description_ar', e.public_description_ar,
            'classification', e.classification, 'importance', e.importance) order by e.evidence_key)
          from detective_evidence e where e.scene_id = sc.id and e.id = any(v_found)), '[]'::jsonb)) order by sc.position)
      from detective_scenes sc where sc.version_id = v_version), '[]'::jsonb),
    'questions', coalesce((select jsonb_agg(jsonb_build_object('id', q.id, 'stage_id', q.stage_id, 'question_type', q.question_type,
        'prompt', case when detective_stage_unlocked(p_session, q.stage_id) then q.prompt end,
        'prompt_ar', case when detective_stage_unlocked(p_session, q.stage_id) then q.prompt_ar end,
        'options', case when detective_stage_unlocked(p_session, q.stage_id) then q.options else '[]'::jsonb end,
        'associated_evidence', q.associated_evidence, 'points', q.points, 'penalty', q.penalty, 'position', q.position,
        'locked', not detective_stage_unlocked(p_session, q.stage_id),
        'answered', (select jsonb_build_object('is_correct', sb.is_correct, 'points_delta', sb.points_delta, 'answer', sb.answer,
            'correct_option', case when q.question_type <> 'FINAL_CONCLUSION' then q.answer_key->>'option_id' end,
            'explanation', case when q.question_type <> 'FINAL_CONCLUSION' then q.explanation end,
            'explanation_ar', case when q.question_type <> 'FINAL_CONCLUSION' then q.explanation_ar end)
          from detective_submissions sb where sb.session_id = p_session and sb.question_id = q.id and (sb.submitted_by = auth.uid() or detective_shared(p_session)) order by sb.created_at limit 1))
        order by (select position from detective_stages where id = q.stage_id), q.position)
      from detective_questions q where q.version_id = v_version), '[]'::jsonb),
    'suspects', coalesce((select jsonb_agg(jsonb_build_object('id', sp.id, 'name', sp.name, 'name_ar', sp.name_ar, 'portrait_path', sp.portrait_path, 'description', sp.description, 'description_ar', sp.description_ar,
        'relationship', sp.relationship, 'alibi', sp.alibi,
        'statements', coalesce((select jsonb_agg(jsonb_build_object('id', st.id, 'statement', st.statement, 'statement_ar', st.statement_ar) order by st.id)
          from detective_statements st where st.suspect_id = sp.id), '[]'::jsonb)) order by sp.name)
      from detective_suspects sp where sp.version_id = v_version), '[]'::jsonb),
    'timeline', coalesce((select jsonb_agg(jsonb_build_object('id', te.id, 'event_key', te.event_key, 'label', te.label, 'label_ar', te.label_ar, 'window_key', te.window_key, 'position', te.position) order by te.position)
      from detective_timeline_events te where te.version_id = v_version and (te.reveal_evidence is null or te.reveal_evidence = any(v_found))), '[]'::jsonb),
    'timeline_hidden', (select count(*) from detective_timeline_events te where te.version_id = v_version and te.reveal_evidence is not null and not (te.reveal_evidence = any(v_found))),
    'board', coalesce((select jsonb_agg(jsonb_build_object('from', b.from_evidence, 'to', b.to_evidence, 'relation', b.relation) order by b.created_at)
      from detective_board_links b where b.session_id = p_session and (b.user_id = auth.uid() or detective_shared(p_session))), '[]'::jsonb),
    'hints_used', coalesce((select jsonb_agg(jsonb_build_object('key', u.hint_key, 'penalty', u.penalty,
        'text', (select hint_text from detective_hints where 'text:' || id = u.hint_key), 'text_ar', (select hint_text_ar from detective_hints where 'text:' || id = u.hint_key)) order by u.created_at)
      from detective_hint_uses u where u.session_id = p_session and u.user_id = auth.uid()), '[]'::jsonb),
    'note', (select body from detective_player_notes where session_id = p_session and user_id = auth.uid() and note_id = p_session),
    'stats', jsonb_build_object('found', coalesce(array_length(v_found, 1), 0),
      'total', (select count(*) from detective_evidence e join detective_scenes sc on sc.id = e.scene_id where sc.version_id = v_version),
      'inspections', (select count(*) from detective_inspections where session_id = p_session and user_id = auth.uid())),
    'progress', (select jsonb_build_object('score', pp.score, 'current_stage_id', v_cur, 'started_at', pp.started_at, 'completed_at', pp.completed_at)
      from detective_player_progress pp where pp.session_id = p_session and pp.user_id = auth.uid()),
    'party', (select jsonb_build_object('id', pa.id, 'code', pa.code, 'mode', pa.mode, 'status', pa.status)
      from detective_party_members m join detective_parties pa on pa.id = m.party_id where m.session_id = p_session and m.user_id = auth.uid() limit 1),
    'server_now', now());
end $$;
-- Reconcile the story to the approved reconstruction: the window stays locked;
-- the route is through the garden shed using a copied key; rain starts at 23:10,
-- the study is closed at 23:40, and the alarm follows 00:05.
update public.detective_cases set
  description = 'The master blueprint has vanished from a study sealed from within. The locked window rules out the obvious escape; a wet trail leads from the plan chest to the garden shed. Reconstruct the route, identify the outside draughtsman who used a copied shed key, and prove how the stamped plan was taken.',
  description_ar = 'اختفى المخطط الرئيسي من غرفة دراسة أُغلقت من الداخل. النافذة المغلقة تستبعد طريق الهرب الواضح؛ وأثر مبلل يصل درج المخططات بمخزن الحديقة. أعد بناء الطريق، وحدد الرسام الهندسي القادم من خارج المنزل الذي استخدم نسخة من مفتاح المخزن، وأثبت كيف أُخذ المخطط المختوم.',
  briefing = 'Rain begins at 23:10. The study is secured at 23:40 and the alarm is raised after 00:05. The study window is shut and locked from inside. The master blueprint was removed from the plan chest; two working drafts remain. Follow the wet trail to the garden shed, but distinguish a copied key from the shed keeper’s original.',
  briefing_ar = 'يبدأ المطر 23:10. تُغلق غرفة الدراسة 23:40، ثم ينطلق الإنذار بعد 00:05. نافذة الدراسة مغلقة ومقفلة من الداخل. أُخذ المخطط الرئيسي من درج المخططات، وبقيت مسودتان للعمل. اتبع الأثر المبلل إلى مخزن الحديقة، لكن ميّز بين نسخة المفتاح ومفتاح أمين المخزن الأصلي.',
  objective = 'Name the outside draughtsman, explain how the copied shed key enabled the garden route, and connect the broken chest seal and wet trail to the theft of the stamped master blueprint.',
  objective_ar = 'حدّد الرسام الهندسي القادم من الخارج، واشرح كيف أتاحت نسخة مفتاح المخزن طريق الحديقة، واربط الختم المكسور والأثر المبلل بسرقة المخطط الرئيسي المختوم.',
  updated_at = now()
where id = '10000000-0000-0000-0000-000000000001';

update public.detective_scenes set
  title = 'The Sealed Study', title_ar = 'غرفة الدراسة المختومة',
  introduction = 'The study was locked at 23:40. The window remains shut and latched from inside. Two working drafts are still in the chest; the stamped master plan is gone, and its seal is broken.',
  introduction_ar = 'أُغلقت غرفة الدراسة 23:40. ما زالت النافذة مغلقة ومزلاجها من الداخل. بقيت مسودتان للعمل في الدرج؛ أما المخطط الرئيسي المختوم فاختفى وختمه مكسور.'
where id = '10000000-0000-0000-0000-000000000011';
update public.detective_scenes set
  title = 'The Garden Route', title_ar = 'طريق الحديقة',
  introduction = 'Rain starts at 23:10. After the study is secured, wet footprints lead from the garden door toward the shed, then return without a second set entering the house.',
  introduction_ar = 'بدأ المطر 23:10. بعد إغلاق غرفة الدراسة، تقود آثار الأقدام المبللة من باب الحديقة إلى المخزن، ثم تعود دون ظهور آثار ثانية تدخل المنزل.'
where id = '10000000-0000-0000-0000-000000000012';

update public.detective_suspects set
  portrait_path = 'media/detective/the-midnight-blueprint/suspects/mina-clean.jpg',
  description = 'Workshop assistant familiar with the chest seal and the two remaining working drafts.',
  description_ar = 'مساعدة في الورشة تعرف ختم الدرج والمسودتين المتبقيتين.',
  motive = 'No evidence links Mina to the theft. Her access to stamps is a lead to check, not proof of guilt.',
  motive_ar = 'لا يوجد دليل يربط مينا بالسرقة. معرفتها بالأختام خيط للتحقق لا دليل إدانة.',
  alibi = 'The workshop lamp log places her in the workshop when the study was sealed.',
  alibi_ar = 'سجل مصباح الورشة يضعها في الورشة وقت إغلاق غرفة الدراسة.'
where id = '10000000-0000-0000-0000-000000000061';
update public.detective_suspects set
  description = 'Garden keeper who carries the original shed key and knows the grounds.',
  description_ar = 'أمين الحديقة الذي يحمل مفتاح المخزن الأصلي ويعرف أرجاء المكان.',
  motive = 'His original key is accounted for. A copied key points to someone who had access to it, not proof that Omar stole the plan.',
  motive_ar = 'مفتاحه الأصلي موجود. النسخة تشير إلى شخص أتيح له الوصول إليه، لا إلى أن عمر سرق المخطط.',
  alibi = 'Omar says he locked the garden before the alarm; the original key remained on his ring.',
  alibi_ar = 'يقول عمر إنه أغلق الحديقة قبل الإنذار؛ وبقي المفتاح الأصلي في حلقته.'
where id = '10000000-0000-0000-0000-000000000062';

-- Correct the authored evidence to match the painted scenes and add the visible
-- shed-latch trace needed to support the copied-key deduction.
update public.detective_evidence set
  internal_title = 'Broken master-plan seal', public_title = 'The broken chest seal', public_title_ar = 'ختم درج المخططات المكسور',
  x = 24, y = 57, width = 33, height = 24,
  public_description = 'The chest seal is split, but its two stamped halves fit together. The master blueprint was removed after the chest was sealed; two working drafts remain.',
  public_description_ar = 'الختم مشقوق، لكن نصفيه المختومين يتطابقان. أُخذ المخطط الرئيسي بعد ختم الدرج؛ وبقيت مسودتان للعمل.',
  zoom_image_path = 'media/detective/the-midnight-blueprint/broken-seal-closeup.jpg'
where id = '10000000-0000-0000-0000-000000000031';
update public.detective_evidence set
  evidence_key = 'locked-window', internal_title = 'Window latched from within', public_title = 'The locked study window', public_title_ar = 'نافذة الدراسة المقفلة',
  x = 20, y = 26, width = 31, height = 36,
  public_description = 'The window is shut and its latch is engaged from inside. There is no broken glass or forced entry; this was not the exit route.',
  public_description_ar = 'النافذة مغلقة ومزلاجها معشق من الداخل. لا زجاج مكسور ولا أثر اقتحام؛ لم تكن طريق الخروج.'
where id = '10000000-0000-0000-0000-000000000032';
update public.detective_evidence set
  internal_title = 'Rain-wet trail to the garden shed', public_title = 'Footprints to the shed', public_title_ar = 'آثار أقدام إلى المخزن',
  public_description = 'A single trail crosses the garden from the study-side door to the shed and back. Its direction is consistent with someone carrying a flat plan case.',
  public_description_ar = 'يعبر أثر واحد الحديقة من باب جهة الدراسة إلى المخزن ثم يعود. اتجاهه يتفق مع شخص حمل حافظة مخططات مسطحة.'
where id = '10000000-0000-0000-0000-000000000033';
insert into public.detective_evidence
  (id, scene_id, evidence_key, internal_title, public_title, public_title_ar, x, y, width, height,
   public_description, public_description_ar, admin_explanation, admin_explanation_ar, classification, importance)
select '10000000-0000-0000-0000-000000000034'::uuid, '10000000-0000-0000-0000-000000000012'::uuid,
  'copied-shed-key-trace', 'Fresh duplicate-key impression', 'A copied key left a fresh impression', 'أثر حديث لنسخة مفتاح',
  63, 44, 21, 19,
  'Fresh graphite around the shed latch preserves the outline of a second key cut. Omar still has the original on his ring.',
  'يحفظ أثر الجرافيت الحديث حول مزلاج المخزن حدود نسخة ثانية من المفتاح. ما زال المفتاح الأصلي مع عمر.',
  'This is the discriminating clue: the garden route was opened with a duplicate, not Omar’s accounted-for original key.',
  'هذا هو الدليل الفاصل: فُتح طريق الحديقة بنسخة، لا بمفتاح عمر الأصلي الموجود معه.', 'FACT', 5
where exists (select 1 from public.detective_scenes where id = '10000000-0000-0000-0000-000000000012')
on conflict (id) do update set
  public_title = excluded.public_title, public_title_ar = excluded.public_title_ar,
  x = excluded.x, y = excluded.y, width = excluded.width, height = excluded.height,
  public_description = excluded.public_description, public_description_ar = excluded.public_description_ar,
  admin_explanation = excluded.admin_explanation, admin_explanation_ar = excluded.admin_explanation_ar;

update public.detective_evidence_relations set
  relation_type = 'SUPPORTS', public_explanation = 'Together, the locked window and wet footprints support the garden route rather than a window escape.',
  public_explanation_ar = 'تدعم النافذة المقفلة وآثار الأقدام المبللة معًا طريق الحديقة بدلًا من الهرب عبر النافذة.'
where id = '10000000-0000-0000-0000-000000000041';
update public.detective_questions set
  prompt = 'What directly rules out the study window as the escape route?',
  prompt_ar = 'ما الدليل الذي يستبعد نافذة الدراسة كطريق للهروب؟',
  options = '[{"id":"locked","text":"The window is shut and latched from inside.","text_ar":"النافذة مغلقة ومزلاجها معشق من الداخل."},{"id":"rain","text":"Rain began at 23:10.","text_ar":"بدأ المطر 23:10."},{"id":"seal","text":"The chest seal is split.","text_ar":"ختم الدرج مشقوق."},{"id":"drafts","text":"Two working drafts remain.","text_ar":"ما زالت مسودتان للعمل."}]'::jsonb,
  answer_key = '{"option_id":"locked"}'::jsonb,
  explanation = 'The latched window is a scene fact; the route evidence must be followed through the garden.',
  explanation_ar = 'النافذة المزلاجة حقيقة في المشهد؛ ويجب تتبع طريق الخروج عبر الحديقة.'
where id = '10000000-0000-0000-0000-000000000051';
update public.detective_questions set
  prompt = 'How do the locked window and wet trail fit together?',
  prompt_ar = 'كيف يتوافق قفل النافذة مع الأثر المبلل؟',
  answer_key = jsonb_build_object('from','10000000-0000-0000-0000-000000000032','to','10000000-0000-0000-0000-000000000033','relation','SUPPORTS'),
  associated_evidence = array['10000000-0000-0000-0000-000000000032','10000000-0000-0000-0000-000000000033','10000000-0000-0000-0000-000000000034']::uuid[],
  explanation = 'The locked window contradicts a window escape; the footprints and duplicate-key trace support the garden route.',
  explanation_ar = 'النافذة المقفلة تناقض الهرب منها؛ وتدعم الآثار وأثر المفتاح المنسوخ طريق الحديقة.'
where id = '10000000-0000-0000-0000-000000000052';
update public.detective_questions set
  prompt = 'Who took the stamped master blueprint, and how did they enter and leave?',
  prompt_ar = 'من أخذ المخطط الرئيسي المختوم، وكيف دخل وخرج؟',
  answer_key = '{"answer":"Elias Ward used a copied shed key and the garden door."}'::jsonb,
  accepted_alternatives = '[{"answer":"Elias Ward; duplicate garden-shed key; garden door."}]'::jsonb,
  associated_evidence = array['10000000-0000-0000-0000-000000000031','10000000-0000-0000-0000-000000000032','10000000-0000-0000-0000-000000000033','10000000-0000-0000-0000-000000000034']::uuid[],
  explanation = 'The complete solution must name the outside draughtsman, the copied key, and the garden route.',
  explanation_ar = 'يجب أن يحدد الحل الرسام القادم من الخارج ونسخة المفتاح وطريق الحديقة.'
where id = '10000000-0000-0000-0000-000000000053';

insert into public.detective_suspects
  (id, version_id, name, name_ar, portrait_path, description, description_ar, relationship, relationship_ar, background, timeline, alibi, motive, motive_ar)
select '10000000-0000-0000-0000-000000000063'::uuid, '10000000-0000-0000-0000-000000000002'::uuid,
  'Elias Ward', 'إلياس وارد', 'media/detective/the-midnight-blueprint/suspects/external-contractor.jpg',
  'Outside architectural draughtsman hired to survey the estate extension; he was not a member of the household.',
  'رسام هندسي من خارج المنزل استعانوا به لمسح امتداد العقار؛ لم يكن من أفراد الأسرة.',
  'Outside contractor', 'مقاول خارجي', 'His contract granted temporary access to site plans and the garden.',
  '{"23:10":"Rain begins","23:40":"Study sealed","00:05":"Alarm window begins"}'::jsonb,
  'Claims he left before the study was closed; no household witness confirms the departure.',
  'He would benefit from retaining the estate survey, but the motive is a lead, not proof; the physical clues establish the theft route.',
  'قد يستفيد من الاحتفاظ بمسح العقار، لكن الدافع خيط لا دليل؛ أما الأدلة المادية فتثبت طريق السرقة.'
where exists (select 1 from public.detective_case_versions where id = '10000000-0000-0000-0000-000000000002')
  and not exists (select 1 from public.detective_suspects where id = '10000000-0000-0000-0000-000000000063');

insert into public.detective_statements (id, suspect_id, statement, statement_ar, truth_status, conflicting_evidence, admin_explanation)
select '10000000-0000-0000-0000-000000000073'::uuid, '10000000-0000-0000-0000-000000000063'::uuid,
  'I left before 23:40 and never returned to the grounds.',
  'غادرت قبل 23:40 ولم أعد إلى المكان.', 'FALSE', array['10000000-0000-0000-0000-000000000033'::uuid,'10000000-0000-0000-0000-000000000034'::uuid],
  'The wet trail and copied shed-key evidence contradict his claimed departure.'
where exists (select 1 from public.detective_suspects where id = '10000000-0000-0000-0000-000000000063')
  and not exists (select 1 from public.detective_statements where id = '10000000-0000-0000-0000-000000000073');

update public.detective_timeline_events set
  label = 'Rain begins; the garden route becomes wet.', label_ar = 'يبدأ المطر ويبتل طريق الحديقة.', window_key = '23:10', position = 1
where version_id = '10000000-0000-0000-0000-000000000002' and event_key = 'rain';
update public.detective_timeline_events set
  label = 'The study is locked; its window remains latched from within.', label_ar = 'تُغلق غرفة الدراسة وتظل نافذتها مزلاجة من الداخل.', window_key = '23:40', position = 2
where version_id = '10000000-0000-0000-0000-000000000002' and event_key = 'window';
update public.detective_timeline_events set
  label = 'The alarm is raised after 00:05; the wet trail links the study to the shed.', label_ar = 'ينطلق الإنذار بعد 00:05 ويربط الأثر المبلل غرفة الدراسة بالمخزن.', window_key = '00:05+', position = 3
where version_id = '10000000-0000-0000-0000-000000000002' and event_key = 'trail';

update public.detective_solutions set
  public_reveal = 'Elias Ward, the outside draughtsman, stole the stamped master blueprint. He used a copied shed key to take the garden route after the study was secured; he did not escape through the locked window. The broken chest seal and rain-wet trail to the shed establish the method. Mina’s workshop access and Omar’s original key are misleading access clues, not proof against either person.',
  public_reveal_ar = 'سرق إلياس وارد، الرسام الهندسي القادم من الخارج، المخطط الرئيسي المختوم. استخدم نسخة من مفتاح المخزن وسلك طريق الحديقة بعد إغلاق غرفة الدراسة؛ ولم يهرب عبر النافذة المقفلة. يثبت الختم المكسور والأثر الذي بلله المطر حتى المخزن طريقة السرقة. معرفة مينا بأختام الورشة ومفتاح عمر الأصلي خيوط وصول مضللة وليست دليلًا على أيٍّ منهما.',
  solution_key = jsonb_build_object('culprit_id','10000000-0000-0000-0000-000000000063','method','Copied garden-shed key; exit by garden door','object','Stamped master blueprint','timeline',jsonb_build_array('rain','window','trail'),'key_evidence',jsonb_build_array('10000000-0000-0000-0000-000000000031','10000000-0000-0000-0000-000000000032','10000000-0000-0000-0000-000000000033','10000000-0000-0000-0000-000000000034')),
  educational_explanation = 'Separate opportunity from proof: the window is visibly shut, the original shed key is accounted for, and the route evidence supports a copied key and an outside entrant. A suspect’s occupation or appearance cannot establish guilt.',
  educational_explanation_ar = 'افصل بين فرصة الوصول والدليل: النافذة مغلقة كما تظهر الصورة، ومفتاح المخزن الأصلي موجود، وأدلة الطريق تدعم استخدام نسخة ودخول شخص من الخارج. مهنة المشتبه به أو مظهره لا يثبتان الإدانة.'
where version_id = '10000000-0000-0000-0000-000000000002';

update public.detective_evidence set
  zoom_image_path = 'media/detective/the-midnight-blueprint/broken-seal-closeup.jpg'
where id = '10000000-0000-0000-0000-000000000031';

-- Keep this case archived and its version untouched: the reconstruction is not a release.

commit;
