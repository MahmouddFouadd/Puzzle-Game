-- 0049_detective_interrogations.sql
-- Fills the interrogation layer for every case that had no evidence-based challenges.
--
-- `detective_confrontations` is the table the session uses when the player presents a
-- piece of evidence to a suspect (RPC detective_confront). Only room-307 had rows
-- before this migration. Each row is: which evidence, which suspect, what the suspect
-- answers, and whether the answer exposes a contradiction.
--
-- Every insert is guarded with NOT EXISTS on (version_id, suspect_id, evidence_id), so
-- re-running this migration is a no-op and no existing row is touched.
--
-- Also adds the missing suspect statements for The Locked Room (it had none) and the
-- four timeline events for File No. 09 (its resolution screen had no timeline).
--
-- Rollback: detective_backup.snapshot_0046_detective_confrontations / _statements /
-- _timeline_events.

begin;

-- ---------------------------------------------------------------------------
-- 1. Confrontations, one row per (suspect, evidence) the case actually turns on
-- ---------------------------------------------------------------------------
insert into public.detective_confrontations
  (version_id, suspect_id, evidence_id, response, response_ar, reveals_contradiction, points)
select v.version_id::uuid, v.suspect::uuid, v.evidence::uuid, v.resp, v.resp_ar, v.contra, v.pts
from (values
  -- ------------------------------------------------ The Last Train Compartment
  ('6894fe69-13e5-4016-b160-74ce6ad4376e', '62030000-0000-0000-0000-000000000003', 'a2ba2df3-e547-4113-ad95-2bcf2a913cbe',
   'Punch marks only record that a ticket was checked, not who was sitting where.', 'علامات الختم تسجل فحص التذكرة فقط، لا من كان جالسًا وأين.', false, 5),
  ('6894fe69-13e5-4016-b160-74ce6ad4376e', '62030000-0000-0000-0000-000000000003', 'a5477f28-b67a-4865-8fb0-94ccd590b6eb',
   'The list has my name on it because I bought a ticket. That is all it proves.', 'اسمي في القائمة لأنني اشتريت تذكرة. هذا كل ما تثبته.', false, 5),
  ('6894fe69-13e5-4016-b160-74ce6ad4376e', '62030000-0000-0000-0000-000000000003', '5b96ace1-48c3-4549-b6ca-6fcfdea98ffc',
   'One deleted message out of a whole night. The victim deleted messages too.', 'رسالة واحدة محذوفة من ليلة كاملة. الضحية أيضًا حذف رسائل.', true, 15),
  ('6894fe69-13e5-4016-b160-74ce6ad4376e', '62030000-0000-0000-0000-000000000002', '9dc432a0-1148-43d9-81c1-20d802040bd9',
   'The camera shows a corridor, not a person. Shadows move in a moving train.', 'الكاميرا تُظهر ممرًا لا شخصًا. الظلال تتحرك في قطار يسير.', false, 5),
  ('6894fe69-13e5-4016-b160-74ce6ad4376e', '62030000-0000-0000-0000-000000000002', 'e0bf0dd3-743f-463d-9715-f5584ea59571',
   'A thread on a latch could come from any uniform on this train.', 'خيط على المزلاج قد يأتي من أي زي في هذا القطار.', false, 5),
  ('6894fe69-13e5-4016-b160-74ce6ad4376e', '62030000-0000-0000-0000-000000000002', 'e97eaba8-f92c-496a-90f2-670304c252aa',
   'I bag evidence; I do not put knives in bags.', 'أنا أحفظ الأدلة؛ لا أضع سكاكين في أكياس.', true, 15),
  ('6894fe69-13e5-4016-b160-74ce6ad4376e', '62030000-0000-0000-0000-000000000001', '95b32982-da0d-4f7b-842e-a2c4d072f91c',
   'I saw the blood when I stood up. I did not touch it.', 'رأيت الدم عندما وقفت. لم ألمسه.', false, 5),
  ('6894fe69-13e5-4016-b160-74ce6ad4376e', '62030000-0000-0000-0000-000000000001', '52bf6e98-11e7-480f-8334-2ec00a933cfc',
   'The window was wet all night. Everyone in the carriage could see that.', 'النافذة كانت مبللة طوال الليل. كل من في العربة كان يرى ذلك.', false, 5),
  ('6894fe69-13e5-4016-b160-74ce6ad4376e', '62030000-0000-0000-0000-000000000001', '2f448f00-839b-4b6c-a302-8e49bc9981b5',
   'My ticket is torn because I keep it in my coat. Ask the attendant.', 'تذكرتي ممزقة لأنني أحفظها في معطفي. اسأل المراقب.', false, 5),

  -- ---------------------------------------------------------- The Sealed Manor
  ('73000000-0000-0000-0000-000000000002', '73003000-0000-0000-0000-000000000002', '73004000-0000-0000-0000-000000000006',
   'That seal is the office copy. I have dozens of impressions in the practice.', 'هذا الختم نسخة المكتب. لدي عشرات الطبعات في المكتب.', true, 15),
  ('73000000-0000-0000-0000-000000000002', '73003000-0000-0000-0000-000000000002', '73004000-0000-0000-0000-000000000007',
   'A size ten boot is half the county. Mine were by the door all evening.', 'حذاء مقاس عشرة يلبسه نصف المقاطعة. حذائي كان عند الباب طوال المساء.', true, 15),
  ('73000000-0000-0000-0000-000000000002', '73003000-0000-0000-0000-000000000002', '73004000-0000-0000-0000-000000000004',
   'I know what a bookcase is. That does not mean I opened a passage.', 'أعرف ما هو رف الكتب. هذا لا يعني أنني فتحت ممرًا.', false, 10),
  ('73000000-0000-0000-0000-000000000002', '73003000-0000-0000-0000-000000000001', '73004000-0000-0000-0000-000000000003',
   'The fire was lit at six and out by nine. I told the constable that.', 'أُوقدت النار في السادسة وانطفأت في التاسعة. قلت ذلك للشرطي.', false, 5),
  ('73000000-0000-0000-0000-000000000002', '73003000-0000-0000-0000-000000000001', '73004000-0000-0000-0000-000000000008',
   'My husband clock ran four minutes fast. It always did. It proves nothing.', 'ساعة زوجي كانت متقدمة أربع دقائق. كانت هكذا دائمًا. لا تثبت شيئًا.', false, 10),
  ('73000000-0000-0000-0000-000000000002', '73003000-0000-0000-0000-000000000001', '73004000-0000-0000-0000-000000000001',
   'The door was bolted when I reached it. I did not bolt it.', 'كان الباب مُوصدًا عندما وصلت إليه. لم أوصده أنا.', false, 5),
  ('73000000-0000-0000-0000-000000000002', '73003000-0000-0000-0000-000000000003', '73004000-0000-0000-0000-000000000009',
   'Every key in that ledger went back to its hook. I check them myself.', 'كل مفتاح في الدفتر عاد إلى خطافه. أنا أراجعها بنفسي.', true, 15),
  ('73000000-0000-0000-0000-000000000002', '73003000-0000-0000-0000-000000000003', '73004000-0000-0000-0000-000000000005',
   'Dust in this house is dust. It has been here longer than any of us.', 'الغبار في هذا البيت غبار. موجود هنا قبلنا جميعًا.', false, 5),
  ('73000000-0000-0000-0000-000000000002', '73003000-0000-0000-0000-000000000003', '73004000-0000-0000-0000-000000000002',
   'The master plays chess alone. The piece would be under a chair, not a bookshelf.', 'السيد يلعب الشطرنج وحده. القطعة تكون تحت كرسي لا تحت رف.', false, 5),

  -- ------------------------------------------------------- The Vanished Telegram
  ('74000000-0000-0000-0000-000000000002', '74003000-0000-0000-0000-000000000001', '74004000-0000-0000-0000-000000000008',
   'That seal was in an office drawer, open to any clerk.', 'ذلك الختم كان في درج مكتب مفتوح لأي كاتب.', true, 15),
  ('74000000-0000-0000-0000-000000000002', '74003000-0000-0000-0000-000000000001', '74004000-0000-0000-0000-000000000003',
   'I was in cabinet, not in an archive. Tell me how my key was used.', 'كنت في مجلس الوزراء لا في الأرشيف. أخبرني كيف استُخدم مفتاحي.', true, 15),
  ('74000000-0000-0000-0000-000000000002', '74003000-0000-0000-0000-000000000001', '74004000-0000-0000-0000-000000000009',
   'The schedule is public. Wanting a delay is politics, not theft.', 'الجدول علني. الرغبة في التأجيل سياسة لا سرقة.', false, 10),
  ('74000000-0000-0000-0000-000000000002', '74003000-0000-0000-0000-000000000002', '74004000-0000-0000-0000-000000000001',
   'The stamp time is the time I stamped it. That is my job.', 'وقت الختم هو وقت ختمي له. هذا عملي.', true, 15),
  ('74000000-0000-0000-0000-000000000002', '74003000-0000-0000-0000-000000000002', '74004000-0000-0000-0000-000000000002',
   'A carbon copy is a copy. It does not say who carried the original.', 'النسخة الكربونية نسخة. لا تقول من حمل الأصل.', false, 5),
  ('74000000-0000-0000-0000-000000000002', '74003000-0000-0000-0000-000000000002', '74004000-0000-0000-0000-000000000003',
   'I sign the register because it is my desk. Nobody signs to steal.', 'أوقّع في السجل لأنه مكتبي. لا أحد يوقّع ليسرق.', false, 10),
  ('74000000-0000-0000-0000-000000000002', '74003000-0000-0000-0000-000000000003', '74004000-0000-0000-0000-000000000004',
   'My case never left the platform office. Any porter carries a case.', 'حقيبتي لم تترك مكتب الرصيف. أي عامل يحمل حقيبة.', true, 15),
  ('74000000-0000-0000-0000-000000000002', '74003000-0000-0000-0000-000000000003', '74004000-0000-0000-0000-000000000005',
   'I buy a platform ticket to board trains. That is what it is for.', 'أشتري تذكرة رصيف لأصعد القطارات. هذا الغرض منها.', false, 5),
  ('74000000-0000-0000-0000-000000000002', '74003000-0000-0000-0000-000000000003', '74004000-0000-0000-0000-000000000006',
   'A cut wire is a maintenance fault. The line fails twice a month.', 'سلك مقطوع عطل صيانة. الخط ينقطع مرتين شهريًا.', false, 10),

  -- --------------------------------------------------------------- The Locked Room
  ('4519522c-eaee-4a0c-b3cf-59a47fb7bf09', '61030000-0000-0000-0000-000000000003', 'f3997f5d-3dfe-4ebe-9635-9be6d5b172cf',
   'I catalogued the plans. Cataloguing is not walking through a wall.', 'فهرست المخططات. الفهرسة ليست سيرًا عبر جدار.', true, 15),
  ('4519522c-eaee-4a0c-b3cf-59a47fb7bf09', '61030000-0000-0000-0000-000000000003', 'cd2eff67-3334-4aa0-ad49-ea8ea2805817',
   'The shelf has been out of line since the renovation. Ask anyone.', 'الرف خارج الخط منذ الترميم. اسأل أي أحد.', false, 10),
  ('4519522c-eaee-4a0c-b3cf-59a47fb7bf09', '61030000-0000-0000-0000-000000000003', 'd982039e-78ea-49c2-b386-a56bac3a9b23',
   'I have the east-wing keys, not the library key.', 'أملك مفاتيح الجناح الشرقي لا مفتاح المكتبة.', false, 10),
  ('4519522c-eaee-4a0c-b3cf-59a47fb7bf09', '61030000-0000-0000-0000-000000000001', 'aded646e-6486-40fd-bc4e-87bf0ac16234',
   'I reported the door bolted. Why would I report my own crime?', 'أنا أبلغت أن الباب مُوصد. لماذا أبلغ عن جريمتي؟', false, 5),
  ('4519522c-eaee-4a0c-b3cf-59a47fb7bf09', '61030000-0000-0000-0000-000000000001', 'd982039e-78ea-49c2-b386-a56bac3a9b23',
   'The hook was empty when I looked. I said so at once.', 'كان الخطاف فارغًا عندما نظرت. قلت ذلك فورًا.', true, 15),
  ('4519522c-eaee-4a0c-b3cf-59a47fb7bf09', '61030000-0000-0000-0000-000000000001', 'dc93aea7-143d-4a5d-9d09-b66ef493784e',
   'That clock has been wrong for years. I do not set my night by it.', 'تلك الساعة خاطئة منذ سنوات. لا أضبط ليلتي عليها.', false, 10),
  ('4519522c-eaee-4a0c-b3cf-59a47fb7bf09', '61030000-0000-0000-0000-000000000002', '92736eca-c465-4eec-92c8-161ff405245a',
   'I repair panels, not window latches. That break is older than me.', 'أصلح لوحات لا مزاليج نوافذ. ذلك الكسر أقدم مني.', false, 5),
  ('4519522c-eaee-4a0c-b3cf-59a47fb7bf09', '61030000-0000-0000-0000-000000000002', '8ff5d2ef-5220-4a32-9224-84a532fb5d9c',
   'Dust on a sill in an old house. You could write a book about it.', 'غبار على حافة في بيت قديم. يمكنك تأليف كتاب عنه.', false, 5),
  ('4519522c-eaee-4a0c-b3cf-59a47fb7bf09', '61030000-0000-0000-0000-000000000002', 'c996b74a-f371-4811-9a0d-e2957225a05b',
   'I carried a tool bag through that door. Boots scuff thresholds.', 'حملت حقيبة أدوات من ذلك الباب. الأحذية تترك أثرًا على العتبات.', false, 10),

  -- ------------------------------------------------------------- Room 307 (v2)
  ('96e7800e-315f-4646-b2e6-c5d4b8061ea7', '30720000-0000-0000-0000-000000000001', '39244ca4-d7be-5915-8ddc-0daf1f29d2e3',
   'I was home. A card reading in a room does not put me in it.', 'كنت في البيت. قراءة كارت في غرفة لا تضعني فيها.', true, 15),
  ('96e7800e-315f-4646-b2e6-c5d4b8061ea7', '30720000-0000-0000-0000-000000000001', '6af232c1-17bb-5524-89b3-4b9c2aff2390',
   'Cameras drop out. I have complained about that system for a year.', 'الكاميرات تنقطع. أشتكي من هذا النظام منذ سنة.', true, 15),
  ('96e7800e-315f-4646-b2e6-c5d4b8061ea7', '30720000-0000-0000-0000-000000000001', '66c9f97b-0bfe-5aa2-96cd-2007cd15738e',
   'I encode cards. It is my signature on half the logbook.', 'أنا أبرمج الكروت. توقيعي على نصف دفتر السجل.', true, 15),
  ('96e7800e-315f-4646-b2e6-c5d4b8061ea7', '30720000-0000-0000-0000-000000000002', 'fe4bbb5a-2361-5bff-bc91-35512af118e3',
   'My card broke at ten to eleven. I handed the cart over and clocked out.', 'كارتي انكسر 10:50. سلّمت العربة وبصمت خروج.', false, 10),
  ('96e7800e-315f-4646-b2e6-c5d4b8061ea7', '30720000-0000-0000-0000-000000000002', 'e7e1812d-d1b7-5611-a819-2926b534e3d5',
   'That cart sits in a corridor anyone can reach. I did not put a knife there.', 'تلك العربة في ممر يصل إليه أي أحد. لم أضع سكينًا هناك.', false, 10),
  ('96e7800e-315f-4646-b2e6-c5d4b8061ea7', '30720000-0000-0000-0000-000000000002', '21810777-3f27-59c2-be69-ba6b5b5e413c',
   'A hotel towel in a hotel bin is not evidence of anything.', 'فوطة فندق في سلة فندق ليست دليلًا على شيء.', false, 5),
  ('96e7800e-315f-4646-b2e6-c5d4b8061ea7', '30720000-0000-0000-0000-000000000003', 'd41e6a42-8cf3-5ab7-a297-68bd41e027a8',
   'Adel told me money was missing. He never showed me a paper.', 'عادل قال لي إن هناك فلوسًا ناقصة. لم يرني ورقة.', false, 10),
  ('96e7800e-315f-4646-b2e6-c5d4b8061ea7', '30720000-0000-0000-0000-000000000003', 'c80dee9b-0fb0-50d3-8320-6251baf15ae0',
   'A kitchen knife is the first thing anyone in this hotel can reach.', 'سكين المطبخ أول شيء يصل إليه أي أحد في هذا الفندق.', false, 10),
  ('96e7800e-315f-4646-b2e6-c5d4b8061ea7', '30720000-0000-0000-0000-000000000003', '701f6d4b-9488-574c-ae36-e92f16f210d9',
   'I wear size forty-four and half the city does too.', 'ألبس مقاس 44 ونصف المدينة كذلك.', false, 5),

  -- -------------------------------------------------------------- The Last Painting
  ('f4f6130a-d67b-4684-87f6-d7977cb4a751', 'd4109464-b1d1-56e1-99ab-63342f881d8c', '21bc9cd3-650a-52da-b9d9-03e4c694464c',
   'I left at twenty to nine. The reader must be wrong.', 'غادرت 8:40. لا بد أن القارئ خاطئ.', true, 20),
  ('f4f6130a-d67b-4684-87f6-d7977cb4a751', 'd4109464-b1d1-56e1-99ab-63342f881d8c', '102ae401-501d-59dd-9328-2e7e457d103f',
   'That transfer was being discussed. Discussing is not signing.', 'ذلك النقل كان تحت المناقشة. المناقشة ليست توقيعًا.', true, 15),
  ('f4f6130a-d67b-4684-87f6-d7977cb4a751', 'd4109464-b1d1-56e1-99ab-63342f881d8c', '5bb2b56d-e3ae-593f-bde5-2e83b65e3c67',
   'I did not touch the crate. The seal is a stock seal.', 'لم ألمس الصندوق. الختم من الأختام العادية.', false, 10),
  ('f4f6130a-d67b-4684-87f6-d7977cb4a751', '59b36223-cdc6-5e1e-973c-fb7dddb70e24', '121b9a16-71bf-5345-acbe-0e7c3b9f8a87',
   'Everyone in that studio used the same brushes. Including him.', 'كل من في ذلك المرسم استخدم الفرش نفسها. بمن فيهم هو.', false, 10),
  ('f4f6130a-d67b-4684-87f6-d7977cb4a751', '59b36223-cdc6-5e1e-973c-fb7dddb70e24', 'f12600bb-0296-54c8-9941-f2f02f4aed4a',
   'Turquoise is my colour. That is why my cloth is here.', 'الفيروزي لوني. لهذا قطعت قماشي هنا.', false, 10),
  ('f4f6130a-d67b-4684-87f6-d7977cb4a751', '59b36223-cdc6-5e1e-973c-fb7dddb70e24', 'c6ea7837-5599-5667-b352-f02c87942162',
   'The log has me out at twenty to nine. Read it yourself.', 'السجل يثبت خروجي 8:40. اقرأه بنفسك.', false, 5),
  ('f4f6130a-d67b-4684-87f6-d7977cb4a751', 'fdcd3890-482a-55ea-a486-e3bb2d6ea243', '74585404-29cf-5c59-9d4d-404f6a1a382e',
   'My visit was at half past seven. I bought nothing and took nothing.', 'زيارتي كانت 7:30. لم أشترِ ولم آخذ شيئًا.', false, 5),
  ('f4f6130a-d67b-4684-87f6-d7977cb4a751', 'fdcd3890-482a-55ea-a486-e3bb2d6ea243', '1ba88787-2807-5fb9-b51f-b473c8955dfc',
   'The wall was empty when I saw it. That is why I left without an offer.', 'الجدار كان خاليًا عندما رأيته. لهذا غادرت دون عرض.', false, 10),
  ('f4f6130a-d67b-4684-87f6-d7977cb4a751', 'fdcd3890-482a-55ea-a486-e3bb2d6ea243', 'd4f338b4-ca82-5cdb-870a-7414f970746c',
   'I walk with a stick. That trace is not mine.', 'أمشي بعصا. ذلك الأثر ليس لي.', false, 10),

  -- ---------------------------------------------------------------- File No. 09
  ('08158532-07a6-4a68-a7a7-554e6592a1a6', 'f8641b8b-2c87-4a6c-9d01-27a3095ec99f', '9dfe5239-2443-4b9e-a9d6-16f45692ef05',
   'That workstation is shared. Half the floor can log in there.', 'محطة العمل مشتركة. نصف الطابق يستطيع الدخول منها.', false, 10),
  ('08158532-07a6-4a68-a7a7-554e6592a1a6', 'f8641b8b-2c87-4a6c-9d01-27a3095ec99f', 'd4e97d33-a97d-48bf-8b55-80e863bec623',
   'Two rejected scans and one accepted. Anyone could have held that badge.', 'محاولتان مرفوضتان وواحدة ناجحة. أي أحد كان يمكن أن يحمل تلك البطاقة.', false, 10),
  ('08158532-07a6-4a68-a7a7-554e6592a1a6', 'f8641b8b-2c87-4a6c-9d01-27a3095ec99f', '15afc5d7-3236-4f44-bbf4-b48f6e430cb6',
   'A backup ran before the disk went missing. A backup is not a removal.', 'نسخة احتياطية عملت قبل اختفاء القرص. النسخة ليست إزالة.', true, 15),
  ('08158532-07a6-4a68-a7a7-554e6592a1a6', 'f12f68a1-e85b-4573-ac7d-78bcfb6427c5', '84383f24-cc2f-4134-a9fc-ea6658836e10',
   'The printed report is generic. My name is not on it.', 'التقرير المطبوع عام. اسمي ليس عليه.', false, 10),
  ('08158532-07a6-4a68-a7a7-554e6592a1a6', 'f12f68a1-e85b-4573-ac7d-78bcfb6427c5', 'a160b81f-3cc7-451b-92ba-954142e91c32',
   'A change log records a change. It does not record a person.', 'سجل التغييرات يسجل تغييرًا. لا يسجل شخصًا.', false, 10),
  ('08158532-07a6-4a68-a7a7-554e6592a1a6', 'f12f68a1-e85b-4573-ac7d-78bcfb6427c5', 'a2dcf39e-ae47-4d27-b67b-6772d394f2f6',
   'The rack is in a locked room I do not have a key to.', 'الرف في غرفة مقفلة لا أملك مفتاحها.', false, 10),
  ('08158532-07a6-4a68-a7a7-554e6592a1a6', '091b1176-e982-4c22-864b-5fb7317d65a3', '83fbce76-53a5-41bc-af52-8907f7307eb6',
   'Removable media is used for archiving. That is the point of it.', 'الوسائط القابلة للإزالة تُستخدم للأرشفة. هذا غرضها.', false, 10),
  ('08158532-07a6-4a68-a7a7-554e6592a1a6', '091b1176-e982-4c22-864b-5fb7317d65a3', '8a7cec1d-9c07-4650-843b-bc2ce8d0d3bb',
   'I have keys, not a login. Showing a device is not showing a person.', 'أملك مفاتيح لا حسابًا. عرض جهاز ليس عرض شخص.', false, 10),
  ('08158532-07a6-4a68-a7a7-554e6592a1a6', '091b1176-e982-4c22-864b-5fb7317d65a3', 'a23c20e3-85d6-412c-a3a8-d20db1d28d19',
   'Whose cup is whose after a night shift? Mine was in the archive.', 'من كوب من بعد مناوبة ليلية؟ كوبي كان في الأرشيف.', false, 10),
  ('08158532-07a6-4a68-a7a7-554e6592a1a6', 'a97fa36f-b7b6-4a6d-b80f-1bd39559f139', '15afc5d7-3236-4f44-bbf4-b48f6e430cb6',
   'I reported the discrepancy. Why report a copy I made?', 'أنا أبلغت عن الاختلاف. لماذا أبلغ عن نسخة صنعتها؟', false, 10),
  ('08158532-07a6-4a68-a7a7-554e6592a1a6', 'a97fa36f-b7b6-4a6d-b80f-1bd39559f139', 'a23c20e3-85d6-412c-a3a8-d20db1d28d19',
   'The cup was shared by the whole bench.', 'الكوب كان مشتركًا بين كل الطاولة.', false, 5),
  ('08158532-07a6-4a68-a7a7-554e6592a1a6', 'a97fa36f-b7b6-4a6d-b80f-1bd39559f139', '84383f24-cc2f-4134-a9fc-ea6658836e10',
   'I printed the generic report. I did not edit it.', 'طبعته أنا التقرير العام. لم أعدّله.', false, 10),

  -- ------------------------------------------------------ The Blue Moonflower Seed
  ('f1f57913-2d9f-5ada-9cb8-1326514fc97a', '2e05d4bf-57c0-5e5d-96b3-ea07286b6436', 'c71ebf4a-73ab-5d9a-9e8c-9556bf80fb44',
   'I signed the transfer at 3:10 because the humidity passed 80 per cent.', 'وقّعت مذكرة النقل 3:10 لأن الرطوبة تجاوزت 80 بالمئة.', false, 10),
  ('f1f57913-2d9f-5ada-9cb8-1326514fc97a', '2e05d4bf-57c0-5e5d-96b3-ea07286b6436', '6f024c76-7e18-52b4-a743-f710dd318e12',
   'The cabinet log is my handwriting. It records the packet going in.', 'دفتر الخزانة بخطي. يسجل دخول الحافظة.', false, 5),
  ('f1f57913-2d9f-5ada-9cb8-1326514fc97a', '2e05d4bf-57c0-5e5d-96b3-ea07286b6436', '4bb8d075-ca1e-5fd8-a649-1df751261c58',
   'Eighty-six per cent is above the care limit. Look at the log.', '٨٦ بالمئة أعلى من حد العناية. انظر إلى السجل.', false, 5),
  ('f1f57913-2d9f-5ada-9cb8-1326514fc97a', 'c55fb4cd-564a-5ecd-b5d8-93b706ca545c', '6882f652-c0a1-5201-9825-a2631f8c1389',
   'The card is old. I should have updated it; I said so.', 'البطاقة قديمة. كان يجب أن أحدّثها؛ قلت ذلك.', false, 10),
  ('f1f57913-2d9f-5ada-9cb8-1326514fc97a', 'c55fb4cd-564a-5ecd-b5d8-93b706ca545c', 'f263d153-3fee-5b8c-b1d6-0cc5ca59f17b',
   'The packet is in cabinet B. I wrote the location, I did not move it.', 'الحافظة في الخزانة B. كتبت الموقع، لم أنقلها.', false, 10),
  ('f1f57913-2d9f-5ada-9cb8-1326514fc97a', 'c55fb4cd-564a-5ecd-b5d8-93b706ca545c', '78b099f1-b7c0-5248-951d-cfcca617c397',
   'The tag came off during the showcase setup. It happens every year.', 'وسم الزهرة سقط أثناء تجهيز العرض. يحدث كل سنة.', false, 5),
  ('f1f57913-2d9f-5ada-9cb8-1326514fc97a', '22ca7713-0f97-52d3-90b9-215c4dae2969', '6c281158-0402-5afb-bc49-24188314740f',
   'The cradle was empty when I checked at 3:30 and I reported it at once.', 'كان المهد فارغًا عندما فحصته 3:30 وأبلغت فورًا.', false, 5),
  ('f1f57913-2d9f-5ada-9cb8-1326514fc97a', '22ca7713-0f97-52d3-90b9-215c4dae2969', 'c9c9f22a-3faf-532d-9ba2-749ddf46953d',
   'I noticed the shelf was damp. I did not know why.', 'لاحظت أن الرف رطب. لم أكن أعرف السبب.', false, 5),
  ('f1f57913-2d9f-5ada-9cb8-1326514fc97a', '22ca7713-0f97-52d3-90b9-215c4dae2969', '3e41adf7-4737-5671-89d4-4ef68ded21ee',
   'I never opened the cabinet. The seal was on when I looked.', 'لم أفتح الخزانة. كان الختم موجودًا عندما نظرت.', false, 5),

  -- ------------------------------------------------------------ The Blue Ring Heist
  ('99adb141-768d-5e89-b4cc-ec444728b6b5', '593cb553-efca-5068-9aff-ad2bbdba717f', '598d6995-3324-5a56-b0a2-81b4771b2df9',
   'A key impression in a workshop full of wax? That is craft, not crime.', 'طبعة مفتاح في ورشة مليئة بالشمع؟ هذه حرفة لا جريمة.', true, 15),
  ('99adb141-768d-5e89-b4cc-ec444728b6b5', '593cb553-efca-5068-9aff-ad2bbdba717f', '83aea0fc-9895-5152-af8e-b69646540b6b',
   'I signed at 20:42 because I was closing the gallery. Then I left.', 'وقّعت 20:42 لأنني كنت أغلق المعرض. ثم غادرت.', true, 15),
  ('99adb141-768d-5e89-b4cc-ec444728b6b5', '593cb553-efca-5068-9aff-ad2bbdba717f', 'f6ffb89f-13e4-5e4b-8a4c-a71f13b9778d',
   'Shipping times change. I do not set them.', 'مواعيد الشحن تتغير. أنا لا أضبطها.', true, 15),
  ('99adb141-768d-5e89-b4cc-ec444728b6b5', 'd7f66b04-a6d8-5122-9808-65ab28134b0a', '9af370a7-f69f-5dae-b84c-bbfb5aa2db70',
   'Those are my gloves. I restore frames with them every day.', 'هذه قفازاتي. أرمم بها الإطارات كل يوم.', false, 10),
  ('99adb141-768d-5e89-b4cc-ec444728b6b5', 'd7f66b04-a6d8-5122-9808-65ab28134b0a', '9a5fc7de-c8f9-58d8-b4ea-c60d191aedba',
   'A torn label means a label was torn. Nothing about me.', 'ملصق ممزق يعني ملصقًا ممزقًا. لا شيء عني.', false, 5),
  ('99adb141-768d-5e89-b4cc-ec444728b6b5', 'd7f66b04-a6d8-5122-9808-65ab28134b0a', 'af567bc3-d75f-545a-a963-a7e9d94c3608',
   'I finished at seven and left at half past. The workshop sheet says so.', 'أنهيت عملي السابعة وغادرت السابعة والنصف. سجل الورشة يقول ذلك.', false, 10),
  ('99adb141-768d-5e89-b4cc-ec444728b6b5', 'e41604c0-a601-5de0-b640-d0deaadcd18b', 'f24d150d-7983-5e70-963f-9444c35a67a8',
   'The tracks go into the gallery from the courtyard, not out.', 'الآثار تدخل إلى المعرض من الساحة لا تخرج.', false, 10),
  ('99adb141-768d-5e89-b4cc-ec444728b6b5', 'e41604c0-a601-5de0-b640-d0deaadcd18b', '18b54401-0840-523b-b81f-bf0c6d49a9d2',
   'I never opened the crate. I load, I do not unpack.', 'لم أفتح الصندوق. أنا أحمّل لا أفرغ.', false, 10),
  ('99adb141-768d-5e89-b4cc-ec444728b6b5', 'e41604c0-a601-5de0-b640-d0deaadcd18b', '6248b016-e73b-5509-89e0-23104f2ecdb5',
   'Blue wax is the workshop seal. I do not work in the workshop.', 'الشمع الأزرق ختم الورشة. أنا لا أعمل في الورشة.', false, 5),

  -- ------------------------------------------------------- The Clock That Stopped
  ('145fa7cf-0419-5c44-b1b2-5a07804ebfd9', '34fc0e26-fc7b-5edc-99c2-303e5b62af5b', '9df4464b-2e04-5115-a663-96ad47ac0d8e',
   'The service order was approved before I touched anything. Read the date.', 'أمر الصيانة اعتُمد قبل أن ألمس شيئًا. اقرأ التاريخ.', false, 5),
  ('145fa7cf-0419-5c44-b1b2-5a07804ebfd9', '34fc0e26-fc7b-5edc-99c2-303e5b62af5b', 'cc3e19a4-ba79-5b7a-9528-7060c2d486a5',
   'The pin engaged is safety mode. That is how a clock is stopped properly.', 'المسمار المثبت هو وضع الأمان. هكذا تُوقف الساعة بشكل سليم.', false, 5),
  ('145fa7cf-0419-5c44-b1b2-5a07804ebfd9', '34fc0e26-fc7b-5edc-99c2-303e5b62af5b', 'd4c263dc-92ac-52af-8686-efc345cfb488',
   'It is my service key. Of course it opened the case.', 'إنه مفتاح الصيانة الخاص بي. بالطبع فتح الصندوق.', false, 5),
  ('145fa7cf-0419-5c44-b1b2-5a07804ebfd9', '0f11c88f-0a17-5c69-bcfe-470057ad22a3', '6b794a27-db7d-5c09-8e53-ca942f0a17ef',
   'I read the corridor clock. If it is fast, that is not my fault.', 'قرأت ساعة الممر. إن كانت متقدمة فليس ذنبي.', true, 15),
  ('145fa7cf-0419-5c44-b1b2-5a07804ebfd9', '0f11c88f-0a17-5c69-bcfe-470057ad22a3', '4060364b-6041-5e27-bc96-0a986043df14',
   'The lights flickered. I saw them flicker.', 'الأنوار ومضت. رأيتها تومض.', true, 15),
  ('145fa7cf-0419-5c44-b1b2-5a07804ebfd9', '0f11c88f-0a17-5c69-bcfe-470057ad22a3', 'deec805f-3372-5638-8860-d2f0c628aa28',
   'The hands were where I said they were.', 'كانت العقارب حيث قلت.', false, 10),
  ('145fa7cf-0419-5c44-b1b2-5a07804ebfd9', 'f6e5ae71-a4f2-5a4a-ae11-fd9717779efe', '97e78d75-f70f-526f-8afa-078f068c283d',
   'My exit is on the log at quarter past eight. Before the service.', 'خروجي في السجل 8:15. قبل الصيانة.', false, 5),
  ('145fa7cf-0419-5c44-b1b2-5a07804ebfd9', 'f6e5ae71-a4f2-5a4a-ae11-fd9717779efe', 'a027d3f7-ffec-5222-a751-d3f935c2e9b5',
   'The mechanism was whole when I passed it. Ask the students.', 'كانت الآلية سليمة عندما مررت بها. اسأل الطلبة.', false, 5),
  ('145fa7cf-0419-5c44-b1b2-5a07804ebfd9', 'f6e5ae71-a4f2-5a4a-ae11-fd9717779efe', '6d5ab0d8-a9ec-55cf-bb8c-83a58cf13b0a',
   'Oily gloves on a guide? I do not touch the clocks.', 'قفازات مزيتة على مرشد؟ أنا لا ألمس الساعات.', false, 10),

  -- ------------------------------------------------------------- The Missing 180
  ('835f7821-1010-5deb-aaa2-84e4d64e6ee1', 'efd72e59-37ec-5225-a7de-6bd8a2a37e62', '8748bcf1-1b4c-5133-b712-8b069a5028ef',
   'The summary says collected, and I should have written expected. I said so.', 'الملخص يقول محصل، وكان يجب أن أكتب متوقع. قلت ذلك.', true, 15),
  ('835f7821-1010-5deb-aaa2-84e4d64e6ee1', 'efd72e59-37ec-5225-a7de-6bd8a2a37e62', '7189300c-5a81-5d1f-b553-02da510a8b2f',
   'Add the three items on the sheet and you get 820. The arithmetic is not hidden.', 'اجمع البنود الثلاثة في الورقة تحصل على ٨٢٠. الحساب ليس مخفيًا.', false, 10),
  ('835f7821-1010-5deb-aaa2-84e4d64e6ee1', 'efd72e59-37ec-5225-a7de-6bd8a2a37e62', '0223e7b2-27f9-575f-91b2-84cbf0bc5342',
   'The pledges are marked pending on the cards themselves.', 'التعهدات مكتوب عليها معلّقة على البطاقات نفسها.', false, 10),
  ('835f7821-1010-5deb-aaa2-84e4d64e6ee1', '5498b501-150a-50a8-8783-33160324ad27', '0223e7b2-27f9-575f-91b2-84cbf0bc5342',
   'They promised. I never said they paid.', 'هم وعدوا. لم أقل إنهم دفعوا.', true, 15),
  ('835f7821-1010-5deb-aaa2-84e4d64e6ee1', '5498b501-150a-50a8-8783-33160324ad27', '0559e58c-07e2-5fea-bd6d-9494f22eca53',
   'Cash donations were counted at the table, not by me.', 'التبرعات النقدية عُدّت على الطاولة لا عندي.', false, 5),
  ('835f7821-1010-5deb-aaa2-84e4d64e6ee1', '5498b501-150a-50a8-8783-33160324ad27', '6693a1ef-14d2-50b8-94fc-f31ac66849cb',
   'Ticket money went to Mariam, not through my hands.', 'فلوس التذاكر ذهبت لمريم لا عبر يدي.', false, 5),
  ('835f7821-1010-5deb-aaa2-84e4d64e6ee1', 'a8d12c4c-9c9f-5c27-83e5-6b359e50bd3e', '7f799fb8-1217-5a53-8f74-435e4359da67',
   'We counted 640 together and signed it.', 'عددنا ٦٤٠ معًا ووقّعنا.', false, 5),
  ('835f7821-1010-5deb-aaa2-84e4d64e6ee1', 'a8d12c4c-9c9f-5c27-83e5-6b359e50bd3e', '01f620bc-d922-5b20-83c3-bc389f2cd5a9',
   'The bank receipt matches the sealed bag to the credit.', 'إيصال البنك يطابق الكيس المختوم تمامًا.', false, 5),
  ('835f7821-1010-5deb-aaa2-84e4d64e6ee1', 'a8d12c4c-9c9f-5c27-83e5-6b359e50bd3e', '49a4be9c-76c6-5c18-944f-bb0cb442d4d9',
   'That seal is the one I put on the bag myself.', 'ذلك الختم هو الذي وضعته على الكيس بنفسي.', false, 5),

  -- ------------------------------------------------------------ The Missing Trophy
  ('7140f402-c52a-580a-a937-3224b63a1817', 'c27d7122-59da-51ca-af2c-8728217c6733', 'b59b57fa-7826-5dc9-bbe4-6a25405957ca',
   'Cart wheels are everywhere in a school. Mine went everywhere too.', 'عجلات العربة في كل مكان في المدرسة. عجلتي أيضًا.', true, 15),
  ('7140f402-c52a-580a-a937-3224b63a1817', 'c27d7122-59da-51ca-af2c-8728217c6733', 'abf4f23a-1ce1-56be-9ffa-d234b6c38ef0',
   'A ribbon scrap on my cart? It must have caught on the corner.', 'قصاصة شريط على عربتي؟ لا بد أنها علقت بالزاوية.', true, 15),
  ('7140f402-c52a-580a-a937-3224b63a1817', 'c27d7122-59da-51ca-af2c-8728217c6733', 'c9808ea8-2128-5c76-a870-d4ec3e41b0c3',
   'I put it there so it would not be stolen. I was going to tell Layla.', 'وضعتها هناك حتى لا تُسرق. كنت سأخبر ليلى.', true, 20),
  ('7140f402-c52a-580a-a937-3224b63a1817', 'f762909e-bf5a-5229-9871-dfca0059f3da', '10d9fc4f-af5c-5368-b632-108b4cf095c1',
   'That is my cap. Everyone knows my cap.', 'هذه قبعتي. الجميع يعرف قبعتي.', false, 5),
  ('7140f402-c52a-580a-a937-3224b63a1817', 'f762909e-bf5a-5229-9871-dfca0059f3da', 'df602d07-f127-57a4-9291-26e3b0d53459',
   'My prints are in the mud by the garden, where my plants are.', 'آثار قدمي في طين الحديقة، حيث نباتاتي.', false, 5),
  ('7140f402-c52a-580a-a937-3224b63a1817', 'f762909e-bf5a-5229-9871-dfca0059f3da', '11dcdbdc-99a4-59ec-b038-26e7c1381a7b',
   'I did not open that window. I cannot reach it.', 'لم أفتح تلك النافذة. لا أستطيع الوصول إليها.', false, 5),
  ('7140f402-c52a-580a-a937-3224b63a1817', 'dc507a72-17e6-5b86-9357-986a5bba7242', '60410c59-7df4-5192-8bc9-281e5c0718af',
   'The old lock was broken when I arrived at ten to eight.', 'القفل القديم كان مكسورًا عندما وصلت 7:50.', false, 5),
  ('7140f402-c52a-580a-a937-3224b63a1817', 'dc507a72-17e6-5b86-9357-986a5bba7242', 'd928d22e-f72f-5dcc-9e40-ddd7f538c9eb',
   'A new lock appeared on my desk. I assumed the caretaker fitted it.', 'قفل جديد ظهر على مكتبي. افترضت أن عامل النظافة ركّبه.', true, 15),
  ('7140f402-c52a-580a-a937-3224b63a1817', 'dc507a72-17e6-5b86-9357-986a5bba7242', 'd5e5a02e-3eb5-5ea6-81e0-a6f0c8221510',
   'That polish cloth is the caretaker stock, not mine.', 'قطعة التلميع من مخزون عامل النظافة لا من عندي.', false, 10)
) as v(version_id, suspect, evidence, resp, resp_ar, contra, pts)
where exists (select 1 from public.detective_case_versions cv where cv.id = v.version_id::uuid)
  and not exists (
  select 1 from public.detective_confrontations c
  where c.version_id = v.version_id::uuid
    and c.suspect_id = v.suspect::uuid
    and c.evidence_id = v.evidence::uuid
);

-- ---------------------------------------------------------------------------
-- 2. Statements for The Locked Room (the table had none for this case)
-- ---------------------------------------------------------------------------
insert into public.detective_statements
  (suspect_id, statement, statement_ar, truth_status, conflicting_evidence)
select v.suspect::uuid, v.en, v.ar, v.truth, v.conflict::uuid[]
from (values
  ('61030000-0000-0000-0000-000000000003',
   'I spent the evening in the east wing with the archive boxes, and I only came down when the housekeeper called out.',
   'أمضيت المساء في الجناح الشرقي مع صناديق الأرشيف، ولم أنزل إلا عندما نادت المدبرة.',
   'FALSE', '{f3997f5d-3dfe-4ebe-9635-9be6d5b172cf,cd2eff67-3334-4aa0-ad49-ea8ea2805817}'),
  ('61030000-0000-0000-0000-000000000003',
   'The house plans in the archive are old survey sheets. I catalogued them; I never walked them.',
   'مخططات البيت في الأرشيف أوراق مسح قديمة. فهرستها؛ لم أسِر فيها قط.',
   'FALSE', '{f3997f5d-3dfe-4ebe-9635-9be6d5b172cf}'),
  ('61030000-0000-0000-0000-000000000001',
   'I was in the kitchen from ten o''clock. I heard nothing until the judge did not answer.',
   'كنت في المطبخ من العاشرة. لم أسمع شيئًا حتى لم يجب القاضي.',
   'INCOMPLETE', '{d982039e-78ea-49c2-b386-a56bac3a9b23,dc93aea7-143d-4a5d-9d09-b66ef493784e}'),
  ('61030000-0000-0000-0000-000000000001',
   'Every key goes back on its hook. I check them before I go up.',
   'كل مفتاح يعود إلى خطافه. أراجعها قبل أن أصعد.',
   'FALSE', '{d982039e-78ea-49c2-b386-a56bac3a9b23}'),
  ('61030000-0000-0000-0000-000000000002',
   'I repaired the library panel in the afternoon and left before eight. My sheet is signed.',
   'أصلحت لوحة المكتبة بعد الظهر وغادرت قبل الثامنة. ورقتي موقعة.',
   'TRUE', '{92736eca-c465-4eec-92c8-161ff405245a}'),
  ('61030000-0000-0000-0000-000000000002',
   'I never used that window. I do not know why the latch is broken.',
   'لم أستخدم تلك النافذة. لا أعرف لماذا المزلاج مكسور.',
   'TRUE', '{}')
) as v(suspect, en, ar, truth, conflict)
where exists (select 1 from public.detective_suspects sp where sp.id = v.suspect::uuid)
  and not exists (
  select 1 from public.detective_statements st where st.suspect_id = v.suspect::uuid
);

-- ---------------------------------------------------------------------------
-- 3. Timeline events for File No. 09 (its resolution timeline was empty)
-- ---------------------------------------------------------------------------
insert into public.detective_timeline_events
  (version_id, event_key, label, label_ar, window_key, position)
select '08158532-07a6-4a68-a7a7-554e6592a1a6'::uuid, v.key, v.en, v.ar, v.win, v.pos
from (values
  ('batch_signed', 'The production batch is signed off as released.', 'تُعتمد دفعة الإنتاج وتُوقّع كمُفرج عنها.', 'evening', 1),
  ('file_changed', 'The results file is modified under a generic account.', 'يُعدّل ملف النتائج من حساب عام.', 'night', 2),
  ('backup_copy', 'A backup copy of the file is created.', 'تُنشأ نسخة احتياطية من الملف.', 'night', 3),
  ('disk_reported', 'The storage disk is reported missing.', 'يُبلَّغ عن اختفاء قرص التخزين.', 'morning', 4)
) as v(key, en, ar, win, pos)
where exists (select 1 from public.detective_case_versions cv where cv.id = '08158532-07a6-4a68-a7a7-554e6592a1a6')
  and not exists (
  select 1 from public.detective_timeline_events te
  where te.version_id = '08158532-07a6-4a68-a7a7-554e6592a1a6' and te.event_key = v.key
);

commit;
