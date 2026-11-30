-- 0046_detective_complete_content.sql
-- Complete-content pass over the whole Detective Mode catalogue.
--
-- Scope (every existing case, including drafts and the archived one):
--   1. A read-only snapshot of every content table into schema `detective_backup`
--      (additive, created once; used as the rollback reference for this file).
--   2. Portraits for all 42 suspects (files live under public/media/detective/<slug>/suspects/).
--   3. Case headers for the two cases that never had briefing/objective text, plus
--      covers for the three cases that had no cover image.
--   4. Scene introductions (EN+AR) for the scenes that had none, and the two broken
--      image references (leading-slash demo paths, junk path) repaired.
--   5. The twelve evidence rows whose English public description was empty.
--   6. Arabic admin explanations for evidence rows that only had English.
--
-- Everything below is an in-place UPDATE keyed by the existing UUIDs, or an INSERT of
-- brand-new rows (never a delete, never a re-create), so investigation/scene/evidence/
-- suspect/question identity, player progress, submissions and storage references keep
-- working unchanged.
--
-- Rollback: `detective_backup.snapshot_0046_<table>` holds a full copy of each table as
-- it was before this migration ran. Restoring a single row is
--   update public.<table> t set <col> = b.<col> from detective_backup.snapshot_0046_<table> b where t.id = b.id;
-- The snapshot is additive and is not dropped by this migration.

begin;

-- ---------------------------------------------------------------------------
-- 1. Pre-change snapshot (additive; skipped on re-run)
-- ---------------------------------------------------------------------------
create schema if not exists detective_backup;

do $$
declare
  t text;
begin
  foreach t in array array[
    'detective_cases', 'detective_scenes', 'detective_evidence', 'detective_suspects',
    'detective_questions', 'detective_statements', 'detective_confrontations',
    'detective_solutions', 'detective_hints', 'detective_timeline_events'
  ]
  loop
    execute format(
      'create table if not exists detective_backup.snapshot_0046_%1$s as select * from public.%1$I',
      t
    );
  end loop;
end
$$;

-- ---------------------------------------------------------------------------
-- 2. Portraits — one distinct generated portrait per suspect
-- ---------------------------------------------------------------------------
update public.detective_suspects s
set portrait_path = v.path
from (values
  ('f12f68a1-e85b-4573-ac7d-78bcfb6427c5', 'media/detective/file-number-09-mwyz2q6z/suspects/dalia.jpg'),
  ('f8641b8b-2c87-4a6c-9d01-27a3095ec99f', 'media/detective/file-number-09-mwyz2q6z/suspects/marwan.jpg'),
  ('091b1176-e982-4c22-864b-5fb7317d65a3', 'media/detective/file-number-09-mwyz2q6z/suspects/nabil.jpg'),
  ('a97fa36f-b7b6-4a6d-b80f-1bd39559f139', 'media/detective/file-number-09-mwyz2q6z/suspects/salma.jpg'),
  ('1b9b4256-8977-5db7-a6fa-f1c9a6bfd98a', 'media/detective/room-307/suspects/hoda-samir.jpg'),
  ('6b6fae1a-f6eb-5fa4-a624-9cc25a00bb67', 'media/detective/room-307/suspects/sherif-kamal.jpg'),
  ('04b135d1-bfab-5b42-9c85-3255db31b2e7', 'media/detective/room-307/suspects/tarek-fahmy.jpg'),
  ('22ca7713-0f97-52d3-90b9-215c4dae2969', 'media/detective/the-blue-moonflower-seed/suspects/farah-youssef.jpg'),
  ('c55fb4cd-564a-5ecd-b5d8-93b706ca545c', 'media/detective/the-blue-moonflower-seed/suspects/omar-adel.jpg'),
  ('2e05d4bf-57c0-5e5d-96b3-ea07286b6436', 'media/detective/the-blue-moonflower-seed/suspects/salma-nabil.jpg'),
  ('d7f66b04-a6d8-5122-9808-65ab28134b0a', 'media/detective/the-blue-ring-heist/suspects/amina-hassan.jpg'),
  ('e41604c0-a601-5de0-b640-d0deaadcd18b', 'media/detective/the-blue-ring-heist/suspects/hossam-eid.jpg'),
  ('593cb553-efca-5068-9aff-ad2bbdba717f', 'media/detective/the-blue-ring-heist/suspects/nabil-fouad.jpg'),
  ('34fc0e26-fc7b-5edc-99c2-303e5b62af5b', 'media/detective/the-clock-that-stopped/suspects/lina-haddad.jpg'),
  ('0f11c88f-0a17-5c69-bcfe-470057ad22a3', 'media/detective/the-clock-that-stopped/suspects/omar-nasser.jpg'),
  ('f6e5ae71-a4f2-5a4a-ae11-fd9717779efe', 'media/detective/the-clock-that-stopped/suspects/sami-farouk.jpg'),
  ('30720000-0000-0000-0000-000000000001', 'media/detective/the-last-night-in-room-307-mwyz14pa/suspects/hotel-manager.jpg'),
  ('30720000-0000-0000-0000-000000000002', 'media/detective/the-last-night-in-room-307-mwyz14pa/suspects/housekeeping-worker.jpg'),
  ('30720000-0000-0000-0000-000000000003', 'media/detective/the-last-night-in-room-307-mwyz14pa/suspects/business-partner.jpg'),
  ('59b36223-cdc6-5e1e-973c-fb7dddb70e24', 'media/detective/the-last-painting-mwyz1k2i/suspects/laila-adham.jpg'),
  ('d4109464-b1d1-56e1-99ab-63342f881d8c', 'media/detective/the-last-painting-mwyz1k2i/suspects/nabil-serry.jpg'),
  ('fdcd3890-482a-55ea-a486-e3bb2d6ea243', 'media/detective/the-last-painting-mwyz1k2i/suspects/samir-hatem.jpg'),
  ('62030000-0000-0000-0000-000000000001', 'media/detective/the-last-train-compartment-mwyz2dif/suspects/nadia.jpg'),
  ('62030000-0000-0000-0000-000000000002', 'media/detective/the-last-train-compartment-mwyz2dif/suspects/karim.jpg'),
  ('62030000-0000-0000-0000-000000000003', 'media/detective/the-last-train-compartment-mwyz2dif/suspects/fares.jpg'),
  ('61030000-0000-0000-0000-000000000001', 'media/detective/the-locked-room-mwyz1ypv/suspects/laila.jpg'),
  ('61030000-0000-0000-0000-000000000002', 'media/detective/the-locked-room-mwyz1ypv/suspects/rami.jpg'),
  ('61030000-0000-0000-0000-000000000003', 'media/detective/the-locked-room-mwyz1ypv/suspects/mina.jpg'),
  ('10000000-0000-0000-0000-000000000061', 'media/detective/the-midnight-blueprint/suspects/mina.jpg'),
  ('10000000-0000-0000-0000-000000000062', 'media/detective/the-midnight-blueprint/suspects/omar.jpg'),
  ('efd72e59-37ec-5225-a7de-6bd8a2a37e62', 'media/detective/the-missing-180/suspects/mariam-adel.jpg'),
  ('5498b501-150a-50a8-8783-33160324ad27', 'media/detective/the-missing-180/suspects/nabil-samir.jpg'),
  ('a8d12c4c-9c9f-5c27-83e5-6b359e50bd3e', 'media/detective/the-missing-180/suspects/rasha-fouad.jpg'),
  ('f762909e-bf5a-5229-9871-dfca0059f3da', 'media/detective/the-missing-trophy/suspects/karim.jpg'),
  ('dc507a72-17e6-5b86-9357-986a5bba7242', 'media/detective/the-missing-trophy/suspects/ms-layla.jpg'),
  ('c27d7122-59da-51ca-af2c-8728217c6733', 'media/detective/the-missing-trophy/suspects/uncle-saeed.jpg'),
  ('73003000-0000-0000-0000-000000000001', 'media/detective/the-sealed-manor/suspects/eleanor-vale.jpg'),
  ('73003000-0000-0000-0000-000000000002', 'media/detective/the-sealed-manor/suspects/julian-cross.jpg'),
  ('73003000-0000-0000-0000-000000000003', 'media/detective/the-sealed-manor/suspects/agnes-reed.jpg'),
  ('74003000-0000-0000-0000-000000000001', 'media/detective/the-vanished-telegram/suspects/minister-adrian-vale.jpg'),
  ('74003000-0000-0000-0000-000000000002', 'media/detective/the-vanished-telegram/suspects/archivist-mira-sol.jpg'),
  ('74003000-0000-0000-0000-000000000003', 'media/detective/the-vanished-telegram/suspects/rail-envoy-tomas-reed.jpg')
) as v(id, path)
where s.id = v.id::uuid;

-- ---------------------------------------------------------------------------
-- 3. Case headers that were never written
-- ---------------------------------------------------------------------------

-- 3a. The Locked Room (draft) — no cover, no briefing, no objective
update public.detective_cases set
  cover_image_path = 'media/detective/the-locked-room-mwyz1ypv/cover-locked-library.jpg',
  description = 'A retired judge is found dead in a library whose only door was bolted from the inside. The window latch is broken but the dust says nobody used it. Three people were in the house, and one of them knows a wall that is not a wall.',
  description_ar = 'يُعثر على قاضٍ متقاعد ميتًا في مكتبة بابها الوحيد مُوصد من الداخل. مزلاج النافذة مكسور، لكن الغبار يقول إن أحدًا لم يستخدمه. ثلاثة أشخاص كانوا في البيت، وأحدهم يعرف جدارًا ليس جدارًا.',
  briefing = 'The household was sealed for the night. Walk the library, the broken latch, the bookshelf and the hallway in that order, then decide which route the killer actually took.',
  briefing_ar = 'كان البيت مُغلقًا طوال الليل. تفقّد المكتبة، ثم المزلاج المكسور، ثم رف الكتب، ثم الممر، بهذا الترتيب، ثم قرّر أي طريق سلكه القاتل فعلًا.',
  objective = 'Prove how someone entered and left a room locked from the inside, and name who knew the route.',
  objective_ar = 'أثبت كيف دخل شخص إلى غرفة مقفلة من الداخل وخرج منها، وحدّد من كان يعرف الطريق.',
  updated_at = now()
where id = 'b04dcd90-570d-4a47-bd84-fcb3b9f4f6b4';

-- 3b. The Midnight Blueprint (archived demo) — no cover, Arabic briefing/objective missing
update public.detective_cases set
  cover_image_path = coalesce(cover_image_path, 'media/detective/the-midnight-blueprint/cover.jpg'),
  briefing_ar = coalesce(briefing_ar, 'استُدعيت بعد منتصف الليل: مخطط المبنى اختفى من غرفة الدراسة، والباب لم يُكسر. ابدأ من الغرفة، ثم اتبع الأثر المبلل إلى الحديقة قبل أن تجفّ الآثار.'),
  objective_ar = coalesce(objective_ar, 'استعد المخطط، وأثبت من حمله من غرفة مقفلة إلى الحديقة.'),
  updated_at = now()
where id = '10000000-0000-0000-0000-000000000001';

-- 3c. The Missing Observatory Lens (draft) — no cover, no text at all
update public.detective_cases set
  cover_image_path = 'media/detective/the-missing-observatory-lens-mx0byx21/cover.jpg',
  description = 'The observatory was closed for the night, the dome was sealed, and the great lens left its cradle anyway. The only other way out is a service corridor that appears on no public plan.',
  description_ar = 'كان المرصد مغلقًا طوال الليل، والقبة مختومة، ومع ذلك تركت العدسة الكبرى مهدها. الطريق الوحيد الآخر هو ممر خدمة لا يظهر في أي مخطط عام.',
  briefing = 'You have two scenes: the dome and the service corridor. The cradle, the tool cabinet and the flagstones each answer a different question. Do not decide who took the lens before you can say how it left.',
  briefing_ar = 'أمامك مشهدان: القبة وممر الخدمة. المهد وخزانة الأدوات والبلاط الحجري يجيب كل منها عن سؤال مختلف. لا تقرّر من أخذ العدسة قبل أن تعرف كيف خرجت.',
  objective = 'Establish how the lens left a sealed dome and identify who had the means and the reason.',
  objective_ar = 'أثبت كيف خرجت العدسة من قبة مختومة، وحدّد من كان يملك الوسيلة والدافع.',
  updated_at = now()
where id = 'a3df48bb-ab3d-4725-8d9d-7dd58e10d0d5';

-- 3d. test-mwx3ongl is a stub created while testing the Studio: it has a junk image
-- path, one scene titled with a single letter, no evidence, no suspects and no
-- questions. It is archived (reversible) so it can never appear in the catalogue.
update public.detective_cases set
  status = 'ARCHIVED',
  updated_at = now()
where id = 'f15b0511-6498-4d49-8a47-a895c6ca136a'
  and status <> 'ARCHIVED';

update public.detective_scenes set
  image_path = 'media/detective/the-locked-room-mwyz1ypv/cover-locked-library.jpg',
  title = coalesce(nullif(title, 'ت'), 'Studio test scene'),
  title_ar = coalesce(nullif(title_ar, 'ت'), 'مشهد اختبار'),
  introduction = coalesce(introduction, 'Placeholder scene kept only for Studio regression tests.'),
  introduction_ar = coalesce(introduction_ar, 'مشهد مؤقت يُحفظ لاختبارات الاستوديو فقط.')
where version_id = '23c92861-d8a9-434a-b8c1-6b85f579572d';

-- ---------------------------------------------------------------------------
-- 4. Scene introductions and repaired image references
-- ---------------------------------------------------------------------------

-- 4a. Broken leading-slash demo paths (the files never existed at that route)
update public.detective_scenes set
  image_path = 'media/detective/the-missing-observatory-lens-mx0byx21/scene-1.jpg',
  introduction = coalesce(introduction, 'The dome is sealed and the slit is closed. On the side table the velvet lens cradle is empty, and the brass mount has been swung back to its parking position.'),
  introduction_ar = 'القبة مختومة والفتحة مغلقة. على الطاولة الجانبية مهد العدسة المخملي فارغ، والحامل النحاسي أُعيد إلى وضع الإيقاف.',
  title_ar = coalesce(title_ar, 'قبة المرصد')
where id = '12305ce0-d0f0-43f0-ae70-8aa3fe40ad21';

update public.detective_scenes set
  image_path = 'media/detective/the-missing-observatory-lens-mx0byx21/scene-2.jpg',
  introduction = coalesce(introduction, 'A bare bulb, pipe-work and a metal tool cabinet with one drawer standing open. Wet scuff marks cross the flagstones towards a low side door.'),
  introduction_ar = 'مصباح عارٍ وأنابيب وخزانة أدوات معدنية أحد أدراجها مفتوح. آثار أقدام مبللة تعبر البلاط نحو باب جانبي منخفض.',
  title_ar = coalesce(title_ar, 'ممر الخدمة')
where id = '2f28ea1c-363d-4c1f-a40b-bc6309c05c18';

-- 4b. The Midnight Blueprint: the two demo SVGs are replaced by painted scenes
update public.detective_scenes set
  image_path = 'media/detective/the-midnight-blueprint/scene-1.jpg',
  introduction = coalesce(introduction, 'A locked study: the plan chest is open, the window is shut, and a single wet footprint sits on the rug.'),
  introduction_ar = coalesce(introduction_ar, 'غرفة دراسة مقفلة: درج المخططات مفتوح، والنافذة مغلقة، وأثر حذاء مبلل واحد على السجادة.')
where id = '10000000-0000-0000-0000-000000000011';

update public.detective_scenes set
  image_path = 'media/detective/the-midnight-blueprint/scene-2.jpg',
  introduction = coalesce(introduction, 'A wet trail crosses the lawn from the study window to the garden shed. It has not dried yet.'),
  introduction_ar = coalesce(introduction_ar, 'أثر مبلل يعبر الحديقة من نافذة الدراسة إلى مخزن الحديقة. لم يجف بعد.')
where id = '10000000-0000-0000-0000-000000000012';

-- 4c. The Locked Room: four scenes had no introduction in either language
update public.detective_scenes s set
  introduction = coalesce(v.intro_en, s.introduction),
  introduction_ar = coalesce(v.intro_ar, s.introduction_ar)
from (values
  ('ac1beeea-aaf2-42f1-b2ab-2a9e92a4052b',
   'The judge is at the desk, the door is bolted from inside, and a carving knife lies beside an open book. Nothing in the room is broken except the man.',
   'القاضي على مكتبه، والباب مُوصد من الداخل، وسكين نحت بجوار كتاب مفتوح. لا شيء في الغرفة مكسور سوى الرجل.'),
  ('94b545ad-611b-414c-83cf-49b2b7d66ef2',
   'The latch is snapped, the curtain is torn, and the dust on the sill is unbroken. One of those three things is a lie.',
   'المزلاج مكسور، والستارة ممزقة، وغبار الحافة سليم. واحد من هذه الثلاثة كذبة.'),
  ('8f8592ad-0bb9-4aaa-bc62-854fb41406e5',
   'A bookshelf stands a hand-width out of line, and a dust trail runs behind it towards the desk. Measure the gap before you trust it.',
   'رف كتب يبعد عن الحائط بعرض كف، وأثر غبار يمتد خلفه نحو المكتب. قِس الفجوة قبل أن تثق بها.'),
  ('a98dfd42-0200-497a-9a7b-91351dee693d',
   'The hallway clock, a scuff at the threshold and the empty key hook. Three records of the same night, none of them agreeing yet.',
   'ساعة الممر، وأثر قدم عند العتبة، وخطّاف مفتاح فارغ. ثلاث روايات لليلة واحدة، ولا واحدة تتفق بعد.')
) as v(id, intro_en, intro_ar)
where s.id = v.id::uuid;

-- 4d. Room 307 (v2): two scenes had no Arabic introduction
update public.detective_scenes s set
  introduction_ar = coalesce(v.intro_ar, s.introduction_ar)
from (values
  ('fd942da9-7396-4152-9228-199b0a0d0457',
   'الغرفة كما تركها الفندق: السرير مضطرب، وسكين المطبخ على السجادة، وأثر دم يبدأ عند مدخل غرفة النوم. لا تفترض أن أول ما تراه هو أول ما حدث.'),
  ('e8ec7d8a-b224-4929-a91c-8b83a028aa2c',
   'الممر الخدمي في الدور الثالث. عربة التدبير مركونة هنا، وكاميرا السقف انطفأت في وقت محدد. ابحث عن السجل الذي يقول متى، لا عن الظل.')
) as v(id, intro_ar)
where s.id = v.id::uuid;

-- ---------------------------------------------------------------------------
-- 5. Evidence rows whose English public description was empty (Room 307 v2)
-- ---------------------------------------------------------------------------
update public.detective_evidence e set
  public_description = v.en
from (values
  ('39244ca4-d7be-5915-8ddc-0daf1f29d2e3', 'Card-reader record: room 307 was opened at 00:12 with the housekeeping master card HK-02.'),
  ('498c981f-b7f7-5af9-a700-c00d461f36c6', 'The bathroom latch is intact. Nobody forced it.'),
  ('5d2e8d97-d3e0-5a4e-9d7e-42f3490fedcb', 'Blood drops start inside the bedroom door and stop two steps short of the bed.'),
  ('6af232c1-17bb-5524-89b3-4b9c2aff2390', 'The third-floor camera goes dark at 00:05, switched off from the manager account.'),
  ('e7e1812d-d1b7-5611-a819-2926b534e3d5', 'Cart HK-02 parked in the service corridor; its bin bag holds a kitchen knife and size-L gloves.'),
  ('d41e6a42-8cf3-5ab7-a297-68bd41e027a8', 'Adel handwritten note listing three fake supplier invoices approved by the manager.'),
  ('fe4bbb5a-2361-5bff-bc91-35512af118e3', 'Housekeeping personal card, snapped in half, found in the apron pocket.'),
  ('c80dee9b-0fb0-50d3-8320-6251baf15ae0', 'Kitchen knife, wiped on the blade but still carrying blood in the handle joint.'),
  ('66c9f97b-0bfe-5aa2-96cd-2007cd15738e', 'Front-desk logbook with a 23:52 entry re-encoding master card HK-02.'),
  ('bded1ee1-a740-5cec-a27e-7fdc8e99e115', 'The supplier folder Adel carried to the 9:00 board meeting, with three invoices missing.'),
  ('701f6d4b-9488-574c-ae36-e92f16f210d9', 'Wet size-44 shoe print between the bed and the bathroom door.'),
  ('21810777-3f27-59c2-be69-ba6b5b5e413c', 'Bath towel with a blood smear, folded inside the bathroom bin.')
) as v(id, en)
where e.id = v.id::uuid
  and (e.public_description is null or e.public_description = '');

-- ---------------------------------------------------------------------------
-- 6. Arabic admin explanations that only existed in English
-- ---------------------------------------------------------------------------
update public.detective_evidence e set
  admin_explanation_ar = v.ar
from (values
  ('73004000-0000-0000-0000-000000000001', 'الباب مُوصد من الداخل بمزلاج حقيقي، فلا بد أن يكون الدخول والخروج من طريق آخر.'),
  ('73004000-0000-0000-0000-000000000002', 'قطعة شطرنج تحت أحد الرفوف: دليل على أن الرف تحرك، لا على من حركه.'),
  ('73004000-0000-0000-0000-000000000003', 'رماد المدفأة بارد منذ ساعات، ويستبعد أن يكون الحادث وقع في وقت متأخر كما يدّعي أحدهم.'),
  ('73004000-0000-0000-0000-000000000004', 'مزلاج الكتب يفتح الممر المخفي؛ من يعرفه فقط يستطيع المرور دون أثر في الغرفة.'),
  ('73004000-0000-0000-0000-000000000005', 'آثار الغبار تتجه إلى الرف لا إلى النافذة، فمسار النافذة مُفتعل.'),
  ('73004000-0000-0000-0000-000000000006', 'ختم الشمع يعود إلى مكتب المحامي، وهو ما يربطه بأوراق الميراث.'),
  ('73004000-0000-0000-0000-000000000007', 'حذاء موحل مقاسه يطابق أثر الطين في الحديقة الشتوية.'),
  ('73004000-0000-0000-0000-000000000008', 'ساعة الجيب متوقفة عند وقت لا يطابق سجل الخدم.'),
  ('73004000-0000-0000-0000-000000000009', 'دفتر المفاتيح يثبت من استلم مفتاح المكتبة ومتى أعاده.'),
  ('74004000-0000-0000-0000-000000000001', 'ختم الأرشيف تغيّر وقت الختم، وهو الفارق الذي يكشف إعادة الإدخال.'),
  ('74004000-0000-0000-0000-000000000002', 'النسخة الكربونية تثبت نص البرقية قبل اختفائها.'),
  ('74004000-0000-0000-0000-000000000003', 'سجل المفاتيح يحدد من دخل قاعة الأرشيف بعد إغلاقها.'),
  ('74004000-0000-0000-0000-000000000004', 'الحقيبة تحمل أثرًا يربطها بمنصة القطار لا بمكتب الوزير.'),
  ('74004000-0000-0000-0000-000000000005', 'تذكرة الرصيف تحدد دقيقة المغادرة الفعلية.'),
  ('74004000-0000-0000-0000-000000000006', 'سلك التلغراف مقطوع في نقطة تخدم مصلحة من يريد التأجيل.'),
  ('74004000-0000-0000-0000-000000000007', 'ساعة الجيب تُظهر فرقًا مقصودًا عن ساعة المحطة.'),
  ('74004000-0000-0000-0000-000000000008', 'ختم الشمع يعود إلى مكتب الوزير وليس إلى الأرشيف.'),
  ('74004000-0000-0000-0000-000000000009', 'جدول التصويت يحدد من كان يستفيد من تأجيل الجلسة.'),
  ('10000000-0000-0000-0000-000000000031', 'الختم الذهبي سليم، فأي ادعاء باقتحام عنيف غير مدعوم.'),
  ('10000000-0000-0000-0000-000000000032', 'النافذة المفتوحة هي طريق الخروج الحقيقي، لكنها لا تحدد من خرج.'),
  ('10000000-0000-0000-0000-000000000033', 'الأثر المبلل هو حلقة الربط بين الغرفة ومخزن الحديقة.')
) as v(id, ar)
where e.id = v.id::uuid
  and (e.admin_explanation_ar is null or e.admin_explanation_ar = '');

commit;
