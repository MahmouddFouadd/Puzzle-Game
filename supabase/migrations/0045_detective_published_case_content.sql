-- 0045_detective_published_case_content.sql
-- Phase 1 content remediation for the three published investigations that shipped
-- with placeholder questions ("Yes" always correct, no evidence linkage):
--
--   * the-last-train-compartment-mwyz2dif  (case 4e872288-438a-4ff6-870f-ca2f491373ba)
--   * the-sealed-manor                    (case 73000000-0000-0000-0000-000000000001)
--   * the-vanished-telegram                (case 74000000-0000-0000-0000-000000000001)
--
-- Every statement is an in-place UPDATE keyed by the existing UUIDs. Nothing is
-- deleted and nothing is re-created, so investigation IDs, scene/evidence/version
-- relationships, player progress and existing submissions keep their identity
-- (decision: preserve all IDs, UUIDs, relationships and valid content).
--
-- What changes:
--   1. Case header text (last-train: description/briefing/objective EN+AR were NULL).
--   2. Scene introductions in English for all three cases (+ Arabic for last-train).
--   3. Public English evidence descriptions for manor/telegram (they were NULL).
--   4. The 27 placeholder questions: real prompts, 4 distinct options, distinct
--      correct answers, evidence linkage, per-case point weights.
--
-- Safety / reversibility: the placeholder shape was uniform, so rollback is a
-- single templated UPDATE per question id (see bottom of file). Applying this
-- outside version control is not supported; the migration is the record.
--
-- Deployment order: no dependency on functions or storage. Purely content.

begin;

-- ---------------------------------------------------------------------------
-- 1. The Last Train Compartment: case header (was NULL in both languages)
-- ---------------------------------------------------------------------------
update public.detective_cases set
  description = 'A passenger is found dead in the last compartment of the night train. The door was closed, the train never stopped, and the attendant who should have seen everything says nothing happened.',
  description_ar = 'تُوجد إحدى الركاب ميتة في عربة القطار الأخيرة. الباب كان مغلقًا، والقطار لم يتوقف، والمراقب الذي كان يجب أن يرى كل شيء يقول إن شيئًا لم يحدث.',
  briefing = 'You are called at the last station before the line closes. Four scenes are open to you: the compartment, the luggage area, the platform, and the conductor desk. The railway keeps its own clock, and it does not care what anyone remembers.',
  briefing_ar = 'تُستدعى في المحطة الأخيرة قبل إغلاق الخط. أربعة مشاهد متاحة أمامك: العربة، ومنطقة الأمتعة، والرصيف، ومكتب مراقب القطار. للسكة ساعتها الخاصة، وهي لا تهتم بما يتذكره أحد.',
  objective = 'Identify who used the contract dispute, and prove it with the ticket, the luggage traces and the railway own time.',
  objective_ar = 'حدّد من استغل النزاع على العقد، وأثبت ذلك بالتذكرة وآثار الأمتعة ووقت السكة نفسه.',
  updated_at = now()
where id = '4e872288-438a-4ff6-870f-ca2f491373ba';

-- ---------------------------------------------------------------------------
-- 2. Scene introductions (last-train EN+AR, manor/telegram EN)
-- ---------------------------------------------------------------------------
update public.detective_scenes s set
  introduction = coalesce(v.intro_en, s.introduction),
  introduction_ar = coalesce(v.intro_ar, s.introduction_ar)
from (values
  ('7f8c65b3-8524-4368-a8d2-4a29d92c2e28',
   'The compartment is intact: no forced door, no broken window. The blood is in two places, and the glass is still streaked with rain.',
   'العربة سليمة: لا باب مكسور ولا نافذة محطمة. الدم في موضعين، والزجاج ما زال مبللًا بالمطر.'),
  ('7aac215e-5966-42b9-be19-8a6964cd71e9',
   'The luggage area is where the knife was bagged and where the latch kept a thread. Nobody walks here without a reason.',
   'منطقة الأمتعة هي حيث وُضع السكين في الكيس، وحيث احتفظ المزلاج بخيط. لا أحد يمر من هنا بلا سبب.'),
  ('ab1ba5b3-0c06-44f4-b282-c1b34b7797fd',
   'The platform clock and the torn ticket fragment decide who left the train and at what minute.',
   'ساعة الرصيف وقطعة التذكرة الممزقة تحددان من غادر القطار وفي أي دقيقة.'),
  ('c68716f7-9775-46f2-bfe1-85e48e297ed0',
   'The conductor desk holds the passenger list, the punch marks, and a phone missing exactly one message.',
   'مكتب المراقب يحتوي على قائمة الركاب وعلامات الختم وهاتف ينقصه تمامًا رسالة واحدة.'),
  ('73001000-0000-0000-0000-000000000001',
   'The library door is bolted from the inside and the fire is long dead. Everything in the room is arranged to be looked at, except the bookcase.',
   null),
  ('73001000-0000-0000-0000-000000000002',
   'Behind the shelf the manor keeps a route that never crosses a corridor.',
   null),
  ('73001000-0000-0000-0000-000000000003',
   'The conservatory carries garden mud, a stopped watch and the servant ledger side by side.',
   null),
  ('74001000-0000-0000-0000-000000000001',
   'The archive is quiet and the register is complete. Only the stamp disagrees with it.',
   null),
  ('74001000-0000-0000-0000-000000000002',
   'The platform keeps the time the ministry would rather forget.',
   null),
  ('74001000-0000-0000-0000-000000000003',
   'In the diplomatic hall the seal, the vote schedule and the stopped watch meet.',
   null)
) as v(id, intro_en, intro_ar)
where s.id = v.id::uuid and (s.introduction is null or trim(s.introduction) = '');

-- ---------------------------------------------------------------------------
-- 3. Public English evidence descriptions for manor / telegram (were NULL)
-- ---------------------------------------------------------------------------
update public.detective_evidence e set public_description = v.desc_en
from (values
  ('73004000-0000-0000-0000-000000000001', 'Bolted from the inside, with no mark of force on the frame.'),
  ('73004000-0000-0000-0000-000000000002', 'Lying beside the desk, far from any chess board.'),
  ('73004000-0000-0000-0000-000000000003', 'Cold ash with a fine wire remnant buried in it.'),
  ('73004000-0000-0000-0000-000000000004', 'A brass latch behind an old volume; it moves smoothly when the book is pulled.'),
  ('73004000-0000-0000-0000-000000000005', 'Footprints pass behind the shelf and continue into the room.'),
  ('73004000-0000-0000-0000-000000000006', 'The inheritance envelope is open and its seal is broken in two.'),
  ('73004000-0000-0000-0000-000000000007', 'A print of garden mud at the inner threshold.'),
  ('73004000-0000-0000-0000-000000000008', 'Stopped at 11:40, the glass cracked.'),
  ('73004000-0000-0000-0000-000000000009', 'Signed entries for the master key, including one made after the party began.'),
  ('74004000-0000-0000-0000-000000000001', 'The stamp date does not match the register for that day.'),
  ('74004000-0000-0000-0000-000000000002', 'The carbon copy records a different time from the filed original.'),
  ('74004000-0000-0000-0000-000000000003', 'A signed borrowing of the archive key, outside normal hours.'),
  ('74004000-0000-0000-0000-000000000004', 'The lining of the diplomatic briefcase is torn open.'),
  ('74004000-0000-0000-0000-000000000005', 'A platform ticket that fixes when the envoy was actually on the platform.'),
  ('74004000-0000-0000-0000-000000000006', 'The wire seal was broken and then refitted.'),
  ('74004000-0000-0000-0000-000000000007', 'Stopped at the time the meeting was originally set.'),
  ('74004000-0000-0000-0000-000000000008', 'A ministry seal that is genuine, not forged.'),
  ('74004000-0000-0000-0000-000000000009', 'The peace vote schedule, showing exactly what a delay would change.')
) as v(id, desc_en)
where e.id = v.id::uuid and (e.public_description is null or trim(e.public_description) = '');

-- ---------------------------------------------------------------------------
-- 4a. The Last Train Compartment: 9 real questions (4 inspect / 3 trace / 2 resolve)
-- ---------------------------------------------------------------------------
update public.detective_questions q set
  stage_id = v.stage_id::uuid,
  position = v.position::int,
  points = v.points::int,
  penalty = -3,
  prompt = v.prompt,
  prompt_ar = v.prompt_ar,
  options = v.options::jsonb,
  answer_key = v.answer_key::jsonb,
  explanation = v.explanation,
  explanation_ar = v.explanation_ar,
  associated_evidence = v.evidence::uuid[]
from (values
  ('44ca41e7-f224-4351-a24c-3b84a45ca333', '62010000-0000-0000-0000-000000000001', '1', '10',
   'Two separate blood traces were found: on the seat and on the metal edge of the luggage rack. What does that tell you?',
   'وُجد أثرا دم منفصلان: على المقعد وعلى الحافة المعدنية لرف الأمتعة. ماذا يعني ذلك؟',
   $j$[{"id":"a","text":"The victim was attacked twice in the same place.","text_ar":"تعرضت الضحية للهجوم مرتين في المكان نفسه."},{"id":"b","text":"The scene was rearranged: one trace belongs to the struggle, the other to moving the body.","text_ar":"تم ترتيب مسرح الجريمة: أثر من العراك وآخر من نقل الجسد."},{"id":"c","text":"Both traces are rain water coloured by the seat fabric.","text_ar":"الأثران مياه أمطار تلونت بقماش المقعد."},{"id":"d","text":"The luggage rack was cleaned before the train left.","text_ar":"تم تنظيف رف الأمتعة قبل انطلاق القطار."}]$j$,
   $j${"option_id":"b"}$j$,
   'Blood on the seat and on the metal edge cannot come from one impact; the second trace appears when the body is moved.',
   'لا يمكن أن ينتج الدم على المقعد وعلى الحافة المعدنية عن ضربة واحدة؛ الأثر الثاني يظهر عند نقل الجسد.',
   '{95b32982-da0d-4f7b-842e-a2c4d072f91c,7a87a05c-875e-48cb-838e-317c207aee44}'),

  ('cde17f32-f07b-4ba8-b86f-caff7eb0ac37', '62010000-0000-0000-0000-000000000001', '2', '10',
   'The ticket inside the compartment is torn, and the missing piece was found on the platform. What does the match mean?',
   'التذكرة داخل العربة ممزقة، ووُجد الجزء الناقص على الرصيف. ماذا يعني تطابق الجزأين؟',
   $j$[{"id":"a","text":"The victim bought two tickets.","text_ar":"اشترت الضحية تذكرتين."},{"id":"b","text":"Someone tore the ticket while leaving the train in a hurry and left half of it behind.","text_ar":"مزّق أحدهم التذكرة أثناء مغادرة القطار بسرعة وترك نصفها خلفه."},{"id":"c","text":"The ticket was torn before boarding.","text_ar":"مُزقت التذكرة قبل الصعود."},{"id":"d","text":"The conductor tore it during the inspection.","text_ar":"مزقها مراقب القطار أثناء التفتيش."}]$j$,
   $j${"option_id":"b"}$j$,
   'A torn ticket whose other half lies on the platform puts its owner outside the compartment at departure: a rushed exit, not an inspection.',
   'تذكرة ممزقة نصفها الآخر على الرصيف تضع صاحبها خارج العربة عند المغادرة: خروج متسرع لا تفتيش.',
   '{2f448f00-839b-4b6c-a302-8e49bc9981b5,6b65d1e1-6000-482c-a7c0-a3095ab3634e}'),

  ('a3cfb42b-5f73-4b9d-8b1e-bd9566c739ac', '62010000-0000-0000-0000-000000000001', '3', '10',
   'A thread is caught in the luggage latch. Which conclusion does it support?',
   'خيط عالق في مزلاج الأمتعة. أي استنتاج يدعمه؟',
   $j$[{"id":"a","text":"A passenger in the seat tore a garment there.","text_ar":"أحد الركاب على المقعد مزّق ثوبه هناك."},{"id":"b","text":"Someone handled the luggage in a hurry and left fabric behind.","text_ar":"تعامل أحدهم مع الأمتعة على عجل وترك قطعة قماش."},{"id":"c","text":"The latch is broken and can no longer close.","text_ar":"المزلاج مكسور ولم يعد يُغلق."},{"id":"d","text":"The thread came from the seat cover.","text_ar":"الخيط جاء من غطاء المقعد."}]$j$,
   $j${"option_id":"b"}$j$,
   'The latch only closes on the luggage, so the thread places a hurried hand at the bags, not at the seat.',
   'المزلاج يُغلق على الأمتعة فقط، لذا يضع الخيط يدًا متعجلة عند الحقائب لا عند المقعد.',
   '{e0bf0dd3-743f-463d-9715-f5584ea59571}'),

  ('34720caf-3e60-4890-9207-97c275f407af', '62010000-0000-0000-0000-000000000001', '4', '10',
   'The victim phone is missing exactly one message, and the passenger list shows who had a legitimate reason to be aboard. What is the strongest reading?',
   'هاتف الضحية تنقصه رسالة واحدة بالضبط، وقائمة الركاب توضح من كان له سبب مشروع للوجود على القطار. ما أقوى قراءة؟',
   $j$[{"id":"a","text":"The victim arranged a meeting with someone who knew about the contract dispute.","text_ar":"رتّبت الضحية لقاءً مع شخص يعرف بالنزاع على العقد."},{"id":"b","text":"The victim lost the phone before boarding.","text_ar":"فقدت الضحية الهاتف قبل الصعود."},{"id":"c","text":"A passenger took the phone for its value.","text_ar":"أخذ أحد الركاب الهاتف لقيمته."},{"id":"d","text":"The conductor deleted the message during inspection.","text_ar":"حذف المراقب الرسالة أثناء التفتيش."}]$j$,
   $j${"option_id":"a"}$j$,
   'A deleted message plus a short list of legitimate passengers points to a planned meeting with an insider, not a random theft.',
   'رسالة محذوفة مع قائمة قصيرة بركاب شرعيين تشير إلى لقاء مخطط مع شخص من الداخل، لا إلى سرقة عابرة.',
   '{5b96ace1-48c3-4549-b6ca-6fcfdea98ffc,a5477f28-b67a-4865-8fb0-94ccd590b6eb}'),

  ('9a6825ac-bff0-41b0-a750-bdcad449f9d7', '62010000-0000-0000-0000-000000000002', '1', '15',
   'The punch marks and the station clock disagree with the attendant account of when the corridor was empty. What does that establish?',
   'علامات الختم وساعة المحطة لا تتفقان مع رواية المراقب عن وقت خلو الممر. ماذا يثبت ذلك؟',
   $j$[{"id":"a","text":"The station clock is running fast.","text_ar":"ساعة المحطة متقدمة."},{"id":"b","text":"The account of an empty corridor at that minute is false.","text_ar":"رواية خلو الممر في تلك الدقيقة غير صحيحة."},{"id":"c","text":"The train left the station early.","text_ar":"غادر القطار المحطة مبكرًا."},{"id":"d","text":"The punch marks were forged.","text_ar":"علامات الختم مزورة."}]$j$,
   $j${"option_id":"b"}$j$,
   'The punch is made by the railway, not by the witness, so when it contradicts his timing the statement fails.',
   'الختم تصنعه السكة لا الشاهد، فإذا ناقض توقيته سقطت روايته.',
   '{a2ba2df3-e547-4113-ad95-2bcf2a913cbe,51190541-5d08-4368-9a63-dd0d8ca645a9}'),

  ('123edcbb-b80f-427a-823d-fdeded725a5c', '62010000-0000-0000-0000-000000000002', '2', '15',
   'The camera pole covers the platform door only. What does that mean for the reconstruction?',
   'كاميرا المراقبة تغطي باب الرصيف فقط. ماذا يعني ذلك لإعادة البناء؟',
   $j$[{"id":"a","text":"The camera recorded the whole attack.","text_ar":"سجّلت الكاميرا الهجوم كاملًا."},{"id":"b","text":"The service corridor has no camera coverage, so that route must be rebuilt from physical traces.","text_ar":"ممر الخدمة بلا تغطية كاميرا، لذا يجب إعادة بناء ذلك المسار من الآثار المادية."},{"id":"c","text":"The attacker switched the camera off.","text_ar":"أطفأ المهاجم الكاميرا."},{"id":"d","text":"The platform door was never used that night.","text_ar":"لم يُستخدم باب الرصيف تلك الليلة."}]$j$,
   $j${"option_id":"b"}$j$,
   'A blind corridor is where a suspect moves unobserved; the reconstruction has to come from the bags, the thread and the punches.',
   'الممر الأعمى هو حيث يتحرك المشتبه به بلا رقابة؛ إعادة البناء تأتي من الحقائب والخيط والختوم.',
   '{9dc432a0-1148-43d9-81c1-20d802040bd9}'),

  ('4067da52-d9f8-4e8a-8b7c-70396e4b13e8', '62010000-0000-0000-0000-000000000002', '3', '15',
   'Which combination places the weapon in the luggage area rather than at the seat?',
   'أي مجموعة تضع الأداة في منطقة الأمتعة لا عند المقعد؟',
   $j$[{"id":"a","text":"The knife bag, the latch thread and the second blood trace.","text_ar":"كيس السكين وخيط المزلاج وأثر الدم الثاني."},{"id":"b","text":"The rainy window and the station clock.","text_ar":"النافذة الممطرة وساعة المحطة."},{"id":"c","text":"The passenger list on its own.","text_ar":"قائمة الركاب وحدها."},{"id":"d","text":"The punch mark and the platform fragment.","text_ar":"علامة الختم وقطعة الرصيف."}]$j$,
   $j${"option_id":"a"}$j$,
   'Three independent traces agree on the luggage area; the seat is where the victim was found, not where the knife was used.',
   'ثلاثة آثار مستقلة تتفق على منطقة الأمتعة؛ المقعد هو حيث وُجدت الضحية لا حيث استُخدم السكين.',
   '{e97eaba8-f92c-496a-90f2-670304c252aa,e0bf0dd3-743f-463d-9715-f5584ea59571,7a87a05c-875e-48cb-838e-317c207aee44}'),

  ('f0383310-ddd9-42b0-9e33-653f5c59ea0b', '62010000-0000-0000-0000-000000000003', '1', '15',
   'Who had a motive tied to the contract, a reason to meet the victim privately, and access through the service corridor?',
   'من كان لديه دافع مرتبط بالعقد، وسبب للقاء الضحية على انفراد، ووصول عبر ممر الخدمة؟',
   $j$[{"id":"a","text":"Nadia, the passenger in the seat.","text_ar":"نادية، الراكبة على المقعد."},{"id":"b","text":"Karim, the attendant.","text_ar":"كريم، مراقب القطار."},{"id":"c","text":"Fares, the business partner.","text_ar":"فارس، الشريك في العمل."},{"id":"d","text":"An unidentified passenger from the platform.","text_ar":"راكب مجهول من الرصيف."}]$j$,
   $j${"option_id":"c"}$j$,
   'Karim had the access but lied to hide that he let someone through; the contract dispute belongs to the partner.',
   'كان لكريم الوصول لكنه كذب ليخفي أنه سمح لشخص بالمرور؛ النزاع على العقد يخص الشريك.',
   '{a5477f28-b67a-4865-8fb0-94ccd590b6eb,5b96ace1-48c3-4549-b6ca-6fcfdea98ffc}'),

  ('3382cd06-1c33-428f-ae78-69305c3e3f83', '62010000-0000-0000-0000-000000000003', '2', '15',
   'Which evidence chain makes the case hold against a challenge?',
   'أي سلسلة أدلة تجعل القضية تصمد أمام الطعن؟',
   $j$[{"id":"a","text":"The torn ticket on the platform, the thread on the latch, and the contract dispute.","text_ar":"التذكرة الممزقة على الرصيف، والخيط في المزلاج، والنزاع على العقد."},{"id":"b","text":"The rainy window and the passenger list.","text_ar":"النافذة الممطرة وقائمة الركاب."},{"id":"c","text":"The knife bag alone.","text_ar":"كيس السكين وحده."},{"id":"d","text":"The camera pole and the station clock.","text_ar":"عمود الكاميرا وساعة المحطة."}]$j$,
   $j${"option_id":"a"}$j$,
   'Exit, handling of the bags and motive are three independent links that converge on one person.',
   'الخروج والتعامل مع الحقائب والدافع ثلاث حلقات مستقلة تلتقي عند شخص واحد.',
   '{2f448f00-839b-4b6c-a302-8e49bc9981b5,e0bf0dd3-743f-463d-9715-f5584ea59571,a5477f28-b67a-4865-8fb0-94ccd590b6eb}')
) as v(id, stage_id, position, points, prompt, prompt_ar, options, answer_key, explanation, explanation_ar, evidence)
where q.id = v.id::uuid;

-- ---------------------------------------------------------------------------
-- 4b. The Sealed Manor: 9 real questions (3 inspect / 3 trace / 3 resolve)
-- ---------------------------------------------------------------------------
update public.detective_questions q set
  stage_id = v.stage_id::uuid,
  position = v.position::int,
  points = v.points::int,
  penalty = -3,
  prompt = v.prompt,
  prompt_ar = v.prompt_ar,
  options = v.options::jsonb,
  answer_key = v.answer_key::jsonb,
  explanation = v.explanation,
  explanation_ar = v.explanation_ar,
  associated_evidence = v.evidence::uuid[]
from (values
  ('031b7ec4-b2d5-43c9-8558-0c4bc775f806', '73002000-0000-0000-0000-000000000001', '1', '10',
   'The library door is bolted from the inside and shows no sign of force. Which explanation fits?',
   'باب المكتبة مُقفل من الداخل ولا يظهر أثر عنف. أي تفسير يتوافق؟',
   $j$[{"id":"a","text":"The bolt was set from inside by someone who stayed in the room.","text_ar":"أُقفل المزلاج من الداخل بواسطة شخص بقي في الغرفة."},{"id":"b","text":"The bolt was pulled into place from the passage side with a wire later burned in the fireplace.","text_ar":"سُحب المزلاج من جهة الممر بسلك أُحرق لاحقًا في المدفأة."},{"id":"c","text":"The lock is broken, so the door was never really closed.","text_ar":"القفل مكسور، لذا لم يُغلق الباب فعلًا."},{"id":"d","text":"The housekeeper locked it from the corridor with the master key.","text_ar":"أغلقت مدبرة المنزل الباب من الممر بالمفتاح الرئيسي."}]$j$,
   $j${"option_id":"b"}$j$,
   'A door bolted from inside with nobody inside needs a remote method; the wire in the ash supplies it.',
   'باب مُقفل من الداخل ولا أحد داخله يحتاج وسيلة عن بُعد؛ السلك في الرماد يوفّرها.',
   '{73004000-0000-0000-0000-000000000001,73004000-0000-0000-0000-000000000003}'),

  ('f9273723-6b38-4e91-b3c0-8f83cd48c097', '73002000-0000-0000-0000-000000000001', '2', '10',
   'A chess piece lies on the floor beside the desk. How should you read it?',
   'قطعة شطرنج على الأرض بجوار المكتب. كيف تقرأها؟',
   $j$[{"id":"a","text":"It is the weapon used in the crime.","text_ar":"هي الأداة المستخدمة في الجريمة."},{"id":"b","text":"It is a distraction placed to pull attention away from the bookcase.","text_ar":"هي تشتيت وُضع ليصرف الانتباه عن رف الكتب."},{"id":"c","text":"It proves a game was in progress during the crime.","text_ar":"تثبت أن لعبة كانت جارية أثناء الجريمة."},{"id":"d","text":"It is part of the passage mechanism.","text_ar":"هي جزء من آلية الممر."}]$j$,
   $j${"option_id":"b"}$j$,
   'Nothing in the injuries or the mechanism needs a chess piece; its only function in the room is misdirection.',
   'لا شيء في الإصابات أو الآلية يحتاج قطعة شطرنج؛ وظيفتها الوحيدة في الغرفة هي التضليل.',
   '{73004000-0000-0000-0000-000000000002}'),

  ('ec418620-292e-4e66-a669-840a2a7f3f5b', '73002000-0000-0000-0000-000000000001', '3', '10',
   'The inheritance envelope is open, its wax seal broken, and a muddy boot print comes from the garden side. What do the two traces share?',
   'ظرف الميراث مفتوح وختمه الشمعي مكسور، وأثر حذاء موحل قادم من جهة الحديقة. ما الذي يجمعهما؟',
   $j$[{"id":"a","text":"Both belong to the household staff.","text_ar":"كلاهما يعود لطاقم المنزل."},{"id":"b","text":"Both say the room was entered from outside the house, not through the corridor.","text_ar":"كلاهما يقول إن الغرفة دُخلت من خارج المنزل لا من الممر."},{"id":"c","text":"Both were made after the body was found.","text_ar":"كلاهما حدث بعد العثور على الجسد."},{"id":"d","text":"Both point to the housekeeper.","text_ar":"كلاهما يشير إلى مدبرة المنزل."}]$j$,
   $j${"option_id":"b"}$j$,
   'Garden mud and a seal opened by hand put the intruder on the outside route and at the papers.',
   'طين الحديقة وختم فُتح بيد تضع الدخيل على المسار الخارجي وعند الأوراق.',
   '{73004000-0000-0000-0000-000000000006,73004000-0000-0000-0000-000000000007}'),

  ('a7753b7c-8153-453b-808e-dee7ebd37e3e', '73002000-0000-0000-0000-000000000002', '1', '15',
   'The brass latch behind the old book moves, and dust tracks pass behind the shelf. What is behind the bookcase?',
   'المزلاج النحاسي خلف الكتاب القديم يتحرك، وآثار الغبار تمر خلف الرف. ماذا يوجد خلف رف الكتب؟',
   $j$[{"id":"a","text":"A second library.","text_ar":"مكتبة ثانية."},{"id":"b","text":"A hidden passage that links the library to the garden side of the house.","text_ar":"ممر مخفي يربط المكتبة بجهة الحديقة في المنزل."},{"id":"c","text":"A storage cupboard with no exit.","text_ar":"خزانة تخزين بلا مخرج."},{"id":"d","text":"A collapsed wall.","text_ar":"جدار منهار."}]$j$,
   $j${"option_id":"b"}$j$,
   'A working latch plus recent tracks behind the shelf mean the shelf is a door, and the tracks show it was used.',
   'مزلاج يعمل مع آثار حديثة خلف الرف يعنيان أن الرف باب، والآثار تظهر أنه استُخدم.',
   '{73004000-0000-0000-0000-000000000004,73004000-0000-0000-0000-000000000005}'),

  ('2803cf7c-1221-4d35-8635-a6bb32dc747d', '73002000-0000-0000-0000-000000000002', '2', '15',
   'The housekeeper says the master key never left the office. What does the key ledger show?',
   'تقول مدبرة المنزل إن المفتاح الرئيسي لم يخرج من المكتب. ماذا يُظهر سجل المفاتيح؟',
   $j$[{"id":"a","text":"The ledger agrees with her.","text_ar":"السجل يوافق روايتها."},{"id":"b","text":"The key was signed out again after the party began, so her account is incomplete.","text_ar":"سُجّل خروج المفتاح مرة أخرى بعد بدء الحفل، لذا روايتها ناقصة."},{"id":"c","text":"The master key was lost a month earlier.","text_ar":"فُقد المفتاح الرئيسي قبل شهر."},{"id":"d","text":"Only the gardener could sign the key out.","text_ar":"الحديقي وحده كان يمكنه تسجيل المفتاح."}]$j$,
   $j${"option_id":"b"}$j$,
   'The ledger is written as keys change hands, so a second entry after the party contradicts her statement.',
   'يُكتب السجل عند انتقال المفاتيح، لذا فسجل ثانٍ بعد الحفل يناقض روايتها.',
   '{73004000-0000-0000-0000-000000000009}'),

  ('ece1918f-7bda-4d91-98c3-c6f5f321335e', '73002000-0000-0000-0000-000000000002', '3', '15',
   'The pocket watch stopped at 11:40. What does that time fix in the reconstruction?',
   'توقفت ساعة الجيب عند 11:40. أي وقت تحدده في إعادة البناء؟',
   $j$[{"id":"a","text":"The moment the guests arrived.","text_ar":"لحظة وصول الضيوف."},{"id":"b","text":"The struggle that stopped the watch, before the door was found bolted.","text_ar":"العراك الذي أوقف الساعة، قبل أن يُوجد الباب مقفلًا."},{"id":"c","text":"The time the will was signed.","text_ar":"وقت توقيع الوصية."},{"id":"d","text":"The time the housekeeper left the kitchen.","text_ar":"وقت مغادرة المدبرة المطبخ."}]$j$,
   $j${"option_id":"b"}$j$,
   'A watch stops when it is struck in a struggle, which places the violence before the sealed room was discovered.',
   'تتوقف الساعة عند ضربها في عراك، ما يضع العنف قبل اكتشاف الغرفة المقفولة.',
   '{73004000-0000-0000-0000-000000000008}'),

  ('8cf2736e-416d-4ec8-a77a-2a4b2afe9315', '73002000-0000-0000-0000-000000000003', '1', '20',
   'Which route did the intruder take, from entry to exit?',
   'أي مسار سلكه الدخيل من الدخول إلى الخروج؟',
   $j$[{"id":"a","text":"In through the front door, out through a window.","text_ar":"دخل من الباب الأمامي وخرج من نافذة."},{"id":"b","text":"In from the garden, through the hidden passage, and out the same way.","text_ar":"دخل من الحديقة عبر الممر المخفي وخرج بالطريق نفسه."},{"id":"c","text":"In through the library door using the master key.","text_ar":"دخل من باب المكتبة بالمفتاح الرئيسي."},{"id":"d","text":"In from the conservatory and out through the cellar.","text_ar":"دخل من الحديقة الشتوية وخرج من القبو."}]$j$,
   $j${"option_id":"b"}$j$,
   'Mud from the garden and tracks behind the shelf agree on a single route that never crosses the house.',
   'طين الحديقة وآثار خلف الرف يتفقان على مسار واحد لا يعبر المنزل.',
   '{73004000-0000-0000-0000-000000000005,73004000-0000-0000-0000-000000000007,73004000-0000-0000-0000-000000000004}'),

  ('710068d5-b1c3-4702-9143-9b209f450228', '73002000-0000-0000-0000-000000000003', '2', '20',
   'Who had a reason to open the inheritance papers and the means to stage a sealed room?',
   'من كان لديه سبب لفتح أوراق الميراث ووسيلة لتدبير غرفة مقفولة؟',
   $j$[{"id":"a","text":"Agnes Reed, the housekeeper.","text_ar":"أغنيس ريد، مدبرة المنزل."},{"id":"b","text":"Eleanor Vale, the owner.","text_ar":"إليانور ڤيل، المالكة."},{"id":"c","text":"Julian Cross, the solicitor.","text_ar":"جوليان كروس، المحامي."},{"id":"d","text":"An unknown visitor from the garden.","text_ar":"زائر مجهول من الحديقة."}]$j$,
   $j${"option_id":"c"}$j$,
   'The papers are the work of the solicitor and the passage explains how he left the room sealed; the housekeeper handled keys but had no reason to open the envelope.',
   'الأوراق هي عمل المحامي، والممر يفسر كيف ترك الغرفة مقفولة؛ المدبرة تعاملت مع المفاتيح لكن دون سبب لفتح الظرف.',
   '{73004000-0000-0000-0000-000000000006,73004000-0000-0000-0000-000000000004,73004000-0000-0000-0000-000000000009}'),

  ('549b5115-b30c-4891-8f26-8012076e0c8c', '73002000-0000-0000-0000-000000000003', '3', '20',
   'Which chain of evidence makes the sealed-room explanation hold?',
   'أي سلسلة أدلة تجعل تفسير الغرفة المقفولة متماسكًا؟',
   $j$[{"id":"a","text":"The bolted door, the wire in the ash, the working latch and the dust tracks.","text_ar":"الباب المقفل والسلك في الرماد والمزلاج العامل وآثار الغبار."},{"id":"b","text":"The chess piece and the stopped watch.","text_ar":"قطعة الشطرنج والساعة المتوقفة."},{"id":"c","text":"The muddy print on its own.","text_ar":"الأثر الموحل وحده."},{"id":"d","text":"The key ledger and the wax seal.","text_ar":"سجل المفاتيح والختم الشمعي."}]$j$,
   $j${"option_id":"a"}$j$,
   'Each link removes one alternative: no forced entry, nobody inside, and a route that exists.',
   'كل حلقة تلغي بديلًا: لا دخول بالقوة، ولا أحد في الداخل، ومسار موجود.',
   '{73004000-0000-0000-0000-000000000001,73004000-0000-0000-0000-000000000003,73004000-0000-0000-0000-000000000004,73004000-0000-0000-0000-000000000005}')
) as v(id, stage_id, position, points, prompt, prompt_ar, options, answer_key, explanation, explanation_ar, evidence)
where q.id = v.id::uuid;

-- ---------------------------------------------------------------------------
-- 4c. The Vanished Telegram: 9 real questions (3 inspect / 3 trace / 3 resolve)
-- ---------------------------------------------------------------------------
update public.detective_questions q set
  stage_id = v.stage_id::uuid,
  position = v.position::int,
  points = v.points::int,
  penalty = -3,
  prompt = v.prompt,
  prompt_ar = v.prompt_ar,
  options = v.options::jsonb,
  answer_key = v.answer_key::jsonb,
  explanation = v.explanation,
  explanation_ar = v.explanation_ar,
  associated_evidence = v.evidence::uuid[]
from (values
  ('e17bd353-aea9-4732-9276-13878d6e8b89', '74002000-0000-0000-0000-000000000001', '1', '10',
   'The archive stamp does not match the register for that day. What does the mismatch mean?',
   'ختم الأرشيف لا يطابق سجل ذلك اليوم. ماذا يعني هذا التعارض؟',
   $j$[{"id":"a","text":"The stamp is simply worn.","text_ar":"الختم مهترئ ببساطة."},{"id":"b","text":"The file was re-stamped after the removal to hide when the telegram left the archive.","text_ar":"أُعيد ختم الملف بعد الإزالة لإخفاء وقت خروج البرقية من الأرشيف."},{"id":"c","text":"The telegram was filed in the wrong year.","text_ar":"حُفظت البرقية في السنة الخطأ."},{"id":"d","text":"The register was written by another office.","text_ar":"كُتب السجل في مكتب آخر."}]$j$,
   $j${"option_id":"b"}$j$,
   'The stamp is the time mark of the archive itself; when it disagrees with the register, the paper was handled after filing.',
   'الختم هو علامة وقت الأرشيف نفسه؛ وحين يخالف السجل يكون الورق قد جرى التعامل معه بعد الحفظ.',
   '{74004000-0000-0000-0000-000000000001}'),

  ('cde65dc5-e126-479a-a82d-3222211fe76a', '74002000-0000-0000-0000-000000000001', '2', '10',
   'The carbon copy carries a different time from the filed original. What does that reveal?',
   'النسخة الكربونية تحمل توقيتًا مختلفًا عن الأصل المحفوظ. ماذا يكشف ذلك؟',
   $j$[{"id":"a","text":"Two telegrams were sent on the same day.","text_ar":"أُرسلت برقيتان في اليوم نفسه."},{"id":"b","text":"The filed original was rewritten so the telegram would fall outside the meeting window.","text_ar":"أُعيد كتابة الأصل المحفوظ لتقع البرقية خارج نافذة الاجتماع."},{"id":"c","text":"The carbon copy is a forgery.","text_ar":"النسخة الكربونية مزورة."},{"id":"d","text":"The telegraph office used two clocks.","text_ar":"استخدم مكتب التلغراف ساعتين."}]$j$,
   $j${"option_id":"b"}$j$,
   'A carbon copy is made at the same moment as the original, so the times must match unless the original was replaced.',
   'النسخة الكربونية تُصنع في اللحظة نفسها مع الأصل، لذا يجب أن يتطابق التوقيتان إلا إذا استُبدل الأصل.',
   '{74004000-0000-0000-0000-000000000002}'),

  ('8840a2ce-3982-4f47-815a-6706271a697d', '74002000-0000-0000-0000-000000000001', '3', '10',
   'The key log records an official borrowing, and the ministry seal is genuine. What do the two establish?',
   'سجل المفاتيح يسجل استعارة رسمية، والختم الوزاري أصلي. ماذا يثبت الاثنان؟',
   $j$[{"id":"a","text":"An outsider broke into the archive.","text_ar":"اقتحم غريب الأرشيف."},{"id":"b","text":"The removal was done from inside the ministry with official authority.","text_ar":"تمت الإزالة من داخل الوزارة بسلطة رسمية."},{"id":"c","text":"The key log was forged.","text_ar":"سجل المفاتيح مزور."},{"id":"d","text":"The seal was replaced after the theft.","text_ar":"استُبدل الختم بعد السرقة."}]$j$,
   $j${"option_id":"b"}$j$,
   'A genuine seal and a signed key entry exclude an outside intruder; both point inward.',
   'ختم أصلي وقيد مفتاح موقّع يستبعدان دخيلًا من الخارج؛ كلاهما يشير إلى الداخل.',
   '{74004000-0000-0000-0000-000000000003,74004000-0000-0000-0000-000000000008}'),

  ('ac6a6a4b-f27e-4e35-8fd0-84578a860209', '74002000-0000-0000-0000-000000000002', '1', '15',
   'The lining of the diplomatic briefcase is torn. What does that tell you?',
   'بطانة الحقيبة الدبلوماسية ممزقة. ماذا يخبرك ذلك؟',
   $j$[{"id":"a","text":"The briefcase is old and worn.","text_ar":"الحقيبة قديمة ومهترئة."},{"id":"b","text":"The telegram was hidden inside the lining and pulled out in a hurry.","text_ar":"أُخفيت البرقية داخل البطانة وسُحبت على عجل."},{"id":"c","text":"The envoy was carrying a weapon.","text_ar":"كان الموفد يحمل سلاحًا."},{"id":"d","text":"The briefcase was searched at customs.","text_ar":"فُتشت الحقيبة في الجمارك."}]$j$,
   $j${"option_id":"b"}$j$,
   'A lining tears where something flat is forced in and dragged out; the shape matches a folded telegram.',
   'تُمزق البطانة حين يُحشر شيء مسطح ويُسحب؛ الشكل يطابق برقية مطوية.',
   '{74004000-0000-0000-0000-000000000004}'),

  ('8e927fac-e650-41d0-9190-f67931526394', '74002000-0000-0000-0000-000000000002', '2', '15',
   'The platform ticket and the stopped watch disagree about the meeting. What is the correct reading?',
   'تذكرة الرصيف والساعة المتوقفة تختلفان حول الاجتماع. ما القراءة الصحيحة؟',
   $j$[{"id":"a","text":"The meeting never happened.","text_ar":"الاجتماع لم يحدث أبدًا."},{"id":"b","text":"The meeting was moved earlier, and the watch stopped at the original time.","text_ar":"نُقل الاجتماع إلى وقت أبكر، وتوقفت الساعة عند الوقت الأصلي."},{"id":"c","text":"The watch belongs to someone else.","text_ar":"الساعة تعود لشخص آخر."},{"id":"d","text":"The ticket was bought after the meeting.","text_ar":"شُريت التذكرة بعد الاجتماع."}]$j$,
   $j${"option_id":"b"}$j$,
   'The watch fixes when the meeting was planned; the ticket fixes when the envoy was actually on the platform. The gap is the move.',
   'تحدد الساعة وقت الاجتماع المخطط، وتحدد التذكرة وجود الموفد فعلًا على الرصيف. الفارق هو النقل.',
   '{74004000-0000-0000-0000-000000000005,74004000-0000-0000-0000-000000000007}'),

  ('1131bd58-f1d2-474f-a6a9-7b46d3d6a810', '74002000-0000-0000-0000-000000000002', '3', '15',
   'The telegraph wire seal was broken and then refitted. What does that prove?',
   'كُسر ختم سلك التلغراف ثم أُعيد تركيبه. ماذا يثبت ذلك؟',
   $j$[{"id":"a","text":"The wire was damaged in transit.","text_ar":"تلف السلك أثناء النقل."},{"id":"b","text":"Someone opened the line and closed it again to hide that the telegram passed through.","text_ar":"فتح أحدهم الخط وأغلقه مرة أخرى لإخفاء مرور البرقية."},{"id":"c","text":"The telegraph office reseals wires every morning.","text_ar":"مكتب التلغراف يعيد ختم الأسلاك كل صباح."},{"id":"d","text":"The seal is a copy.","text_ar":"الختم نسخة."}]$j$,
   $j${"option_id":"b"}$j$,
   'A resealed wire shows deliberate access that was meant to look untouched.',
   'سلك أُعيد ختمه يُظهر وصولًا متعمدًا أُريد له أن يبدو سليمًا.',
   '{74004000-0000-0000-0000-000000000006}'),

  ('f1a4cc3c-99eb-4aa1-853e-b8ef921756b7', '74002000-0000-0000-0000-000000000003', '1', '20',
   'Who gained from the telegram disappearing on that specific day?',
   'من استفاد من اختفاء البرقية في ذلك اليوم تحديدًا؟',
   $j$[{"id":"a","text":"The archivist, who wanted a quieter register.","text_ar":"أمينة الأرشيف التي أرادت سجلًا أهدأ."},{"id":"b","text":"Anyone who needed the peace vote delayed.","text_ar":"كل من كان يحتاج تأجيل تصويت السلام."},{"id":"c","text":"The railway, which avoided a diplomatic trip.","text_ar":"السكة التي تجنبت رحلة دبلوماسية."},{"id":"d","text":"The telegraph office, which billed for a second wire.","text_ar":"مكتب التلغراف الذي حاسب على سلك ثانٍ."}]$j$,
   $j${"option_id":"b"}$j$,
   'The vote schedule turns the theft into a political instrument: the only measurable gain is delay.',
   'جدول التصويت يحوّل السرقة إلى أداة سياسية: المكسب الوحيد القابل للقياس هو التأجيل.',
   '{74004000-0000-0000-0000-000000000009,74004000-0000-0000-0000-000000000001}'),

  ('74b6acd1-2ddb-45e8-9c11-355256ab6364', '74002000-0000-0000-0000-000000000003', '2', '20',
   'Three traces point to one office. Which conclusion follows?',
   'ثلاثة آثار تشير إلى مكتب واحد. أي استنتاج يترتب؟',
   $j$[{"id":"a","text":"The archive was robbed by a foreign agent.","text_ar":"سُرق الأرشيف بواسطة عميل أجنبي."},{"id":"b","text":"The order to remove the telegram came from inside the ministry.","text_ar":"أمر إزالة البرقية جاء من داخل الوزارة."},{"id":"c","text":"The archivist acted alone for personal gain.","text_ar":"تصرفت أمينة الأرشيف وحدها لمكسب شخصي."},{"id":"d","text":"The telegram was never in the archive.","text_ar":"البرقية لم تكن في الأرشيف أصلًا."}]$j$,
   $j${"option_id":"b"}$j$,
   'A genuine seal, a signed key and a rewritten original describe an internal order, not an outside theft.',
   'ختم أصلي ومفتاح موقّع وأصل أُعيدت كتابته تصف أمرًا داخليًا لا سرقة خارجية.',
   '{74004000-0000-0000-0000-000000000008,74004000-0000-0000-0000-000000000003,74004000-0000-0000-0000-000000000002}'),

  ('8436a3a8-8017-49eb-b21d-f9d5c53155ee', '74002000-0000-0000-0000-000000000003', '3', '20',
   'Which suspect had archive authority, denied ordering the archive opened, and needed the vote delayed?',
   'أي مشتبه كان لديه سلطة على الأرشيف، وأنكر أمر فتحه، وكان يحتاج تأجيل التصويت؟',
   $j$[{"id":"a","text":"Mira Sol, the archivist.","text_ar":"ميرا سول، أمينة الأرشيف."},{"id":"b","text":"Tomas Reed, the rail envoy.","text_ar":"توماس ريد، موفد السكة."},{"id":"c","text":"Minister Adrian Vale.","text_ar":"الوزير أدريان ڤيل."},{"id":"d","text":"An unidentified clerk.","text_ar":"كاتب مجهول."}]$j$,
   $j${"option_id":"c"}$j$,
   'Mira altered the stamp to protect a colleague but had no power to order the removal; the minister had the authority, the motive and a false denial.',
   'غيّرت ميرا الختم لحماية زميل لكن لم تكن تملك سلطة الأمر بالإزالة؛ الوزير كان يملك السلطة والدافع وإنكارًا كاذبًا.',
   '{74004000-0000-0000-0000-000000000003,74004000-0000-0000-0000-000000000009,74004000-0000-0000-0000-000000000002}')
) as v(id, stage_id, position, points, prompt, prompt_ar, options, answer_key, explanation, explanation_ar, evidence)
where q.id = v.id::uuid;

commit;

-- ---------------------------------------------------------------------------
-- Rollback (template). The placeholder content was uniform across all 27 rows:
--   question_type = MULTIPLE_CHOICE, options = Yes/No, answer_key = {"option_id":"a"},
--   points = 10, penalty = -3, associated_evidence = '{}'.
-- Restore per id with:
--   update public.detective_questions set
--     options = '[{"id":"a","text":"Yes","text_ar":"نعم"},{"id":"b","text":"No","text_ar":"لا"}]'::jsonb,
--     answer_key = '{"option_id":"a"}'::jsonb, associated_evidence = '{}'::uuid[], points = 10
--   where id = '<question id>';
-- Case header/scene/evidence rollback: set the affected columns back to NULL where
-- this migration introduced them (last-train case header, scene introductions,
-- manor/telegram public_description).
-- ---------------------------------------------------------------------------
