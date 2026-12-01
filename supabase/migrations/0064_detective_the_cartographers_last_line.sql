-- 0059_detective_the_cartographers_last_line.sql
-- A complete new Detective Mode case: "The Cartographer's Last Line" (آخر خطٍّ للرسّام).
--
-- Scope: one new case, published, with everything the runtime reads:
--   * case header (EN+AR description, briefing, objective, cover, category, difficulty)
--   * one published version, four stages, three scenes
--   * twelve evidence rows with hotspot boxes measured on the shipped plates, plus a
--     close-up image for each row (media/detective/<slug>/evidence/<key>.webp)
--   * eight evidence relations, three suspects with portraits and statements,
--     ten questions (including the single FINAL_CONCLUSION the finish gate requires),
--     nine confrontations, seven timeline events, four hints and the solution
--
-- Art ships in public/media/detective/the-cartographers-last-line/ (cover.webp,
-- scene-1..3.webp, suspects/*.webp, evidence/*.webp). Every path below is relative to
-- public/, the same convention as the rest of the catalogue.
--
-- Data-only and idempotent: fixed UUIDs with ON CONFLICT DO NOTHING. No existing case,
-- question, evidence row, stage, score or session is touched.
--
-- Rollback: delete from detective_cases where slug = 'the-cartographers-last-line';
-- (versions, scenes, evidence, questions, suspects, statements, hints, relations,
-- timeline, solution and confrontations cascade), then remove the media folder.

begin;

insert into public.detective_cases
  (id, slug, title, title_ar, description, description_ar, cover_image_path, case_type, difficulty,
   age_min, age_max, status, created_by, published_at, category, estimated_minutes,
   briefing, briefing_ar, objective, objective_ar)
values (
  '5c0a0000-0000-4000-8000-000000000001',
  'the-cartographers-last-line',
  'The Cartographer''s Last Line',
  'آخر خطٍّ للرسّام',
  $q$Kamal Roshdy, curator of the Alexandria Maritime Museum's chart collection, is found dead in the map room at dawn. The frame on the wall is empty, the chart pinned to the table is a forgery, and three people hold keys. Only one of them can explain a lamp that was burning at 21:12.$q$,
  $q$يُعثر على كمال رشدي، أمين مجموعة الخرائط في متحف الإسكندرية البحري، ميتًا في غرفة الخرائط عند الفجر. الإطار على الحائط فارغ، والخريطة المثبتة على الطاولة مزوّرة، وثلاثة أشخاص يملكون المفاتيح. واحد فقط منهم يستطيع تفسير مصباح كان مضاءً في 21:12.$q$,
  'media/detective/the-cartographers-last-line/cover.webp',
  'FULL', 4, 14, 99, 'PUBLISHED',
  'e4c4f81c-c8ed-4e43-8447-d1394951cb3d', now(),
  'MYSTERY', 30,
  $q$Start with the room: the table, the frame, the card on the table lip and the brass dividers on the floor. Then cross the corridor to the restoration lab, where the lamp keeps its own clock. Finish at the loading dock — and do not arrest the first man with a gap in his rounds.$q$,
  $q$ابدأ بالغرفة: الطاولة، والإطار، والبطاقة على حافة الطاولة، والفرجار النحاسي على الأرض. ثم اعبر الممر إلى معمل الترميم، حيث يحتفظ المصباح بساعته الخاصة. وانتهِ عند رصيف التحميل — ولا تعتقل أول رجل في سجله فجوة.$q$,
  $q$Prove how a forged chart replaced the 1861 original, and identify who had both the access and the thirty-eight minutes.$q$,
  $q$أثبت كيف حلّت خريطة مزوّرة محل أصل 1861، وحدّد من كان يملك صلاحية الدخول والثماني والثلاثين دقيقة.$q$
) on conflict (id) do nothing;

insert into public.detective_case_versions (id, case_id, version_number, status, created_by, published_at)
values ('5c0a0000-0000-4000-8000-000000000002', '5c0a0000-0000-4000-8000-000000000001', 1, 'PUBLISHED',
        'e4c4f81c-c8ed-4e43-8447-d1394951cb3d', now())
on conflict (id) do nothing;

insert into public.detective_stages (id, version_id, stage_key, position, title, title_ar, unlock_rule)
values
  ('5c0a0000-0000-4000-8000-000000000011', '5c0a0000-0000-4000-8000-000000000002', 'initial_scene', 1,
   'The Chart Room', 'غرفة الخرائط', '{}'::jsonb),
  ('5c0a0000-0000-4000-8000-000000000012', '5c0a0000-0000-4000-8000-000000000002', 'evidence_review', 2,
   'The Restoration Lab', 'معمل الترميم', '{}'::jsonb),
  ('5c0a0000-0000-4000-8000-000000000013', '5c0a0000-0000-4000-8000-000000000002', 'witness_check', 3,
   'The Dock and the Alibi', 'الرصيف والحجة', '{}'::jsonb),
  ('5c0a0000-0000-4000-8000-000000000014', '5c0a0000-0000-4000-8000-000000000002', 'final_deduction', 4,
   'The Last Line', 'الخط الأخير', '{}'::jsonb)
on conflict (id) do nothing;

insert into public.detective_scenes (id, version_id, position, title, title_ar, image_path, introduction, introduction_ar)
values
  ('5c0a0000-0000-4000-8000-000000000021', '5c0a0000-0000-4000-8000-000000000002', 1,
   'The Chart Room', 'غرفة الخرائط',
   'media/detective/the-cartographers-last-line/scene-1.webp',
   $q$The map table is still lit. The chart on it is pinned flat and smells of new paper. The wall frame is empty, a humidity card hangs from the table lip, and a pair of brass dividers lies on the floor where the stool fell.$q$,
   $q$طاولة الخرائط ما زالت مضاءة. الخريطة عليها مثبتة ومسطحة وتفوح منها رائحة ورق جديد. إطار الحائط فارغ، وبطاقة رطوبة معلقة على حافة الطاولة، وفرجار نحاسي على الأرض حيث سقط الكرسي.$q$),
  ('5c0a0000-0000-4000-8000-000000000022', '5c0a0000-0000-4000-8000-000000000002', 2,
   'The Restoration Lab', 'معمل الترميم',
   'media/detective/the-cartographers-last-line/scene-2.webp',
   $q$Nothing is out of place in the lab, which is the problem: the ultraviolet lamp has a timer, the logbook has a last line, and the shipping tube is addressed to someone who is not a museum.$q$,
   $q$لا شيء خارج مكانه في المعمل، وهذه هي المشكلة: لمصباح الأشعة فوق البنفسجية مؤقّت، ولدفتر السجل سطر أخير، وأنبوب الشحن مُعنون إلى جهة ليست متحفًا.$q$),
  ('5c0a0000-0000-4000-8000-000000000023', '5c0a0000-0000-4000-8000-000000000002', 3,
   'The Loading Dock', 'رصيف التحميل',
   'media/detective/the-cartographers-last-line/scene-3.webp',
   $q$The service door is ajar, the fish crates are still cold, and the wet prints belong to two different soles. Only one of them walked towards the lab corridor.$q$,
   $q$باب الخدمة موارب، وأقفاص السمك ما زالت باردة، وآثار الأقدام المبللة تعود لنعلين مختلفين. واحد فقط منها مشى باتجاه ممر المعمل.$q$)
on conflict (id) do nothing;

insert into public.detective_evidence
  (id, scene_id, evidence_key, internal_title, public_title, public_title_ar, x, y, width, height,
   zoom_image_path, public_description, public_description_ar, admin_explanation, admin_explanation_ar,
   classification, importance, unlock_rule)
values
  ('5c0a0000-0000-4000-8000-000000000101', '5c0a0000-0000-4000-8000-000000000021', 'chart_on_table',
   'Chart on the map table', 'The chart on the table', 'الخريطة على الطاولة',
   19, 32, 53, 23,
   'media/detective/the-cartographers-last-line/evidence/chart_on_table.webp',
   $q$A coastal survey sheet, pinned flat. The paper is too white for its age, the coastline is drawn with a confident hand, and the ink sits on the surface instead of sinking into the fibre. It is a good copy, not the 1861 original.$q$,
   $q$ورقة مسح ساحلي مثبتة ومسطحة. الورق أكثر بياضًا من عمره المفترض، والساحل مرسوم بيد واثقة، والحبر راكد على السطح لا متشرب في الألياف. إنها نسخة جيدة، ليست أصل 1861.$q$,
   $q$Visual observation that opens the document question. The forgery is proven by pigment dating in the lab, not by the naked eye.$q$,
   $q$ملاحظة بصرية تفتح السؤال المستندي. إثبات التزوير يتم بتأريخ الأصباغ في المعمل، لا بالعين المجردة.$q$,
   'FACT', 5, '{}'::jsonb),

  ('5c0a0000-0000-4000-8000-000000000102', '5c0a0000-0000-4000-8000-000000000021', 'empty_frame',
   'Empty wall frame', 'The empty frame', 'الإطار الفارغ',
   61, 2, 10, 18,
   'media/detective/the-cartographers-last-line/evidence/empty_frame.webp',
   $q$The frame's backing board is still screwed shut and the four brass holders are bent outward, not snapped. The chart was lifted out from the front, quickly, by someone who knew the holders swing open.$q$,
   $q$لوح ظهر الإطار ما زال مثبتًا بالبراغي، والمثبتات النحاسية الأربعة مثنية للخارج لا مكسورة. أُخرجت الخريطة من الأمام، بسرعة، على يد من يعرف أن المثبتات تُفتح بالدوران.$q$,
   $q$Facts about the mount: front removal, no force, no time lost. It narrows the thief to someone who had handled the frame before.$q$,
   $q$حقائق عن التثبيت: إخراج من الأمام، بلا عنف، وبلا إبطاء. يضيّق المشتبه به إلى من تعامل مع الإطار سابقًا.$q$,
   'FACT', 5, '{}'::jsonb),

  ('5c0a0000-0000-4000-8000-000000000103', '5c0a0000-0000-4000-8000-000000000021', 'humidity_card',
   'Humidity log card', 'Humidity log card', 'بطاقة سجل الرطوبة',
   34, 56.5, 5, 4.5,
   'media/detective/the-cartographers-last-line/evidence/humidity_card.webp',
   $q$The card records a manual override at 21:40 — the dehumidifier was switched off from inside the room and back on nine minutes later. The paper where the pen pressed is slightly cockled: the room took on damp.$q$,
   $q$تسجّل البطاقة تجاوزًا يدويًا في 21:40 — أُوقف مزيل الرطوبة من داخل الغرفة وأُعيد بعد تسع دقائق. الورق عند موضع ضغط القلم متموّج قليلًا: الغرفة اكتسبت رطوبة.$q$,
   $q$The override proves someone was inside the room at 21:40 and needed damp, not dry air. It times the visit; it does not name the visitor.$q$,
   $q$التجاوز اليدوي يثبت أن أحدهم كان داخل الغرفة في 21:40 وكان يحتاج رطوبة لا هواءً جافًا. يحدد وقت الزيارة ولا يسمّي الزائر.$q$,
   'OBSERVATION', 4, '{}'::jsonb),

  ('5c0a0000-0000-4000-8000-000000000104', '5c0a0000-0000-4000-8000-000000000021', 'brass_dividers',
   'Brass chart dividers', 'Brass dividers', 'الفرجار النحاسي',
   57, 81, 13, 13,
   'media/detective/the-cartographers-last-line/evidence/brass_dividers.webp',
   $q$A heavy pair of chart dividers, one leg bent and its point chipped. There is no dust on the impact edge. Something pale and sticky is caught in the hinge: not blood, and not dust.$q$,
   $q$فرجار خرائط ثقيل، إحدى ساقيه منحنية وسنّه مشقوق. لا غبار على حافة الارتطام. شيء شاحب ولزج عالق في المفصل: ليس دمًا، وليس غبارًا.$q$,
   $q$The weapon: clean impact edge means it was used after the room was last dusted, and the hinge carries a conservation material that belongs in the lab.$q$,
   $q$السلاح: حافة ارتطام نظيفة تعني أنه استُخدم بعد آخر تنظيف للغرفة، والمفصل يحمل مادة ترميم مكانها المعمل.$q$,
   'FACT', 5, '{}'::jsonb),

  ('5c0a0000-0000-4000-8000-000000000201', '5c0a0000-0000-4000-8000-000000000022', 'uv_lamp_timer',
   'UV lamp and its timer', 'Ultraviolet lamp and timer', 'مصباح الأشعة والمؤقّت',
   33, 5, 21, 25,
   'media/detective/the-cartographers-last-line/evidence/uv_lamp_timer.webp',
   $q$The lamp's timer reads 38 minutes, started 21:12, stopped 21:50. The lamp head is still warm. The lab's paper log says the room was dark and empty from 20:30.$q$,
   $q$مؤقّت المصباح يقرأ 38 دقيقة، بدأ 21:12 وتوقف 21:50. رأس المصباح ما زال دافئًا. سجل المعمل الورقي يقول إن الغرفة كانت مظلمة وفارغة من 20:30.$q$,
   $q$Decisive. The lamp is the case's independent clock and it places a person in the lab inside the window the logbook denies.$q$,
   $q$حاسم. المصباح ساعة مستقلة للقضية، ويضع شخصًا في المعمل داخل النافذة التي ينكرها الدفتر.$q$,
   'FACT', 5, '{}'::jsonb),

  ('5c0a0000-0000-4000-8000-000000000202', '5c0a0000-0000-4000-8000-000000000022', 'shipping_tube',
   'Addressed shipping tube', 'Addressed shipping tube', 'أنبوب شحن مُعنون',
   67, 9, 11, 63,
   'media/detective/the-cartographers-last-line/evidence/shipping_tube.webp',
   $q$A rigid tube with a typed address label: a private collector in Athens, no return address, and two initials pencilled in the corner — N.F. The tube is empty and its cap is on the bench, not on the tube.$q$,
   $q$أنبوب صلب عليه ملصق عنوان مطبوع: جامع خاص في أثينا، بلا عنوان مرسل، وحرفان بالقلم الرصاص في الزاوية — ن.ف. الأنبوب فارغ وغطاؤه على المنضدة لا عليه.$q$,
   $q$The initials are a lead, not a proof: the tube shows an object left the museum privately. Matching the initials to a person needs the handwriting and the dispatch line.$q$,
   $q$الحرفان خيط لا دليل: الأنبوب يثبت أن قطعة خرجت من المتحف بشكل خاص. مطابقة الحرفين بشخص تحتاج الخط وسطر الإرسال.$q$,
   'FACT', 5, '{}'::jsonb),

  ('5c0a0000-0000-4000-8000-000000000203', '5c0a0000-0000-4000-8000-000000000022', 'pigment_jars',
   'Modern pigment jar and gel pot', 'Pigment jar and gel pot', 'برطمان صبغة ووعاء هلام',
   25, 54, 27, 15,
   'media/detective/the-cartographers-last-line/evidence/pigment_jars.webp',
   $q$A jar labelled with a modern synthetic green, opened, its lid off. Beside it a pot of conservation gel with a scoop mark. Both are the materials of a fast, professional forgery — and both are missing from the lab's inventory sheet.$q$,
   $q$برطمان مُعنون بصبغة خضراء صناعية حديثة، مفتوح وبلا غطاء. بجواره وعاء هلام ترميم عليه أثر ملعقة. كلاهما مواد تزوير سريع ومحترف — وكلاهما غائب عن كشف جرد المعمل.$q$,
   $q$Synthetic phthalocyanine green was not manufactured before 1935, so it cannot appear on a sheet dated 1861. The missing inventory line shows the jar was taken off the books.$q$,
   $q$الأخضر الصناعي من عائلة الفثالوسيانين لم يُصنع قبل 1935، فلا يمكن أن يظهر على ورقة مؤرخة 1861. وغياب السطر من الجرد يعني أن البرطمان أُخرج من السجلات.$q$,
   'FACT', 4, '{}'::jsonb),

  ('5c0a0000-0000-4000-8000-000000000204', '5c0a0000-0000-4000-8000-000000000022', 'lab_logbook',
   'Restoration logbook', 'Lab logbook', 'دفتر سجل المعمل',
   20, 69, 36, 16,
   'media/detective/the-cartographers-last-line/evidence/lab_logbook.webp',
   $q$The last entry is timed 20:30 and signed with the conservator's initials. The ink is the same as the entry above it, but the page has been turned while the previous page was still wet: two letters are smudged onto it.$q$,
   $q$آخر تدوين الساعة 20:30 وموقّع بأحرف أمينة الترميم. الحبر هو نفسه حبر التدوين السابق، لكن الصفحة قُلبت وسابقتها ما زالت مبللة: حرفان تلطّخا عليها.$q$,
   $q$The smudge shows the log was written in one sitting and back-dated. A written alibi is only as good as the clock that can contradict it.$q$,
   $q$التلطخ يثبت أن السجل كُتب في جلسة واحدة وبتاريخ سابق. الحجة المكتوبة لا تساوي أكثر من الساعة التي يمكنها تكذيبها.$q$,
   'OBSERVATION', 4, '{}'::jsonb),

  ('5c0a0000-0000-4000-8000-000000000301', '5c0a0000-0000-4000-8000-000000000023', 'service_door',
   'Service door left ajar', 'Service door ajar', 'باب الخدمة الموارب',
   19, 9, 13, 57,
   'media/detective/the-cartographers-last-line/evidence/service_door.webp',
   $q$The door stands open on its latch, not forced: the bolt is retracted and the frame is unmarked. It was opened with a key or from the inside, and left that way.$q$,
   $q$الباب مفتوح على مزلاجه، لا مُكسرًا: المسمار مسحوب والإطار سليم. فُتح بمفتاح أو من الداخل، وتُرك هكذا.$q$,
   $q$Rules out a break-in and explains how a tube left the building without crossing a public hall.$q$,
   $q$ينفي الاقتحام، ويفسّر كيف خرج أنبوب من المبنى دون عبور قاعة عامة.$q$,
   'OBSERVATION', 3, '{}'::jsonb),

  ('5c0a0000-0000-4000-8000-000000000302', '5c0a0000-0000-4000-8000-000000000023', 'fish_crates',
   'Fish crates after closing', 'Fish crates', 'أقفاص السمك',
   33, 43, 16, 21,
   'media/detective/the-cartographers-last-line/evidence/fish_crates.webp',
   $q$Three crates of iced fish, delivered after closing, with no museum paperwork. The supplier's name is chalked on the side. This is the guard's private arrangement — and the reason for his missing twenty-two minutes.$q$,
   $q$ثلاثة أقفاص سمك مثلج، وُصلت بعد الإغلاق بلا أوراق رسمية للمتحف. اسم المورّد مكتوب بالطباشير على الجانب. هذا ترتيب خاص بالحارس — وسبب اختفاء اثنتين وعشرين دقيقة من سجله.$q$,
   $q$Red herring with an explanation: the delivery accounts for the guard's gap and the open door, but nothing here places him in the map room.$q$,
   $q$خيط مضلّل له تفسير: التوصيل يفسّر فجوة الحارس والباب المفتوح، لكن لا شيء هنا يضعه في غرفة الخرائط.$q$,
   'OBSERVATION', 3, '{}'::jsonb),

  ('5c0a0000-0000-4000-8000-000000000303', '5c0a0000-0000-4000-8000-000000000023', 'wet_boot_prints',
   'Two sets of wet prints', 'Two sets of wet prints', 'مجموعتا آثار مبللة',
   33, 74, 45, 18,
   'media/detective/the-cartographers-last-line/evidence/wet_boot_prints.webp',
   $q$One sole is a wide work boot that turns right, towards the crates. The other is a narrow flat shoe that walks straight on, through the dock and into the corridor that serves the lab. They overlap once.$q$,
   $q$أحد النعلين حذاء عمل عريض ينعطف يمينًا نحو الأقفاص. الآخر حذاء مسطح ضيق يمضي مستقيمًا عبر الرصيف إلى الممر المؤدي للمعمل. يتقاطعان مرة واحدة.$q$,
   $q$Direction of travel is the useful part: the narrow sole is the one that leaves the dock towards the restoration corridor, and it is the same height as the museum's indoor staff.$q$,
   $q$المفيد هو اتجاه الحركة: النعل الضيق هو الذي يغادر الرصيف نحو ممر الترميم، وارتفاعه كحذاء العاملين داخل المتحف.$q$,
   'INFERENCE', 4, '{}'::jsonb),

  ('5c0a0000-0000-4000-8000-000000000304', '5c0a0000-0000-4000-8000-000000000023', 'trolley_manifest',
   'Trolley and dispatch manifest', 'Trolley and manifest', 'العربة وبيان الشحن',
   75, 43, 18, 29,
   'media/detective/the-cartographers-last-line/evidence/trolley_manifest.webp',
   $q$The trolley's clipboard holds a dispatch manifest with one line struck out: a rigid tube, collected at 22:10 by courier, destination Athens. The strike-through is in fresh ink and the courier's signature is missing.$q$,
   $q$على لوح العربة بيان إرسال بسطر واحد مشطوب: أنبوب صلب، استُلم 22:10 بواسطة مندوب، الوجهة أثينا. الشطب بحبر حديث وتوقيع المندوب غائب.$q$,
   $q$Ties the empty tube to a time and a destination, and shows the line was removed from the record after the fact rather than never written.$q$,
   $q$يربط الأنبوب الفارغ بوقت وجهة، ويُظهر أن السطر أُزيل من السجل لاحقًا لا أنه لم يُكتب أصلًا.$q$,
   'OBSERVATION', 3, '{}'::jsonb)
on conflict (id) do nothing;

-- ---------------------------------------------------------------------------
-- Evidence relations (the links the board rewards)
-- ---------------------------------------------------------------------------
insert into public.detective_evidence_relations
  (id, version_id, from_evidence_id, to_evidence_id, relation_type, public_explanation, admin_explanation)
values
  ('5c0a0000-0000-4000-8000-000000001501', '5c0a0000-0000-4000-8000-000000000002',
   '5c0a0000-0000-4000-8000-000000000101', '5c0a0000-0000-4000-8000-000000000203', 'SUPPORTS',
   $q$The copy on the table is painted with the lab's modern green: the forgery was made in this building.$q$,
   $q$Pigment from the lab jar matches the copy's coastline; the copy was produced on site, not bought.$q$),
  ('5c0a0000-0000-4000-8000-000000001502', '5c0a0000-0000-4000-8000-000000000002',
   '5c0a0000-0000-4000-8000-000000000201', '5c0a0000-0000-4000-8000-000000000204', 'CONTRADICTS',
   $q$The lamp ran from 21:12 to 21:50; the logbook says the lab was dark and empty from 20:30.$q$,
   $q$Two clocks, one room: the timer is mechanical and independent, the logbook is written by hand.$q$),
  ('5c0a0000-0000-4000-8000-000000001503', '5c0a0000-0000-4000-8000-000000000002',
   '5c0a0000-0000-4000-8000-000000000202', '5c0a0000-0000-4000-8000-000000000304', 'SUPPORTS',
   $q$The empty tube on the bench is the tube struck out of the dispatch manifest at 22:10.$q$,
   $q$Same object, same destination, same night: the manifest line was removed after the fact.$q$),
  ('5c0a0000-0000-4000-8000-000000001504', '5c0a0000-0000-4000-8000-000000000002',
   '5c0a0000-0000-4000-8000-000000000303', '5c0a0000-0000-4000-8000-000000000301', 'CONTEXTUAL',
   $q$The narrow prints pass through the open service door and continue towards the lab corridor.$q$,
   $q$Direction, not just presence: the prints leave the dock on the museum side.$q$),
  ('5c0a0000-0000-4000-8000-000000001505', '5c0a0000-0000-4000-8000-000000000002',
   '5c0a0000-0000-4000-8000-000000000302', '5c0a0000-0000-4000-8000-000000000301', 'CONTEXTUAL',
   $q$The after-hours fish delivery kept the service door open — which explains the door without explaining the death.$q$,
   $q$The red herring's own explanation: the guard's arrangement, not the killer's entry.$q$),
  ('5c0a0000-0000-4000-8000-000000001506', '5c0a0000-0000-4000-8000-000000000002',
   '5c0a0000-0000-4000-8000-000000000102', '5c0a0000-0000-4000-8000-000000000101', 'TEMPORAL',
   $q$The original left the frame, and a copy was already pinned out on the table: the swap came first, the murder after.$q$,
   $q$Order of events: removal, then the visit that interrupted the finishing work.$q$),
  ('5c0a0000-0000-4000-8000-000000001507', '5c0a0000-0000-4000-8000-000000000002',
   '5c0a0000-0000-4000-8000-000000000104', '5c0a0000-0000-4000-8000-000000000103', 'CONTEXTUAL',
   $q$The dividers fell beside the table the same evening the room was made damp: the struggle and the override belong to one visit.$q$,
   $q$One visit, two traces: the damp was wanted for the paper, the weapon was not planned.$q$),
  ('5c0a0000-0000-4000-8000-000000001508', '5c0a0000-0000-4000-8000-000000000002',
   '5c0a0000-0000-4000-8000-000000000104', '5c0a0000-0000-4000-8000-000000000101', 'CONTEXTUAL',
   $q$The weapon lies within arm's reach of the table where the copy was being finished.$q$,
   $q$The divider was on the table as a tool, and became a weapon in the same place.$q$)
on conflict (id) do nothing;

-- ---------------------------------------------------------------------------
-- Questions: three for the room, three for the lab, two for the dock, two to close
-- ---------------------------------------------------------------------------
insert into public.detective_questions
  (id, version_id, stage_id, question_type, prompt, prompt_ar, options, answer_key, accepted_alternatives,
   explanation, explanation_ar, associated_evidence, points, penalty, position)
values
  ('5c0a0000-0000-4000-8000-000000001001', '5c0a0000-0000-4000-8000-000000000002',
   '5c0a0000-0000-4000-8000-000000000011', 'MULTIPLE_CHOICE',
   $q$The frame on the wall is empty. What does its mount tell you about how the chart left the room?$q$,
   $q$الإطار على الحائط فارغ. ماذا يقول لك تثبيته عن طريقة خروج الخريطة من الغرفة؟$q$,
   $j$[{"id":"a","text":"The frame was broken open from behind.","text_ar":"كُسر الإطار من الخلف."},{"id":"b","text":"The chart was lifted out from the front by someone who knew the brass holders swing open.","text_ar":"أُخرجت الخريطة من الأمام على يد من يعرف أن المثبتات النحاسية تُفتح بالدوران."},{"id":"c","text":"The chart was never in the frame.","text_ar":"الخريطة لم تكن في الإطار أصلًا."},{"id":"d","text":"The thief took the whole frame and brought it back.","text_ar":"أخذ السارق الإطار كله ثم أعاده."}]$j$::jsonb,
   $j${"option_id":"b"}$j$::jsonb,
   '[]'::jsonb,
   $q$The backing board is still screwed shut and the holders are bent outward, not snapped: the chart came out of the front, quickly, without tools.$q$,
   $q$لوح الظهر ما زال مثبتًا بالبراغي، والمثبتات مثنية للخارج لا مكسورة: خرجت الخريطة من الأمام، بسرعة، وبلا أدوات.$q$,
   array['5c0a0000-0000-4000-8000-000000000102']::uuid[], 10, -3, 1),

  ('5c0a0000-0000-4000-8000-000000001002', '5c0a0000-0000-4000-8000-000000000002',
   '5c0a0000-0000-4000-8000-000000000011', 'MULTIPLE_CHOICE',
   $q$The sheet on the table is not the 1861 original. Which observation supports that before any laboratory test?$q$,
   $q$الورقة على الطاولة ليست أصل 1861. أي ملاحظة تدعم ذلك قبل أي فحص معملي؟$q$,
   $j$[{"id":"a","text":"It is rolled rather than flat.","text_ar":"إنها ملفوفة لا مسطحة."},{"id":"b","text":"The paper is too white for its age and the ink sits on the surface.","text_ar":"الورق أكثر بياضًا من عمره والحبر راكد على السطح."},{"id":"c","text":"It carries no coastline at all.","text_ar":"لا تحمل أي خط ساحلي."},{"id":"d","text":"It is signed by the curator.","text_ar":"عليها توقيع أمين المتحف."}]$j$::jsonb,
   $j${"option_id":"b"}$j$::jsonb,
   '[]'::jsonb,
   $q$Paper that has not aged and ink that has not sunk are the two things a forger cannot fake quickly. The laboratory turns the observation into a date.$q$,
   $q$ورق لم يعتّق وحبر لم يتشرب هما ما لا يستطيع المزوّر تزييفه بسرعة. المعمل يحوّل الملاحظة إلى تاريخ.$q$,
   array['5c0a0000-0000-4000-8000-000000000101']::uuid[], 10, -3, 2),

  ('5c0a0000-0000-4000-8000-000000001003', '5c0a0000-0000-4000-8000-000000000002',
   '5c0a0000-0000-4000-8000-000000000011', 'MULTIPLE_CHOICE',
   $q$The humidity card records a manual override at 21:40 and the room stayed damp. What is the simplest reading?$q$,
   $q$تسجّل بطاقة الرطوبة تجاوزًا يدويًا في 21:40 وبقيت الغرفة رطبة. ما أبسط قراءة؟$q$,
   $j$[{"id":"a","text":"The dehumidifier failed on its own.","text_ar":"تعطّل مزيل الرطوبة من تلقاء نفسه."},{"id":"b","text":"Someone inside the room switched it off, and back on nine minutes later.","text_ar":"أحدهم داخل الغرفة أوقفه، ثم أعاده بعد تسع دقائق."},{"id":"c","text":"The cleaners opened a window in the morning.","text_ar":"فتح عمال النظافة نافذة في الصباح."},{"id":"d","text":"The card was filled in the next day.","text_ar":"البطاقة مُلئت في اليوم التالي."}]$j$::jsonb,
   $j${"option_id":"b"}$j$::jsonb,
   '[]'::jsonb,
   $q$A manual override is a hand on a switch, from inside. It fixes a visit at 21:40; it does not name the visitor.$q$,
   $q$التجاوز اليدوي يد على المفتاح، من الداخل. يثبّت زيارة في 21:40 ولا يسمّي الزائر.$q$,
   array['5c0a0000-0000-4000-8000-000000000103']::uuid[], 10, -3, 3),

  ('5c0a0000-0000-4000-8000-000000001004', '5c0a0000-0000-4000-8000-000000000002',
   '5c0a0000-0000-4000-8000-000000000012', 'MULTIPLE_CHOICE',
   $q$The UV lamp timer reads 38 minutes, 21:12 to 21:50. The logbook says the lab was empty from 20:30. Which conclusion is safe?$q$,
   $q$مؤقّت مصباح الأشعة يقرأ 38 دقيقة، من 21:12 إلى 21:50. والسجل يقول إن المعمل كان فارغًا من 20:30. أي استنتاج آمن؟$q$,
   $j$[{"id":"a","text":"The timer is broken, so the lamp proves nothing.","text_ar":"المؤقّت معطّل، فالمصباح لا يثبت شيئًا."},{"id":"b","text":"Someone used the lamp inside that window, and the logbook's last line cannot be trusted.","text_ar":"أحدهم استخدم المصباح داخل تلك النافذة، وآخر سطر في السجل لا يُوثق به."},{"id":"c","text":"The cleaning staff left the lamp on.","text_ar":"عمال النظافة تركوا المصباح مضاءً."},{"id":"d","text":"The logbook is right, so the lamp was on in the morning.","text_ar":"السجل صحيح، إذن كان المصباح مضاءً في الصباح."}]$j$::jsonb,
   $j${"option_id":"b"}$j$::jsonb,
   '[]'::jsonb,
   $q$The timer is mechanical and runs on its own; the logbook is written by the person whose alibi it is. When they disagree, the independent clock wins.$q$,
   $q$المؤقّت ميكانيكي ويعمل وحده؛ والسجل يكتبه الشخص الذي تُبرّئه حجته. وعند التعارض، تفوز الساعة المستقلة.$q$,
   array['5c0a0000-0000-4000-8000-000000000201','5c0a0000-0000-4000-8000-000000000204']::uuid[], 15, -3, 1),

  ('5c0a0000-0000-4000-8000-000000001005', '5c0a0000-0000-4000-8000-000000000002',
   '5c0a0000-0000-4000-8000-000000000012', 'MULTIPLE_CHOICE',
   $q$The shipping tube is addressed to a private collector in Athens, has no return address and carries the pencilled initials N.F. What does it establish?$q$,
   $q$أنبوب الشحن مُعنون إلى جامع خاص في أثينا، بلا عنوان مرسل، وعليه الحرفان بالقلم الرصاص ن.ف. ماذا يثبت؟$q$,
   $j$[{"id":"a","text":"The museum was selling surplus stock officially.","text_ar":"المتحف كان يبيع مخزونًا فائضًا رسميًا."},{"id":"b","text":"A museum object was being sent privately; the initials are a lead, not yet a proof.","text_ar":"قطعة متحفية كانت تُرسل بشكل خاص؛ والحرفان خيط لا دليل بعد."},{"id":"c","text":"The tube belongs to the courier company.","text_ar":"الأنبوب يخص شركة الشحن."},{"id":"d","text":"The 1861 chart was returned to Athens.","text_ar":"خريطة 1861 أُعيدت إلى أثينا."}]$j$::jsonb,
   $j${"option_id":"b"}$j$::jsonb,
   '[]'::jsonb,
   $q$An address with no return, a private buyer and initials in pencil: it proves a private shipment. Matching N.F. to a person still needs the handwriting and the dispatch line.$q$,
   $q$عنوان بلا مرسل، ومشترٍ خاص، وحرفان بالقلم الرصاص: يثبت إرسالًا خاصًا. ومطابقة ن.ف. بشخص تحتاج الخط وسطر الإرسال.$q$,
   array['5c0a0000-0000-4000-8000-000000000202']::uuid[], 15, -3, 2),

  ('5c0a0000-0000-4000-8000-000000001006', '5c0a0000-0000-4000-8000-000000000002',
   '5c0a0000-0000-4000-8000-000000000012', 'EVIDENCE_RELATIONSHIP',
   $q$Put the two records side by side. Which relation holds between the ultraviolet lamp's timer and the lab logbook?$q$,
   $q$ضع السجلين جنبًا إلى جنب. أي علاقة تربط مؤقّت مصباح الأشعة بدفتر سجل المعمل؟$q$,
   '[]'::jsonb,
   $j${"from":"5c0a0000-0000-4000-8000-000000000201","to":"5c0a0000-0000-4000-8000-000000000204","relation":"CONTRADICTS"}$j$::jsonb,
   '[]'::jsonb,
   $q$The lamp says 21:12 to 21:50; the page says empty from 20:30. They cannot both be true, so the relation is a contradiction.$q$,
   $q$المصباح يقول 21:12 إلى 21:50؛ والصفحة تقول فارغ من 20:30. لا يمكن أن يصح الاثنان، فالعلاقة تناقض.$q$,
   array['5c0a0000-0000-4000-8000-000000000201','5c0a0000-0000-4000-8000-000000000204']::uuid[], 20, -3, 3),

  ('5c0a0000-0000-4000-8000-000000001007', '5c0a0000-0000-4000-8000-000000000002',
   '5c0a0000-0000-4000-8000-000000000013', 'MULTIPLE_CHOICE',
   $q$The guard's log has a twenty-two minute gap and the service door was left open. What does that prove?$q$,
   $q$في سجل الحارس فجوة اثنتين وعشرين دقيقة، وباب الخدمة تُرك مفتوحًا. ماذا يثبت ذلك؟$q$,
   $j$[{"id":"a","text":"That he killed the curator.","text_ar":"أنه قتل أمين المتحف."},{"id":"b","text":"That he let an unauthorised delivery in; it explains the gap and the door, not the death.","text_ar":"أنه سمح بتوصيل غير رسمي بالدخول؛ يفسّر الفجوة والباب، لا الوفاة."},{"id":"c","text":"That he was asleep in the guard room.","text_ar":"أنه كان نائمًا في غرفة الحراسة."},{"id":"d","text":"That someone stole his keys.","text_ar":"أن أحدهم سرق مفاتيحه."}]$j$::jsonb,
   $j${"option_id":"b"}$j$::jsonb,
   '[]'::jsonb,
   $q$The crates are still cold and chalked with the supplier's name: the gap is a private delivery, and a private delivery is a disciplinary matter, not a murder.$q$,
   $q$الأقفاص ما زالت باردة وعليها اسم المورّد بالطباشير: الفجوة توصيل خاص، والتوصيل الخاص مسألة تأديبية لا جريمة قتل.$q$,
   array['5c0a0000-0000-4000-8000-000000000302','5c0a0000-0000-4000-8000-000000000301']::uuid[], 15, -3, 1),

  ('5c0a0000-0000-4000-8000-000000001008', '5c0a0000-0000-4000-8000-000000000002',
   '5c0a0000-0000-4000-8000-000000000013', 'MULTIPLE_CHOICE',
   $q$Two sets of wet prints cross the dock. Which detail carries the most weight?$q$,
   $q$مجموعتان من آثار الأقدام المبللة تعبران الرصيف. أي تفصيل هو الأثقل؟$q$,
   $j$[{"id":"a","text":"There are two people, so both are suspects.","text_ar":"هناك شخصان، إذن كلاهما مشتبه به."},{"id":"b","text":"One set turns to the crates; the other walks straight to the corridor that serves the lab.","text_ar":"مجموعة تنعطف نحو الأقفاص، والأخرى تمضي مستقيمة إلى الممر المؤدي للمعمل."},{"id":"c","text":"The prints are wet, so they must be recent.","text_ar":"الآثار مبللة، إذن هي حديثة بالضرورة."},{"id":"d","text":"The prints show the door was forced.","text_ar":"الآثار تُظهر أن الباب كُسر."}]$j$::jsonb,
   $j${"option_id":"b"}$j$::jsonb,
   '[]'::jsonb,
   $q$Two people in a dock is normal. Direction is not: only the narrow sole leaves the dock towards the restoration corridor.$q$,
   $q$وجود شخصين في رصيف أمر عادي. الاتجاه ليس عاديًا: النعل الضيق وحده يغادر الرصيف نحو ممر الترميم.$q$,
   array['5c0a0000-0000-4000-8000-000000000303']::uuid[], 15, -3, 2),

  ('5c0a0000-0000-4000-8000-000000001009', '5c0a0000-0000-4000-8000-000000000002',
   '5c0a0000-0000-4000-8000-000000000014', 'SUSPECT_SELECTION',
   $q$Who took the 1861 chart and killed Kamal Roshdy?$q$,
   $q$من أخذ خريطة 1861 وقتل كمال رشدي؟$q$,
   $j$[{"id":"a","text":"Nadia Fahmy, paper conservator","text_ar":"نادية فهمي، أمينة ترميم الورق"},{"id":"b","text":"Adel Mansour, night guard","text_ar":"عادل منصور، حارس الليل"},{"id":"c","text":"Dr. Hoda Selim, assistant curator","text_ar":"د. هدى سليم، أمينة المتحف المساعدة"}]$j$::jsonb,
   $j${"option_id":"a"}$j$::jsonb,
   '[]'::jsonb,
   $q$Nadia Fahmy: the lamp ran for her thirty-eight minutes, the copy carries her lab's modern green, the tube is pencilled N.F., and the prints that leave the dock walk to her corridor.$q$,
   $q$نادية فهمي: المصباح عمل لثماني وثلاثين دقيقة، والنسخة تحمل أخضر معملها الحديث، والأنبوب عليه ن.ف.، والآثار التي تغادر الرصيف تمضي إلى ممرها.$q$,
   array['5c0a0000-0000-4000-8000-000000000201','5c0a0000-0000-4000-8000-000000000202','5c0a0000-0000-4000-8000-000000000203','5c0a0000-0000-4000-8000-000000000303']::uuid[], 25, -3, 1),

  ('5c0a0000-0000-4000-8000-000000001010', '5c0a0000-0000-4000-8000-000000000002',
   '5c0a0000-0000-4000-8000-000000000014', 'FINAL_CONCLUSION',
   $q$Which chain proves the theft and the killing without leaning on the guard's missing minutes?$q$,
   $q$أي سلسلة تثبت السرقة والقتل دون الاعتماد على دقائق الحارس المفقودة؟$q$,
   $j$[{"id":"a","text":"The open dock door, the fish crates and the prints.","text_ar":"باب الرصيف المفتوح وأقفاص السمك والآثار."},{"id":"b","text":"The lamp timer, the modern green in the forgery, the addressed tube with N.F., and the prints that walk to the lab corridor.","text_ar":"مؤقّت المصباح، والأخضر الحديث في النسخة المزوّرة، والأنبوب المُعنون بحرفي ن.ف.، والآثار التي تمشي إلى ممر المعمل."},{"id":"c","text":"The empty frame and the humidity card.","text_ar":"الإطار الفارغ وبطاقة الرطوبة."},{"id":"d","text":"The lab logbook on its own.","text_ar":"دفتر سجل المعمل وحده."}]$j$::jsonb,
   $j${"option_id":"b"}$j$::jsonb,
   '[]'::jsonb,
   $q$Each link is independent of the guard: a mechanical clock, a pigment that did not exist in 1861, a private address with initials, and a direction of travel. The guard's gap explains the door and nothing else.$q$,
   $q$كل حلقة مستقلة عن الحارس: ساعة ميكانيكية، وصبغة لم تكن موجودة في 1861، وعنوان خاص بحرفين، واتجاه حركة. فجوة الحارس تفسّر الباب ولا شيء غيره.$q$,
   array['5c0a0000-0000-4000-8000-000000000201','5c0a0000-0000-4000-8000-000000000203','5c0a0000-0000-4000-8000-000000000202','5c0a0000-0000-4000-8000-000000000303']::uuid[], 25, -3, 2)
on conflict (id) do nothing;

-- ---------------------------------------------------------------------------
-- Suspects
-- ---------------------------------------------------------------------------
insert into public.detective_suspects
  (id, version_id, name, name_ar, portrait_path, description, description_ar, relationship, relationship_ar,
   background, timeline, alibi, alibi_ar, motive, motive_ar)
values
  ('5c0a0000-0000-4000-8000-000000000901', '5c0a0000-0000-4000-8000-000000000002',
   'Nadia Fahmy', 'نادية فهمي',
   'media/detective/the-cartographers-last-line/suspects/nadia.webp',
   $q$The museum's paper conservator. Twelve years of the steadiest hands in the building, and a brother whose debts she has been paying since spring.$q$,
   $q$أمينة ترميم الورق في المتحف. اثنتا عشرة سنة من أثبت أيادٍ في المبنى، وأخ تسدّد ديونه منذ الربيع.$q$,
   $q$Restored the chart collection and, besides the curator, is the only person with a key to the frame cabinet.$q$,
   $q$رمّمت مجموعة الخرائط، وهي — إلى جانب أمين المتحف — الشخص الوحيد الذي يملك مفتاح خزانة الإطارات.$q$,
   $q$Trained in Cairo, hired at twenty-two, and the author of the museum's own paper-handling manual. She signs her work with her initials, N.F., in pencil at the corner of every sheet she treats.$q$,
   '[]'::jsonb,
   $q$Clocked out at 20:30 and says she went straight home.$q$,
   $q$بصمت خروجها في 20:30 وتقول إنها ذهبت إلى البيت مباشرة.$q$,
   $q$The curator had found her study copies leaving the building as originals and had scheduled an audit for the next morning.$q$,
   $q$كان أمين المتحف قد اكتشف أن نسخها الدراسية تخرج من المبنى كأصول، وحدّد جردًا في الصباح التالي.$q$),

  ('5c0a0000-0000-4000-8000-000000000902', '5c0a0000-0000-4000-8000-000000000002',
   'Adel Mansour', 'عادل منصور',
   'media/detective/the-cartographers-last-line/suspects/adel.webp',
   $q$Night guard, eleven years on the same corridor. He knows every door in the building and every one of them knows him back.$q$,
   $q$حارس ليلي، إحدى عشرة سنة في الممر نفسه. يعرف كل باب في المبنى، وكل باب يعرفه.$q$,
   $q$Holds the service-door keys and writes the round log the investigators are reading.$q$,
   $q$يحمل مفاتيح باب الخدمة ويكتب سجل الدوريات الذي يقرأه المحققون.$q$,
   $q$A widower with two sons in school, and a private arrangement with a fish supplier that pays for their fees. He has never told the museum about it.$q$,
   '[]'::jsonb,
   $q$On shift all night; his log has a twenty-two minute gap he cannot explain on paper.$q$,
   $q$في نوبته طوال الليل؛ وفي سجله فجوة اثنتان وعشرون دقيقة لا يستطيع تفسيرها على الورق.$q$,
   $q$None that fits the chart. The audit would not touch him, and he cannot read the old German on the map labels.$q$,
   $q$لا دافع يتصل بالخريطة. الجرد لا يمسّه، وهو لا يقرأ الألمانية القديمة على عناوين الخريطة.$q$),

  ('5c0a0000-0000-4000-8000-000000000903', '5c0a0000-0000-4000-8000-000000000002',
   'Dr. Hoda Selim', 'د. هدى سليم',
   'media/detective/the-cartographers-last-line/suspects/hoda.webp',
   $q$Assistant curator, two years from retirement and one signature away from the directorship the curator kept blocking.$q$,
   $q$أمينة المتحف المساعدة، على بعد عامين من التقاعد وتوقيع واحد من المنصب الذي ظل أمين المتحف يعطّله.$q$,
   $q$Owns the catalogue and the loan paperwork; every object that leaves legally passes her desk.$q$,
   $q$تملك الفهرس وأوراق الإعارة؛ كل قطعة تخرج قانونيًا تمر على مكتبها.$q$,
   $q$A historian by training, not a conservator. She noticed on Tuesday that the chart's coastline did not match the 1861 survey and wrote it into her monthly report — the report the curator had not yet read.$q$,
   '[]'::jsonb,
   $q$At the ministry reception until 23:00, with forty witnesses and a photographed arrival.$q$,
   $q$في حفل الوزارة حتى 23:00، أمام أربعين شاهدًا ووصول موثّق بالصور.$q$,
   $q$The directorship. But an audit that exposed a forgery would have damaged the curator who blocked her, not helped him.$q$,
   $q$المنصب. لكن جردًا يكشف تزويرًا كان سيضرّ بالأمين الذي عطّلها، لا أن ينفعه.$q$)
on conflict (id) do nothing;

insert into public.detective_statements
  (id, suspect_id, statement, statement_ar, truth_status, conflicting_evidence, admin_explanation, admin_explanation_ar)
values
  ('5c0a0000-0000-4000-8000-000000000911', '5c0a0000-0000-4000-8000-000000000901',
   $q$I clocked out at half past eight. The lab was dark when I left and the lamp was cold.$q$,
   $q$بصمت خروجي في الثامنة والنصف. كان المعمل مظلمًا حين غادرت والمصباح باردًا.$q$,
   'FALSE', array['5c0a0000-0000-4000-8000-000000000201']::uuid[],
   $q$The lamp timer runs 21:12 to 21:50 and the head was still warm when the room was sealed.$q$,
   $q$مؤقّت المصباح يعمل من 21:12 إلى 21:50، ورأس المصباح كان دافئًا حين أُغلق المكان.$q$),
  ('5c0a0000-0000-4000-8000-000000000912', '5c0a0000-0000-4000-8000-000000000901',
   $q$I have never shipped anything from this museum. Ask the couriers; they know my name.$q$,
   $q$لم أُرسل شيئًا من هذا المتحف قط. اسأل المندوبين؛ يعرفون اسمي.$q$,
   'FALSE', array['5c0a0000-0000-4000-8000-000000000202','5c0a0000-0000-4000-8000-000000000304']::uuid[],
   $q$The tube carries her pencilled initials, and the manifest's struck-out line records a courier pickup at 22:10 to Athens.$q$,
   $q$على الأنبوب حرفاها بالقلم الرصاص، وسطر البيان المشطوب يسجّل استلام مندوب في 22:10 إلى أثينا.$q$),
  ('5c0a0000-0000-4000-8000-000000000913', '5c0a0000-0000-4000-8000-000000000902',
   $q$I did my rounds at nine and again at ten. Nothing was open and nobody was in the map room.$q$,
   $q$قمت بجولتي في التاسعة ثم في العاشرة. لم يكن شيء مفتوحًا ولم يكن أحد في غرفة الخرائط.$q$,
   'FALSE', array['5c0a0000-0000-4000-8000-000000000301']::uuid[],
   $q$The service door was open on its latch, and the fish crates prove a delivery came through it after closing.$q$,
   $q$باب الخدمة كان مفتوحًا على مزلاجه، وأقفاص السمك تثبت أن توصيلًا مرّ منه بعد الإغلاق.$q$),
  ('5c0a0000-0000-4000-8000-000000000914', '5c0a0000-0000-4000-8000-000000000902',
   $q$I never let anyone in through the dock. The door is alarmed.$q$,
   $q$لم أُدخل أحدًا من الرصيف قط. الباب موصول بإنذار.$q$,
   'FALSE', array['5c0a0000-0000-4000-8000-000000000302']::uuid[],
   $q$The alarm is on the public side. The service latch is not alarmed, and the supplier's name is chalked on the crates.$q$,
   $q$الإنذار على الجهة العامة. مزلاج الخدمة بلا إنذار، واسم المورّد مكتوب بالطباشير على الأقفاص.$q$),
  ('5c0a0000-0000-4000-8000-000000000915', '5c0a0000-0000-4000-8000-000000000903',
   $q$I noticed on Tuesday that the coastline did not match the 1861 survey, and I wrote it in my monthly report.$q$,
   $q$لاحظت يوم الثلاثاء أن الخط الساحلي لا يطابق مسح 1861، وكتبت ذلك في تقريري الشهري.$q$,
   'TRUE', '{}'::uuid[],
   $q$Her report is dated Tuesday and sits unread on the curator's desk; the discrepancy she described is the one the laboratory later proved.$q$,
   $q$تقريرها مؤرخ الثلاثاء وموجود غير مقروء على مكتب الأمين؛ والاختلاف الذي وصفته هو ما أثبته المعمل لاحقًا.$q$),
  ('5c0a0000-0000-4000-8000-000000000916', '5c0a0000-0000-4000-8000-000000000903',
   $q$I keep a copy of the catalogue card because I was documenting the discrepancy, not because I was selling anything.$q$,
   $q$أحتفظ بنسخة من بطاقة الفهرس لأنني أوثّق الاختلاف، لا لأنني أبيع شيئًا.$q$,
   'TRUE', '{}'::uuid[],
   $q$The copy is a carbon of the museum's own card, filed with her report; no private address appears on it.$q$,
   $q$النسخة كربونية من بطاقة المتحف نفسها، محفوظة مع تقريرها؛ ولا يظهر عليها أي عنوان خاص.$q$)
on conflict (id) do nothing;

-- ---------------------------------------------------------------------------
-- Timeline
-- ---------------------------------------------------------------------------
insert into public.detective_timeline_events
  (id, version_id, event_key, label, label_ar, window_key, position, reveal_evidence)
values
  ('5c0a0000-0000-4000-8000-000000001201', '5c0a0000-0000-4000-8000-000000000002', 'shift_start',
   $q$19:00 — the night guard starts his shift.$q$, $q$19:00 — يبدأ الحارس الليلي نوبته.$q$, 'evening', 1, null),
  ('5c0a0000-0000-4000-8000-000000001202', '5c0a0000-0000-4000-8000-000000000002', 'lab_clockout',
   $q$20:30 — the lab log records the conservator leaving.$q$, $q$20:30 — سجل المعمل يسجّل مغادرة أمينة الترميم.$q$, 'evening', 2,
   '5c0a0000-0000-4000-8000-000000000204'),
  ('5c0a0000-0000-4000-8000-000000001203', '5c0a0000-0000-4000-8000-000000000002', 'lamp_on',
   $q$21:12 — the ultraviolet lamp timer starts.$q$, $q$21:12 — يبدأ مؤقّت مصباح الأشعة.$q$, 'night', 3,
   '5c0a0000-0000-4000-8000-000000000201'),
  ('5c0a0000-0000-4000-8000-000000001204', '5c0a0000-0000-4000-8000-000000000002', 'humidity_override',
   $q$21:40 — the dehumidifier is switched off from inside the map room.$q$, $q$21:40 — يُوقف مزيل الرطوبة من داخل غرفة الخرائط.$q$, 'night', 4,
   '5c0a0000-0000-4000-8000-000000000103'),
  ('5c0a0000-0000-4000-8000-000000001205', '5c0a0000-0000-4000-8000-000000000002', 'lamp_off',
   $q$21:50 — the lamp stops and the loading dock door is opened.$q$, $q$21:50 — يتوقف المصباح ويُفتح باب رصيف التحميل.$q$, 'night', 5,
   '5c0a0000-0000-4000-8000-000000000301'),
  ('5c0a0000-0000-4000-8000-000000001206', '5c0a0000-0000-4000-8000-000000000002', 'tube_collected',
   $q$22:10 — a courier collects a rigid tube for Athens.$q$, $q$22:10 — يستلم مندوب أنبوبًا صلبًا إلى أثينا.$q$, 'night', 6,
   '5c0a0000-0000-4000-8000-000000000304'),
  ('5c0a0000-0000-4000-8000-000000001207', '5c0a0000-0000-4000-8000-000000000002', 'body_found',
   $q$07:10 — the curator is found in the map room.$q$, $q$07:10 — يُعثر على أمين المتحف في غرفة الخرائط.$q$, 'morning', 7, null)
on conflict (id) do nothing;

-- ---------------------------------------------------------------------------
-- Hints (one per stage, escalating)
-- ---------------------------------------------------------------------------
insert into public.detective_hints
  (id, version_id, stage_id, hint_text, hint_text_ar, unlock_rule, penalty, position, level)
values
  ('5c0a0000-0000-4000-8000-000000001101', '5c0a0000-0000-4000-8000-000000000002',
   '5c0a0000-0000-4000-8000-000000000011',
   $q$Look at the frame before the table: the way the holders bent tells you the chart came out from the front.$q$,
   $q$انظر إلى الإطار قبل الطاولة: طريقة انثناء المثبتات تقول إن الخريطة خرجت من الأمام.$q$,
   '{}'::jsonb, -2, 1, 2),
  ('5c0a0000-0000-4000-8000-000000001102', '5c0a0000-0000-4000-8000-000000000002',
   '5c0a0000-0000-4000-8000-000000000012',
   $q$Two clocks in one room: one is mechanical, one is written by hand. Ask which one cannot lie.$q$,
   $q$ساعتان في غرفة واحدة: إحداهما ميكانيكية والأخرى مكتوبة بخط اليد. اسأل أيّهما لا يستطيع الكذب.$q$,
   '{}'::jsonb, -3, 2, 2),
  ('5c0a0000-0000-4000-8000-000000001103', '5c0a0000-0000-4000-8000-000000000002',
   '5c0a0000-0000-4000-8000-000000000013',
   $q$A gap in a log is not a confession. Follow the feet: only one set leaves the dock towards the lab.$q$,
   $q$الفجوة في السجل ليست اعترافًا. اتبع الأقدام: مجموعة واحدة فقط تغادر الرصيف نحو المعمل.$q$,
   '{}'::jsonb, -3, 3, 3),
  ('5c0a0000-0000-4000-8000-000000001104', '5c0a0000-0000-4000-8000-000000000002',
   '5c0a0000-0000-4000-8000-000000000014',
   $q$The decisive chain never mentions the guard: a clock, a pigment, an address and a direction.$q$,
   $q$السلسلة الحاسمة لا تذكر الحارس: ساعة، وصبغة، وعنوان، واتجاه.$q$,
   '{}'::jsonb, -3, 4, 3)
on conflict (id) do nothing;

-- ---------------------------------------------------------------------------
-- Solution
-- ---------------------------------------------------------------------------
insert into public.detective_solutions
  (id, version_id, public_reveal, public_reveal_ar, solution_key, alternative_hypotheses,
   educational_explanation, educational_explanation_ar)
values
  ('5c0a0000-0000-4000-8000-000000001301', '5c0a0000-0000-4000-8000-000000000002',
   $q$Nadia Fahmy, the museum's paper conservator, took the 1861 chart and killed Kamal Roshdy. She had already prepared a copy with modern pigments from her own lab stock. She came back at 21:12, switched the ultraviolet lamp on to age the copy's surface, and switched the map room's dehumidifier off so the damp would cockle the new paper. Roshdy returned at 21:40 to answer the humidity alarm, found her at the frame, and she struck him with the chart dividers. She stopped the lamp at 21:50, carried the original out through the loading dock — where the guard's fish delivery kept the service door open — and dispatched it to Athens at 22:10. The guard's missing twenty-two minutes are a bribe, not a murder. The logbook was written in one sitting and back-dated; the lamp's timer and the modern green in the forgery are what cannot be back-dated.$q$,
   $q$نادية فهمي، أمينة ترميم الورق في المتحف، أخذت خريطة 1861 وقتلت كمال رشدي. كانت قد أعدّت نسخة مسبقًا بأصباغ حديثة من مخزون معملها. عادت في 21:12، وأشعلت مصباح الأشعة فوق البنفسجية لتعتيق سطح النسخة، وأوقفت مزيل رطوبة غرفة الخرائط ليُموّج الورق الجديد. عاد رشدي في 21:40 استجابةً لإنذار الرطوبة، فوجدها عند الإطار، فضربته بالفرجار. أوقفت المصباح في 21:50، وحملت الأصل عبر رصيف التحميل — حيث أبقى توصيل السمك باب الخدمة مفتوحًا — وأرسلته إلى أثينا في 22:10. فجوة الحارس الاثنتان والعشرون دقيقة رشوة، لا جريمة قتل. سجل المعمل كُتب في جلسة واحدة وبتاريخ سابق؛ أما مؤقّت المصباح والأخضر الحديث في النسخة المزوّرة فلا يمكن تأريخهما إلى الوراء.$q$,
   $j${"culprit":"5c0a0000-0000-4000-8000-000000000901","final_question":"5c0a0000-0000-4000-8000-000000001010","key_evidence":["5c0a0000-0000-4000-8000-000000000201","5c0a0000-0000-4000-8000-000000000203","5c0a0000-0000-4000-8000-000000000202","5c0a0000-0000-4000-8000-000000000303"]}$j$::jsonb,
   $j$[{"en":"The night guard killed the curator and used his missing minutes to move the chart.","ar":"الحارس الليلي قتل أمين المتحف واستغل دقائقه المفقودة لنقل الخريطة.","why_wrong_en":"The gap is a fish delivery paid under the table; the crates and the chalked supplier name explain it, and nothing in the dock places him in the map room.","why_wrong_ar":"الفجوة توصيل سمك مدفوع تحت الطاولة؛ الأقفاص واسم المورّد بالطباشير يفسّرانها، ولا شيء في الرصيف يضعه في غرفة الخرائط."},{"en":"Dr. Hoda Selim arranged the forgery to embarrass the curator and take his post.","ar":"د. هدى سليم دبّرت التزوير لإحراج الأمين وأخذ منصبه.","why_wrong_en":"She reported the discrepancy before the body was found and was at the ministry reception with forty witnesses; an exposed forgery would have damaged the man she needed discredited, not helped her.","why_wrong_ar":"أبلغت عن الاختلاف قبل العثور على الجثة، وكانت في حفل الوزارة أمام أربعين شاهدًا؛ وتزوير مكشوف كان سيضرّ بالرجل الذي أرادت إحراجه لا أن ينفعها."}]$j$::jsonb,
   $q$Two lessons. First, the age of a document is a laboratory question — pigments, fibre, ink — not something the eye can settle. Second, an alibi must be tested against an independent clock; here the lamp timer contradicted the log its own author had written.$q$,
   $q$درسان. الأول: عمر المستند سؤال معملي — أصباغ وألياف وحبر — لا يحسمه النظر. والثاني: حجة أي شخص تُختبر على ساعة مستقلة؛ وهنا كذّب مؤقّت المصباح السجل الذي كتبه صاحبه.$q$)
on conflict (id) do nothing;

-- ---------------------------------------------------------------------------
-- Confrontations: presenting the right evidence to the right person
-- ---------------------------------------------------------------------------
insert into public.detective_confrontations
  (id, version_id, suspect_id, evidence_id, response, response_ar, reveals_contradiction, points)
values
  ('5c0a0000-0000-4000-8000-000000001401', '5c0a0000-0000-4000-8000-000000000002',
   '5c0a0000-0000-4000-8000-000000000901', '5c0a0000-0000-4000-8000-000000000201',
   $q$The timer must be wrong. I left at half past eight — it is written in the book.$q$,
   $q$المؤقّت لا بد أن يكون خاطئًا. غادرت في الثامنة والنصف — هذا مكتوب في الدفتر.$q$, true, 15),
  ('5c0a0000-0000-4000-8000-000000001402', '5c0a0000-0000-4000-8000-000000000002',
   '5c0a0000-0000-4000-8000-000000000901', '5c0a0000-0000-4000-8000-000000000202',
   $q$N.F. could be anyone in this building. Half the staff writes their initials in pencil.$q$,
   $q$ن.ف. قد يكون أي أحد في هذا المبنى. نصف العاملين يكتبون أحرفهم بالقلم الرصاص.$q$, true, 15),
  ('5c0a0000-0000-4000-8000-000000001403', '5c0a0000-0000-4000-8000-000000000002',
   '5c0a0000-0000-4000-8000-000000000901', '5c0a0000-0000-4000-8000-000000000203',
   $q$Modern pigment is what study copies are made with. That is not a crime, it is inventory.$q$,
   $q$الصبغة الحديثة هي مادة النسخ الدراسية. هذا ليس جريمة، بل جرد.$q$, true, 10),
  ('5c0a0000-0000-4000-8000-000000001404', '5c0a0000-0000-4000-8000-000000000002',
   '5c0a0000-0000-4000-8000-000000000902', '5c0a0000-0000-4000-8000-000000000301',
   $q$That door sticks. It was probably open when I locked up and I did not notice.$q$,
   $q$هذا الباب يعلق. غالبًا كان مفتوحًا حين أغلقت ولم أنتبه.$q$, true, 10),
  ('5c0a0000-0000-4000-8000-000000001405', '5c0a0000-0000-4000-8000-000000000002',
   '5c0a0000-0000-4000-8000-000000000902', '5c0a0000-0000-4000-8000-000000000302',
   $q$The supplier drops after hours. I let him in. That is my job, not stealing.$q$,
   $q$المورّد يمرّ بعد الإغلاق. أنا أُدخله. هذا عملي لا سرقة.$q$, false, 5),
  ('5c0a0000-0000-4000-8000-000000001406', '5c0a0000-0000-4000-8000-000000000002',
   '5c0a0000-0000-4000-8000-000000000902', '5c0a0000-0000-4000-8000-000000000303',
   $q$My boots are wide. So are half the boots in Alexandria.$q$,
   $q$حذائي عريض. ونصف أحذية الإسكندرية عريضة.$q$, false, 5),
  ('5c0a0000-0000-4000-8000-000000001407', '5c0a0000-0000-4000-8000-000000000002',
   '5c0a0000-0000-4000-8000-000000000903', '5c0a0000-0000-4000-8000-000000000202',
   $q$A private sale would need my signature and a loan form. My name is not on that label.$q$,
   $q$أي بيع خاص يحتاج توقيعي ونموذج إعارة. اسمي ليس على ذلك الملصق.$q$, false, 10),
  ('5c0a0000-0000-4000-8000-000000001408', '5c0a0000-0000-4000-8000-000000000002',
   '5c0a0000-0000-4000-8000-000000000903', '5c0a0000-0000-4000-8000-000000000204',
   $q$I signed my own page at seven. The conservator signs her own. We do not write in each other's books.$q$,
   $q$وقّعت صفحتي في السابعة. وأمينة الترميم توقّع صفحتها. لا نكتب في دفاتر بعضنا.$q$, false, 5),
  ('5c0a0000-0000-4000-8000-000000001409', '5c0a0000-0000-4000-8000-000000000002',
   '5c0a0000-0000-4000-8000-000000000903', '5c0a0000-0000-4000-8000-000000000102',
   $q$I reported the frame empty at ten past seven, before anyone had touched it. Ask the officer who took the note.$q$,
   $q$أبلغت أن الإطار فارغ في السابعة وعشر دقائق، قبل أن يلمسه أحد. اسأل الضابط الذي دوّن الإفادة.$q$, false, 5)
on conflict (id) do nothing;

commit;
