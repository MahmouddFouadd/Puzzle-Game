-- 0065_detective_ring_road_1808.sql
-- A complete new Detective Mode case: "Ring Road, 18:08" (الدائري، 18:08).
--
-- Inspired by the shape of a real fuel-tanker fire on Cairo's Ring Road (25 November 2026),
-- but every name, company, place segment and event in this case is fictional. It makes no
-- claim about that incident, its victims or anyone's guilt.
--
-- Scope: one published case with four scenes (crash site, fuel depot, control room,
-- maintenance bay), twelve evidence rows whose hotspot boxes were measured on the shipped
-- plates, a close-up for each row, four suspects with portraits and statements, twelve
-- questions (including the single FINAL_CONCLUSION the finish gate needs), eight
-- confrontations, seven timeline events, five hints, eight relations and the solution.
--
-- Art ships in public/media/detective/ring-road-1808/.
-- Data-only and idempotent: fixed UUIDs with ON CONFLICT DO NOTHING.
--
-- Rollback: delete from detective_cases where slug = 'ring-road-1808';

begin;

insert into public.detective_cases
  (id, slug, title, title_ar, description, description_ar, cover_image_path, case_type, difficulty,
   age_min, age_max, status, created_by, published_at, category, estimated_minutes,
   briefing, briefing_ar, objective, objective_ar)
values (
  '5c0b0000-0000-4000-8000-000000000001',
  'ring-road-1808',
  'Ring Road, 18:08',
  'الدائري، 18:08',
  $q$At 18:08 a fuel tanker struck the median barrier above Tunnel 14 and its tank split along the seam. The fuel caught, fourteen vehicles burned and nine people died. The prosecution has a detained car driver, a fallen high-voltage cable, and a tank the depot's own dipstick says was half empty.$q$,
  $q$في 18:08 اصطدم صهريج وقود بالحاجز الأوسط أعلى نفق 14 وانشقّ خزانه عند اللحام. اشتعل الوقود وتفحّمت أربع عشرة مركبة ومات تسعة أشخاص. النيابة لديها سائق سيارة محتجز، وكابل كهرباء ساقط، وخزان تقول عصا قياس المستودع إنه كان نصف فارغ.$q$,
  'media/detective/ring-road-1808/cover.webp',
  'FULL', 4, 14, 99, 'PUBLISHED',
  'e4c4f81c-c8ed-4e43-8447-d1394951cb3d', now(),
  'MYSTERY', 35,
  $q$Three places, three stories. The crash site gives you the tank, the skid marks and the cable. The depot gives you the dipstick, the drums and the seal sheet. The control room gives you the chart nobody can edit. Start at the road, then the depot, then the room with the clocks — and do not accept a speed from anyone who was not measuring it.$q$,
  $q$ثلاثة أماكن وثلاث روايات. موقع الحادث يعطيك الخزان وآثار الفرملة والكابل. والمستودع يعطيك عصا القياس والبراميل وورقة الأختام. وغرفة التحكم تعطيك المخطط الذي لا يمكن تعديله. ابدأ بالطريق، ثم المستودع، ثم الغرفة التي فيها الساعات — ولا تقبل سرعة من شخص لم يكن يقيسها.$q$,
  $q$Prove what the tanker was really carrying, and who needed it destroyed before the morning audit.$q$,
  $q$أثبت ما كان الصهريج يحمله فعلًا، ومن كان يحتاج تدميره قبل جرد الصباح.$q$
) on conflict (id) do nothing;

insert into public.detective_case_versions (id, case_id, version_number, status, created_by, published_at)
values ('5c0b0000-0000-4000-8000-000000000002', '5c0b0000-0000-4000-8000-000000000001', 1, 'PUBLISHED',
        'e4c4f81c-c8ed-4e43-8447-d1394951cb3d', now())
on conflict (id) do nothing;

insert into public.detective_stages (id, version_id, stage_key, position, title, title_ar, unlock_rule)
values
  ('5c0b0000-0000-4000-8000-000000000011', '5c0b0000-0000-4000-8000-000000000002', 'initial_scene', 1,
   'The Crash Site', 'موقع الحادث', '{}'::jsonb),
  ('5c0b0000-0000-4000-8000-000000000012', '5c0b0000-0000-4000-8000-000000000002', 'evidence_review', 2,
   'The Fuel Depot', 'مستودع الوقود', '{}'::jsonb),
  ('5c0b0000-0000-4000-8000-000000000013', '5c0b0000-0000-4000-8000-000000000002', 'records_check', 3,
   'The Control Room', 'غرفة التحكم', '{}'::jsonb),
  ('5c0b0000-0000-4000-8000-000000000014', '5c0b0000-0000-4000-8000-000000000002', 'workshop_check', 4,
   'The Maintenance Bay', 'ورشة الصيانة', '{}'::jsonb),
  ('5c0b0000-0000-4000-8000-000000000015', '5c0b0000-0000-4000-8000-000000000002', 'final_deduction', 5,
   '18:08', '18:08', '{}'::jsonb)
on conflict (id) do nothing;

insert into public.detective_scenes (id, version_id, position, title, title_ar, image_path, introduction, introduction_ar)
values
  ('5c0b0000-0000-4000-8000-000000000021', '5c0b0000-0000-4000-8000-000000000002', 1,
   'The Crash Site', 'موقع الحادث',
   'media/detective/ring-road-1808/scene-1.webp',
   $q$The tanker stands upright against the barrier with its tank split along the seam. The skid marks are long, straight and in one lane. A high-voltage cable lies across the road, and its end is clean.$q$,
   $q$الصهريج واقف على عجلاته ملتصقًا بالحاجز، وخزانه مشقوق عند اللحام. آثار الفرملة طويلة ومستقيمة وفي حارة واحدة. كابل كهرباء عالي الجهد ملقى على الطريق، وطرفه نظيف.$q$),
  ('5c0b0000-0000-4000-8000-000000000022', '5c0b0000-0000-4000-8000-000000000002', 2,
   'The Fuel Depot', 'مستودع الوقود',
   'media/detective/ring-road-1808/scene-2.webp',
   $q$Four tanks, one loading gantry, and a dispatch desk with a clipboard that has been left open to the right page. The drums beside the gantry carry no label at all.$q$,
   $q$أربعة خزانات، ومنصة تحميل واحدة، ومكتب إرسال عليه لوح مفتوح على الصفحة المطلوبة. البراميل بجوار المنصة بلا أي ملصق.$q$),
  ('5c0b0000-0000-4000-8000-000000000023', '5c0b0000-0000-4000-8000-000000000002', 3,
   'The Control Room', 'غرفة التحكم',
   'media/detective/ring-road-1808/scene-3.webp',
   $q$Twelve monitors, one telephone, and a printed chart on the desk that is longer than the desk. The monitors show the road at 18:03 and then nothing at all.$q$,
   $q$اثنا عشر شاشة، وهاتف واحد، ومخطط مطبوع على المكتب أطول من المكتب. الشاشات تُظهر الطريق في 18:03 ثم لا شيء على الإطلاق.$q$),
  ('5c0b0000-0000-4000-8000-000000000024', '5c0b0000-0000-4000-8000-000000000002', 4,
   'The Maintenance Bay', 'ورشة الصيانة',
   'media/detective/ring-road-1808/scene-4.webp',
   $q$The rear axle is still on stands. A drum is off, an inspection sheet hangs on the wall, and on the bench there is a box of brake shoes with a delivery date that is one day too late.$q$,
   $q$المحور الخلفي ما زال على الحوامل. الأسطوانة مفكوكة، وورقة فحص معلقة على الحائط، وعلى المنضدة علبة تيل فرامل بتاريخ توريد متأخر يومًا واحدًا.$q$)
on conflict (id) do nothing;

insert into public.detective_evidence
  (id, scene_id, evidence_key, internal_title, public_title, public_title_ar, x, y, width, height,
   zoom_image_path, public_description, public_description_ar, admin_explanation, admin_explanation_ar,
   classification, importance, unlock_rule)
values
  ('5c0b0000-0000-4000-8000-000000000101', '5c0b0000-0000-4000-8000-000000000021', 'tanker_at_barrier',
   'Tanker against the barrier', 'The tanker and its split tank', 'الصهريج وخزانه المشقوق',
   32, 32, 34, 19,
   'media/detective/ring-road-1808/evidence/tanker_at_barrier.webp',
   $q$The truck is upright, not rolled, and the tank has opened along its longitudinal weld. The tear runs outward from the seam: the tank was pushed against the barrier, not cut from outside.$q$,
   $q$الشاحنة واقفة على عجلاتها ولم تنقلب، والخزان انفتح عند لحامه الطولي. الشق يمتد من اللحام إلى الخارج: الخزان اندفع على الحاجز ولم يُقطع من الخارج.$q$,
   $q$Geometry of the failure: an outward seam tear with the truck upright means impact against the barrier, and it explains a spray of fuel rather than a pool.$q$,
   $q$هندسة الانهيار: شق خارجي عند اللحام والشاحنة واقفة يعني ارتطامًا بالحاجز، ويفسّر رشّ الوقود لا تجمّعه.$q$,
   'FACT', 5, '{}'::jsonb),

  ('5c0b0000-0000-4000-8000-000000000102', '5c0b0000-0000-4000-8000-000000000021', 'skid_marks',
   'Skid marks before the barrier', 'Skid marks', 'آثار الفرملة',
   62, 70, 32, 24,
   'media/detective/ring-road-1808/evidence/skid_marks.webp',
   $q$Two dark, unbroken marks run for about forty metres in a single lane and stop at the barrier. There is no second set of marks and no yaw across lanes.$q$,
   $q$أثران داكنان متصلان يمتدان نحو أربعين مترًا في حارة واحدة ويتوقفان عند الحاجز. لا توجد مجموعة ثانية ولا انحراف بين الحارات.$q$,
   $q$Braking distance plus a straight line means the driver reacted early and held his lane. It contradicts a high-speed lane change and it fits the tachograph.$q$,
   $q$مسافة الفرملة مع خط مستقيم تعني أن السائق تفاعل مبكرًا وحافظ على حارته. يناقض تغيير حارة بسرعة عالية ويتوافق مع التاكوغراف.$q$,
   'FACT', 5, '{}'::jsonb),

  ('5c0b0000-0000-4000-8000-000000000103', '5c0b0000-0000-4000-8000-000000000021', 'fallen_cable',
   'High-voltage cable still hanging', 'The cable that never fell', 'الكابل الذي لم يسقط',
   20, 12, 10, 30,
   'media/detective/ring-road-1808/evidence/fallen_cable.webp',
   $q$The prosecution file says a high-voltage cable fell across the lanes. At the site the pole is only leaning: its base is unbroken, the cable still runs from pole to pole, and there is no burn or fray anywhere along it.$q$,
   $q$يقول ملف النيابة إن كابل جهد عالٍ سقط عبر الحارات. في الموقع، العمود مائل فقط: قاعدته سليمة، والكابل ما زال ممتدًا من عمود إلى عمود، ولا حرق ولا تفتّت في أي جزء منه.$q$,
   $q$The reported cause does not exist at the scene: nothing fell. The decoy is in the file rather than on the road — someone needed a cause that pointed away from the truck.$q$,
   $q$السبب المذكور غير موجود في المشهد: لا شيء سقط. الخيط المضلّل في الملف لا على الطريق — أحدهم احتاج سببًا يصرف النظر عن الشاحنة.$q$,
   'INFERENCE', 5, '{}'::jsonb),

  ('5c0b0000-0000-4000-8000-000000000201', '5c0b0000-0000-4000-8000-000000000022', 'dipstick_log',
   'Dipstick and stock log', 'Dipstick log', 'سجل عصا القياس',
   39, 9, 12, 13,
   'media/detective/ring-road-1808/evidence/dipstick_log.webp',
   $q$The tank dips 4,100 litres below the dispatch sheet for the truck's last three trips. The dipstick itself is clean and recently wiped; the log's columns are filled in the same hand.$q$,
   $q$الخزان أقل من ورقة الإرسال بمقدار 4,100 لتر في رحلات الشاحنة الثلاث الأخيرة. عصا القياس نظيفة وممسوحة حديثًا، وأعمدة السجل مكتوبة بخط واحد.$q$,
   $q$A repeated, matching shortfall on the same vehicle is not measurement noise. Fuel left the depot without a dispatch record.$q$,
   $q$نقص متكرر ومتطابق على المركبة نفسها ليس خطأ قياس. وقود خرج من المستودع بلا سجل إرسال.$q$,
   'FACT', 5, '{}'::jsonb),

  ('5c0b0000-0000-4000-8000-000000000202', '5c0b0000-0000-4000-8000-000000000022', 'naphtha_drum',
   'Unlabelled naphtha drums', 'Unlabelled drums', 'براميل بلا ملصق',
   36, 55, 13, 15,
   'media/detective/ring-road-1808/evidence/naphtha_drum.webp',
   $q$Two steel drums beside the gantry, no hazard label, no batch number. The residue on the bung is light, clear and evaporates fast: naphtha, not diesel. Naphtha flashes at a far lower temperature.$q$,
   $q$برميلان فولاذيان بجوار المنصة، بلا ملصق خطر ولا رقم دفعة. البقايا على السدادة خفيفة وشفافة وتتبخر سريعًا: نفثا لا ديزل. النفثا تشتعل عند حرارة أقل بكثير.$q$,
   $q$Cutting diesel with naphtha raises vapour pressure and turns a spill into a fireball. It also explains why the tank's declared load does not match its burn.$q$,
   $q$خلط الديزل بالنفثا يرفع ضغط البخار ويحوّل الانسكاب إلى كرة نار. ويفسّر أيضًا لماذا لا يطابق الحمول المعلن ما احترق.$q$,
   'FACT', 4, '{}'::jsonb),

  ('5c0b0000-0000-4000-8000-000000000203', '5c0b0000-0000-4000-8000-000000000022', 'dispatch_sheet',
   'Dispatch and seal sheet', 'Dispatch and seal sheet', 'ورقة الإرسال والأختام',
   60, 52, 30, 22,
   'media/detective/ring-road-1808/evidence/dispatch_sheet.webp',
   $q$The sheet lists a seal number for the 17:40 load. The seal box holds the next number up and the previous one down; the one written on the sheet was never issued.$q$,
   $q$تسجّل الورقة رقم ختم لحمولة 17:40. صندوق الأختام يحتوي الرقم التالي والسابق؛ أما الرقم المكتوب في الورقة فلم يُصرف قط.$q$,
   $q$A seal number written but never issued means the tank was opened and closed off the record, and the paperwork was made to look complete afterwards.$q$,
   $q$رقم ختم مكتوب ولم يُصرف يعني أن الخزان فُتح وأُغلق خارج السجل، وأن الأوراق جُعلت تبدو مكتملة لاحقًا.$q$,
   'FACT', 5, '{}'::jsonb),

  ('5c0b0000-0000-4000-8000-000000000301', '5c0b0000-0000-4000-8000-000000000023', 'tachograph_chart',
   'Tachograph chart', 'Tachograph chart', 'مخطط التاكوغراف',
   18, 64, 25, 14,
   'media/detective/ring-road-1808/evidence/tachograph_chart.webp',
   $q$The chart is a single unbroken trace. At 18:06:40 the speed line sits at 71 km/h and the brake trace drops for nine seconds before the impact spike. Nobody edited this sheet: the pen cuts are continuous.$q$,
   $q$المخطط خط واحد متصل. في 18:06:40 يقف خط السرعة عند 71 كم/س ويهبط خط الفرامل لتسع ثوانٍ قبل قمة الاصطدام. لم يعدّل أحد هذه الورقة: آثار القلم متصلة.$q$,
   $q$The independent mechanical record of the truck's speed and braking. It is the clock that decides between the two drivers' accounts.$q$,
   $q$السجل الميكانيكي المستقل لسرعة الشاحنة وفرملتها. إنه الساعة التي تحسم بين روايتي السائقين.$q$,
   'FACT', 5, '{}'::jsonb),

  ('5c0b0000-0000-4000-8000-000000000302', '5c0b0000-0000-4000-8000-000000000023', 'cctv_gap',
   'Camera twelve offline', 'The camera gap', 'فجوة الكاميرا',
   3, 2, 57, 60,
   'media/detective/ring-road-1808/evidence/cctv_gap.webp',
   $q$Camera twelve covers the barrier and the gantry approach. It records normally until 18:04, shows five minutes of static, and returns at 18:09 to a fire it did not see start.$q$,
   $q$الكاميرا الثانية عشرة تغطي الحاجز ومدخل المنصة. تسجّل طبيعيًا حتى 18:04، ثم تُظهر خمس دقائق من التشويش، وتعود في 18:09 على حريق لم ترَ بدايته.$q$,
   $q$Five minutes is exactly the window needed to place a cable and position a car. The gap is an action, not a fault: the other eleven cameras kept recording.$q$,
   $q$خمس دقائق هي بالضبط النافذة اللازمة لوضع كابل وتحديد موقع سيارة. الفجوة فعل لا عطل: الكاميرات الإحدى عشرة الأخرى واصلت التسجيل.$q$,
   'OBSERVATION', 4, '{}'::jsonb),

  ('5c0b0000-0000-4000-8000-000000000303', '5c0b0000-0000-4000-8000-000000000023', 'toll_record',
   'Toll and lane record', 'Toll and lane record', 'سجل البوابات والحارات',
   44, 64, 20, 14,
   'media/detective/ring-road-1808/evidence/toll_record.webp',
   $q$A rented sedan enters at 17:52 and passes the next gantry 31 seconds behind the tanker — then takes the same exit, without stopping, eleven minutes after the fire started.$q$,
   $q$سيارة مستأجرة تدخل 17:52 وتعبر البوابة التالية متأخرة 31 ثانية عن الصهريج — ثم تسلك المخرج نفسه، دون توقف، بعد أحد عشر دقيقة من بدء الحريق.$q$,
   $q$Following distance and a shared exit put the sedan in the tanker's lane for two gantries. It is a lead, not proof of intent.$q$,
   $q$مسافة التتبع والمخرج المشترك تضع السيارة في حارة الصهريج لبوابتين. إنه خيط لا دليل على نية.$q$,
   'OBSERVATION', 4, '{}'::jsonb),

  ('5c0b0000-0000-4000-8000-000000000401', '5c0b0000-0000-4000-8000-000000000024', 'brake_inspection_sheet',
   'Brake inspection sheet', 'Brake inspection sheet', 'ورقة فحص الفرامل',
   16, 17, 8, 15,
   'media/detective/ring-road-1808/evidence/brake_inspection_sheet.webp',
   $q$The sheet carries the engineer's stamp and initials on the brake-wear line, but the wear figure is blank and the handwriting is not hers. Two different inks cross the same line.$q$,
   $q$تحمل الورقة ختم المهندسة وأحرفها على سطر تآكل الفرامل، لكن رقم التآكل فارغ والخط ليس خطها. حبران مختلفان يعبران السطر نفسه.$q$,
   $q$The stamp is genuine and the entry is not: whoever used it signed off a measurement nobody made.$q$,
   $q$الختم صحيح والتدوين ليس كذلك: من استخدمه اعتمد قياسًا لم يقمه أحد.$q$,
   'FACT', 5, '{}'::jsonb),

  ('5c0b0000-0000-4000-8000-000000000402', '5c0b0000-0000-4000-8000-000000000024', 'worn_brake_drum',
   'Removed brake drum and shoes', 'Worn brake drum', 'أسطوانة فرامل متآكلة',
   36, 28, 26, 28,
   'media/detective/ring-road-1808/evidence/worn_brake_drum.webp',
   $q$The drum is scored in deep concentric rings and the shoes are down to the rivets. Measured against the workshop's own gauge, the lining is far below the legal minimum.$q$,
   $q$الأسطوانة محزّزة بحلقات متحدة المركز عميقة، والتيل وصل إلى المسامير. بقياس مقياس الورشة نفسه، البطانة أقل بكثير من الحد القانوني.$q$,
   $q$The truck ran with brakes that could not hold a loaded tanker on a downhill approach. That is a maintenance decision, and someone signed it off.$q$,
   $q$الشاحنة سارت بفرامل لا تستطيع تثبيت صهريج محمّل على منحدر. هذا قرار صيانة، وقد اعتمده أحدهم.$q$,
   'FACT', 5, '{}'::jsonb),

  ('5c0b0000-0000-4000-8000-000000000403', '5c0b0000-0000-4000-8000-000000000024', 'new_brake_shoes',
   'Brake shoes dated after the fire', 'New brake shoes', 'تيل فرامل جديد',
   59, 55, 34, 17,
   'media/detective/ring-road-1808/evidence/new_brake_shoes.webp',
   $q$A sealed box of new shoes on the bench, delivery slip dated the morning after the crash, part number matching this axle. The old shoes in the scrap tray are still warm to the touch from the workshop lamp, not from use.$q$,
   $q$علبة تيل جديدة مغلقة على المنضدة، وبوليصة توريد بتاريخ صباح اليوم التالي للحادث، ورقم القطعة مطابق لهذا المحور. التيل القديم في صينية الخردة دافئ من مصباح الورشة لا من الاستخدام.$q$,
   $q$Someone started replacing the evidence before the investigation asked for the parts. The replacement itself is the admission that the old ones mattered.$q$,
   $q$أحدهم بدأ استبدال الدليل قبل أن يطلب التحقيق القطع. الاستبدال نفسه إقرار بأن القديم كان مهمًا.$q$,
   'INFERENCE', 5, '{}'::jsonb)
on conflict (id) do nothing;

-- ---------------------------------------------------------------------------
-- Evidence relations
-- ---------------------------------------------------------------------------
insert into public.detective_evidence_relations
  (id, version_id, from_evidence_id, to_evidence_id, relation_type, public_explanation, admin_explanation)
values
  ('5c0b0000-0000-4000-8000-000000001501', '5c0b0000-0000-4000-8000-000000000002',
   '5c0b0000-0000-4000-8000-000000000201', '5c0b0000-0000-4000-8000-000000000203', 'CONTRADICTS',
   $q$The dipstick says 4,100 litres left the tank; the dispatch sheet says the load was complete and sealed.$q$,
   $q$Two records of the same tank, the same night, disagreeing by four thousand litres.$q$),
  ('5c0b0000-0000-4000-8000-000000001502', '5c0b0000-0000-4000-8000-000000000002',
   '5c0b0000-0000-4000-8000-000000000202', '5c0b0000-0000-4000-8000-000000000101', 'SUPPORTS',
   $q$Naphtha in the tank turns a seam tear into a fireball; the burn pattern matches a light, fast fuel.$q$,
   $q$The drums explain the fire's violence, not just its size.$q$),
  ('5c0b0000-0000-4000-8000-000000001503', '5c0b0000-0000-4000-8000-000000000002',
   '5c0b0000-0000-4000-8000-000000000301', '5c0b0000-0000-4000-8000-000000000102', 'SUPPORTS',
   $q$Seventy-one and braking for nine seconds is exactly the distance the marks cover.$q$,
   $q$The chart and the road agree; the chart makes the road measurable.$q$),
  ('5c0b0000-0000-4000-8000-000000001504', '5c0b0000-0000-4000-8000-000000000002',
   '5c0b0000-0000-4000-8000-000000000103', '5c0b0000-0000-4000-8000-000000000301', 'CONTRADICTS',
   $q$A driver braking at seventy-one for nine seconds did not lose control to a cable that is still hanging between two poles.$q$,
   $q$The prosecution's first story needs a fallen cable and a speeding truck; the scene has neither.$q$),
  ('5c0b0000-0000-4000-8000-000000001505', '5c0b0000-0000-4000-8000-000000000002',
   '5c0b0000-0000-4000-8000-000000000401', '5c0b0000-0000-4000-8000-000000000402', 'CONTRADICTS',
   $q$The sheet says the brakes were measured and passed; the drum says they were down to the rivets.$q$,
   $q$A signature cannot make a worn lining new.$q$),
  ('5c0b0000-0000-4000-8000-000000001506', '5c0b0000-0000-4000-8000-000000000002',
   '5c0b0000-0000-4000-8000-000000000403', '5c0b0000-0000-4000-8000-000000000402', 'CONTRADICTS',
   $q$New shoes bought the morning after the fire were bought to replace these ones.$q$,
   $q$The delivery slip dates the cover-up, not the maintenance.$q$),
  ('5c0b0000-0000-4000-8000-000000001507', '5c0b0000-0000-4000-8000-000000000002',
   '5c0b0000-0000-4000-8000-000000000303', '5c0b0000-0000-4000-8000-000000000302', 'TEMPORAL',
   $q$The sedan enters at 17:52 and the camera goes dark at 18:04, both inside the same five-minute approach.$q$,
   $q$Order and timing: the follower was on the road before the blind spot was created.$q$),
  ('5c0b0000-0000-4000-8000-000000001508', '5c0b0000-0000-4000-8000-000000000002',
   '5c0b0000-0000-4000-8000-000000000203', '5c0b0000-0000-4000-8000-000000000101', 'CONTEXTUAL',
   $q$The seal written on the sheet was never issued, and the tank that split is the tank it was written for.$q$,
   $q$The paperwork describes a sealed load that did not exist.$q$)
on conflict (id) do nothing;

-- ---------------------------------------------------------------------------
-- Questions
-- ---------------------------------------------------------------------------
insert into public.detective_questions
  (id, version_id, stage_id, question_type, prompt, prompt_ar, options, answer_key, accepted_alternatives,
   explanation, explanation_ar, associated_evidence, points, penalty, position)
values
  ('5c0b0000-0000-4000-8000-000000001001', '5c0b0000-0000-4000-8000-000000000002',
   '5c0b0000-0000-4000-8000-000000000011', 'MULTIPLE_CHOICE',
   $q$The tanker is upright against the barrier with its tank split along the weld. What does that tell you before any interview?$q$,
   $q$الصهريج واقف على عجلاته ملتصقًا بالحاجز وخزانه مشقوق عند اللحام. ماذا يقول لك ذلك قبل أي استجواب؟$q$,
   $j$[{"id":"a","text":"It rolled over and came back onto its wheels.","text_ar":"انقلب ثم عاد على عجلاته."},{"id":"b","text":"It was pushed against the barrier and the seam opened outward, spraying fuel.","text_ar":"اندفع على الحاجز فانفتح اللحام للخارج ورشّ الوقود."},{"id":"c","text":"The tank was cut open from the outside with a tool.","text_ar":"قُطع الخزان من الخارج بأداة."},{"id":"d","text":"The fire started inside the cab.","text_ar":"بدأ الحريق داخل الكابينة."}]$j$::jsonb,
   $j${"option_id":"b"}$j$::jsonb,
   '[]'::jsonb,
   $q$An upright truck with an outward seam tear means impact, not a rollover and not a cut. A spray, not a pool, is why the fire crossed four lanes.$q$,
   $q$شاحنة واقفة وشق خارجي عند اللحام يعنيان ارتطامًا، لا انقلابًا ولا قطعًا. والرشّ لا التجمّع هو سبب عبور النار أربع حارات.$q$,
   array['5c0b0000-0000-4000-8000-000000000101']::uuid[], 10, -3, 1),

  ('5c0b0000-0000-4000-8000-000000001002', '5c0b0000-0000-4000-8000-000000000002',
   '5c0b0000-0000-4000-8000-000000000011', 'MULTIPLE_CHOICE',
   $q$The skid marks start about forty metres before the barrier and stay in one lane. What does that establish?$q$,
   $q$آثار الفرملة تبدأ على بعد نحو أربعين مترًا من الحاجز وتبقى في حارة واحدة. ماذا يثبت ذلك؟$q$,
   $j$[{"id":"a","text":"The truck was speeding.","text_ar":"كانت الشاحنة مسرعة."},{"id":"b","text":"The driver braked early and held his lane instead of swerving across lanes.","text_ar":"فرمل السائق مبكرًا وحافظ على حارته بدل الانحراف بين الحارات."},{"id":"c","text":"The brakes failed completely.","text_ar":"تعطلت الفرامل تمامًا."},{"id":"d","text":"Another vehicle made the marks.","text_ar":"مركبة أخرى صنعت هذه الآثار."}]$j$::jsonb,
   $j${"option_id":"b"}$j$::jsonb,
   '[]'::jsonb,
   $q$Forty metres of straight braking is a driver reacting to a hazard ahead, not a lane change at speed. It also tells you the brakes worked.$q$,
   $q$أربعون مترًا من الفرملة المستقيمة تعني سائقًا يتفاعل مع خطر أمامه، لا تغيير حارة بسرعة. وتقول أيضًا إن الفرامل عملت.$q$,
   array['5c0b0000-0000-4000-8000-000000000102']::uuid[], 10, -3, 2),

  ('5c0b0000-0000-4000-8000-000000001003', '5c0b0000-0000-4000-8000-000000000002',
   '5c0b0000-0000-4000-8000-000000000011', 'MULTIPLE_CHOICE',
   $q$The file says a high-voltage cable fell across the road. At the site the pole is only leaning and the cable still runs pole to pole. What is the safest reading?$q$,
   $q$يقول الملف إن كابل جهد عالٍ سقط على الطريق. وفي الموقع العمود مائل فقط والكابل ممتد من عمود إلى عمود. ما أسلم قراءة؟$q$,
   $j$[{"id":"a","text":"It fell and started the fire.","text_ar":"سقط وبدأ الحريق."},{"id":"b","text":"Nothing fell: the pole base is intact and the cable is continuous, so the reported cause is invented.","text_ar":"لا شيء سقط: قاعدة العمود سليمة والكابل متصل، فالسبب المذكور مختلق."},{"id":"c","text":"The truck pulled it down as it passed.","text_ar":"الشاحنة أسقطته أثناء مرورها."},{"id":"d","text":"It has nothing to do with the scene.","text_ar":"لا علاقة له بالمشهد."}]$j$::jsonb,
   $j${"option_id":"b"}$j$::jsonb,
   '[]'::jsonb,
   $q$An unbroken pole base and a continuous cable mean there was nothing on the road to hit. A cause that does not exist in the scene is a cause written for the file.$q$,
   $q$قاعدة عمود سليمة وكابل متصل يعنيان أنه لم يكن على الطريق شيء ليصطدم به. السبب غير الموجود في المشهد سبب كُتب للملف.$q$,
   array['5c0b0000-0000-4000-8000-000000000103']::uuid[], 15, -3, 3),

  ('5c0b0000-0000-4000-8000-000000001004', '5c0b0000-0000-4000-8000-000000000002',
   '5c0b0000-0000-4000-8000-000000000012', 'MULTIPLE_CHOICE',
   $q$The dipstick shows 4,100 litres less than the dispatch sheet for the last three trips. What does that mean?$q$,
   $q$عصا القياس تُظهر نقصًا 4,100 لتر عن ورقة الإرسال في الرحلات الثلاث الأخيرة. ماذا يعني ذلك؟$q$,
   $j$[{"id":"a","text":"A measuring error on one tank.","text_ar":"خطأ قياس في خزان واحد."},{"id":"b","text":"Fuel left the depot without a dispatch record, repeatedly, on the same truck.","text_ar":"وقود خرج من المستودع بلا سجل إرسال، بشكل متكرر، وعلى الشاحنة نفسها."},{"id":"c","text":"The tank leaks.","text_ar":"الخزان يسرّب."},{"id":"d","text":"The supplier under-loaded the truck.","text_ar":"المورّد حمّل الشاحنة بأقل من المطلوب."}]$j$::jsonb,
   $j${"option_id":"b"}$j$::jsonb,
   '[]'::jsonb,
   $q$The same shortfall, on the same vehicle, three times, is a route, not an error. Four thousand litres is a night's work for one man with a hose.$q$,
   $q$النقص نفسه، على المركبة نفسها، ثلاث مرات، مسار لا خطأ. أربعة آلاف لتر عمل ليلة واحدة لرجل واحد بخرطوم.$q$,
   array['5c0b0000-0000-4000-8000-000000000201']::uuid[], 15, -3, 1),

  ('5c0b0000-0000-4000-8000-000000001005', '5c0b0000-0000-4000-8000-000000000002',
   '5c0b0000-0000-4000-8000-000000000012', 'MULTIPLE_CHOICE',
   $q$Two unlabelled drums of light naphtha sit beside the loading gantry. Why does that matter?$q$,
   $q$برميلان بلا ملصق من النفثا الخفيفة بجوار منصة التحميل. لماذا يهم ذلك؟$q$,
   $j$[{"id":"a","text":"They are cleaning solvent for the gantry.","text_ar":"مذيب تنظيف للمنصة."},{"id":"b","text":"Naphtha is cheaper and far more volatile, so mixing it into diesel turns a spill into a fireball.","text_ar":"النفثا أرخص وأكثر تطايرًا بكثير، فخلطها بالديزل يحوّل الانسكاب إلى كرة نار."},{"id":"c","text":"They are the truck's own fuel supply.","text_ar":"هي وقود الشاحنة نفسها."},{"id":"d","text":"They belong to the workshop next door.","text_ar":"تخص الورشة المجاورة."}]$j$::jsonb,
   $j${"option_id":"b"}$j$::jsonb,
   '[]'::jsonb,
   $q$Naphtha flashes at a much lower temperature than diesel. Cut into a load, it explains both the violence of the fire and the missing volume.$q$,
   $q$النفثا تشتعل عند حرارة أقل بكثير من الديزل. وخلطها بالحمولة يفسّر عنف الحريق والحجم الناقص معًا.$q$,
   array['5c0b0000-0000-4000-8000-000000000202']::uuid[], 15, -3, 2),

  ('5c0b0000-0000-4000-8000-000000001006', '5c0b0000-0000-4000-8000-000000000002',
   '5c0b0000-0000-4000-8000-000000000012', 'MULTIPLE_CHOICE',
   $q$The seal sheet lists a number for the 17:40 load, but the seal box holds the numbers either side of it. What follows?$q$,
   $q$تسجّل ورقة الأختام رقمًا لحمولة 17:40، لكن صندوق الأختام يحتوي الرقمين المجاورين له. ماذا ينتج؟$q$,
   $j$[{"id":"a","text":"The seal was simply lost.","text_ar":"الختم فُقد ببساطة."},{"id":"b","text":"A seal number was written for a tank that was opened and closed off the record.","text_ar":"كُتب رقم ختم لخزان فُتح وأُغلق خارج السجل."},{"id":"c","text":"The clerk mistyped the number.","text_ar":"أخطأ الكاتب في الرقم."},{"id":"d","text":"The truck left with no seal at all.","text_ar":"خرجت الشاحنة بلا ختم إطلاقًا."}]$j$::jsonb,
   $j${"option_id":"b"}$j$::jsonb,
   '[]'::jsonb,
   $q$Seals are issued in sequence. A number that was never issued but appears on the sheet means the paperwork was completed after the tank had already been opened.$q$,
   $q$الأختام تُصرف بالتسلسل. رقم لم يُصرف ويظهر في الورقة يعني أن الأوراق أُكملت بعد فتح الخزان.$q$,
   array['5c0b0000-0000-4000-8000-000000000203']::uuid[], 15, -3, 3),

  ('5c0b0000-0000-4000-8000-000000001007', '5c0b0000-0000-4000-8000-000000000002',
   '5c0b0000-0000-4000-8000-000000000013', 'EVIDENCE_RELATIONSHIP',
   $q$Put the two depot records side by side. Which relation holds between the dipstick log and the dispatch sheet?$q$,
   $q$ضع سجلي المستودع جنبًا إلى جنب. أي علاقة تربط سجل عصا القياس بورقة الإرسال؟$q$,
   '[]'::jsonb,
   $j${"from":"5c0b0000-0000-4000-8000-000000000201","to":"5c0b0000-0000-4000-8000-000000000203","relation":"CONTRADICTS"}$j$::jsonb,
   '[]'::jsonb,
   $q$One measures what is in the tank, the other claims what was sent. They cannot both be right.$q$,
   $q$أحدهما يقيس ما في الخزان والآخر يدّعي ما أُرسل. لا يمكن أن يصح الاثنان.$q$,
   array['5c0b0000-0000-4000-8000-000000000201','5c0b0000-0000-4000-8000-000000000203']::uuid[], 20, -3, 1),

  ('5c0b0000-0000-4000-8000-000000001008', '5c0b0000-0000-4000-8000-000000000002',
   '5c0b0000-0000-4000-8000-000000000013', 'MULTIPLE_CHOICE',
   $q$The tachograph shows 71 km/h at 18:06:40 and nine seconds of braking. The detained car driver says the truck was doing 110. What does the chart settle?$q$,
   $q$يُظهر التاكوغراف 71 كم/س في 18:06:40 وتسع ثوانٍ من الفرملة. سائق السيارة المحتجز يقول إن الشاحنة كانت تسير 110. ماذا يحسم المخطط؟$q$,
   $j$[{"id":"a","text":"Nothing, because a tachograph can be edited.","text_ar":"لا شيء، لأن التاكوغراف يمكن تعديله."},{"id":"b","text":"The truck's own speed and braking, independent of what either driver says.","text_ar":"سرعة الشاحنة وفرملتها، بشكل مستقل عن كلام أي من السائقين."},{"id":"c","text":"That the truck was stationary.","text_ar":"أن الشاحنة كانت واقفة."},{"id":"d","text":"That the car was doing 71.","text_ar":"أن السيارة كانت تسير 71."}]$j$::jsonb,
   $j${"option_id":"b"}$j$::jsonb,
   '[]'::jsonb,
   $q$The pen trace is continuous and the sheet was sealed in the cab. A mechanical record of speed does not care which driver is lying.$q$,
   $q$أثر القلم متصل والورقة كانت مختومة في الكابينة. سجل السرعة الميكانيكي لا يهمه أي السائقين يكذب.$q$,
   array['5c0b0000-0000-4000-8000-000000000301']::uuid[], 20, -3, 2),

  ('5c0b0000-0000-4000-8000-000000001009', '5c0b0000-0000-4000-8000-000000000002',
   '5c0b0000-0000-4000-8000-000000000014', 'MULTIPLE_CHOICE',
   $q$The brake inspection sheet carries the engineer's stamp on a line with no wear figure, in handwriting that is not hers. Who does that implicate?$q$,
   $q$تحمل ورقة فحص الفرامل ختم المهندسة على سطر بلا رقم تآكل، وبخط ليس خطها. من يعني ذلك؟$q$,
   $j$[{"id":"a","text":"The engineer, for negligence.","text_ar":"المهندسة، بسبب الإهمال."},{"id":"b","text":"Whoever used her stamp after she refused to sign: the sheet is a forgery, not an oversight.","text_ar":"من استخدم ختمها بعد أن رفضت التوقيع: الورقة مزوّرة لا سهو."},{"id":"c","text":"The workshop cleaner.","text_ar":"عامل نظافة الورشة."},{"id":"d","text":"The ministry inspector.","text_ar":"مفتش الوزارة."}]$j$::jsonb,
   $j${"option_id":"b"}$j$::jsonb,
   '[]'::jsonb,
   $q$A blank measurement with a genuine stamp is the signature of someone who had the stamp and not the measurement. The engineer's own report says she refused.$q$,
   $q$قياس فارغ مع ختم صحيح هو توقيع من يملك الختم لا القياس. وتقرير المهندسة نفسه يقول إنها رفضت.$q$,
   array['5c0b0000-0000-4000-8000-000000000401']::uuid[], 15, -3, 1),

  ('5c0b0000-0000-4000-8000-000000001010', '5c0b0000-0000-4000-8000-000000000002',
   '5c0b0000-0000-4000-8000-000000000014', 'MULTIPLE_CHOICE',
   $q$A sealed box of new brake shoes on the bench, delivery slip dated the morning after the fire, part number matching this axle. What does it suggest?$q$,
   $q$علبة تيل فرامل جديد مغلقة على المنضدة، وبوليصة توريد بتاريخ صباح اليوم التالي للحريق، ورقم القطعة مطابق لهذا المحور. ماذا يقترح؟$q$,
   $j$[{"id":"a","text":"Routine maintenance.","text_ar":"صيانة دورية."},{"id":"b","text":"The worn shoes were being swapped after the fire to hide the condition the truck ran in.","text_ar":"كان التيل المتآكل يُستبدل بعد الحريق لإخفاء الحالة التي سارت بها الشاحنة."},{"id":"c","text":"The truck was repaired before the trip.","text_ar":"أُصلحت الشاحنة قبل الرحلة."},{"id":"d","text":"The parts belong to another truck.","text_ar":"القطع تخص شاحنة أخرى."}]$j$::jsonb,
   $j${"option_id":"b"}$j$::jsonb,
   '[]'::jsonb,
   $q$Nobody buys parts for a burned axle the morning after unless the parts are the evidence. The delivery slip dates the cover-up.$q$,
   $q$لا أحد يشتري قطعًا لمحور محترق في الصباح التالي إلا إذا كانت القطع هي الدليل. بوليصة التوريد تؤرّخ التغطية.$q$,
   array['5c0b0000-0000-4000-8000-000000000403']::uuid[], 15, -3, 2),

  ('5c0b0000-0000-4000-8000-000000001011', '5c0b0000-0000-4000-8000-000000000002',
   '5c0b0000-0000-4000-8000-000000000015', 'SUSPECT_SELECTION',
   $q$Who arranged the crash?$q$,
   $q$من دبّر الحادث؟$q$,
   $j$[{"id":"a","text":"Maher Abdel-Aal, fuel depot supervisor","text_ar":"ماهر عبد العال، أمين مستودع الوقود"},{"id":"b","text":"Sherif El-Deeb, tanker driver","text_ar":"شريف الديب، سائق الصهريج"},{"id":"c","text":"Rania Fouad, maintenance engineer","text_ar":"رانيا فؤاد، مهندسة الصيانة"},{"id":"d","text":"Hossam Roshdy, the hired car driver","text_ar":"حسام رشدي، سائق السيارة المستأجرة"}]$j$::jsonb,
   $j${"option_id":"a"}$j$::jsonb,
   '[]'::jsonb,
   $q$Maher: the shortfall is his, the naphtha is his, the seal was written by his hand, and the audit that would have exposed all three was due the next morning.$q$,
   $q$ماهر: النقص نقصه، والنفثا نفثاه، والختم كُتب بخطه، والجرد الذي كان سيكشف الثلاثة كان في الصباح التالي.$q$,
   array['5c0b0000-0000-4000-8000-000000000201','5c0b0000-0000-4000-8000-000000000202','5c0b0000-0000-4000-8000-000000000203']::uuid[], 25, -3, 1),

  ('5c0b0000-0000-4000-8000-000000001012', '5c0b0000-0000-4000-8000-000000000002',
   '5c0b0000-0000-4000-8000-000000000015', 'FINAL_CONCLUSION',
   $q$Which chain explains the fire, the missing fuel and the cable without relying on either driver's account?$q$,
   $q$أي سلسلة تفسّر الحريق والوقود الناقص والكابل دون الاعتماد على رواية أي من السائقين؟$q$,
   $j$[{"id":"a","text":"The skid marks, the cable and the burned cars.","text_ar":"آثار الفرملة والكابل والسيارات المحترقة."},{"id":"b","text":"The dipstick shortfall, the naphtha drums, the unissued seal, the 71 km/h on the chart, the forged inspection sheet and the shoes bought the next morning.","text_ar":"نقص عصا القياس، وبراميل النفثا، والختم غير المصروف، و71 كم/س على المخطط، وورقة الفحص المزوّرة، والتيل المشترى في الصباح التالي."},{"id":"c","text":"The prosecution's speed estimate and the detained driver's statement.","text_ar":"تقدير النيابة للسرعة وإفادة السائق المحتجز."},{"id":"d","text":"The camera gap on its own.","text_ar":"فجوة الكاميرا وحدها."}]$j$::jsonb,
   $j${"option_id":"b"}$j$::jsonb,
   '[]'::jsonb,
   $q$Each link is a record, not a testimony: a dipstick, two drums, a seal sequence, a pen trace, a stamp with no measurement, and a delivery slip dated after the fire. Together they describe a load that was cut, a truck that was kept unsafe, and a crash that was arranged.$q$,
   $q$كل حلقة سجل لا شهادة: عصا قياس، وبرميلان، وتسلسل أختام، وأثر قلم، وختم بلا قياس، وبوليصة توريد بعد الحريق. مجتمعة تصف حمولة مخلوطة، وشاحنة تُركت غير آمنة، وحادثًا دُبّر.$q$,
   array['5c0b0000-0000-4000-8000-000000000201','5c0b0000-0000-4000-8000-000000000202','5c0b0000-0000-4000-8000-000000000203','5c0b0000-0000-4000-8000-000000000301']::uuid[], 25, -3, 2)
on conflict (id) do nothing;

-- ---------------------------------------------------------------------------
-- Suspects
-- ---------------------------------------------------------------------------
insert into public.detective_suspects
  (id, version_id, name, name_ar, portrait_path, description, description_ar, relationship, relationship_ar,
   background, timeline, alibi, alibi_ar, motive, motive_ar)
values
  ('5c0b0000-0000-4000-8000-000000000901', '5c0b0000-0000-4000-8000-000000000002',
   'Sherif El-Deeb', 'شريف الديب',
   'media/detective/ring-road-1808/suspects/sharif.webp',
   $q$Tanker driver, nineteen years on the same depot run. He was pulled from the cab with a burned hand and handcuffed in the same hour.$q$,
   $q$سائق الصهريج، تسع عشرة سنة على خط المستودع نفسه. أُخرج من الكابينة ويده محروقة وكُبّل في الساعة نفسها.$q$,
   $q$Drove the truck for the contracted haulier; the only person who touched the tank between the gantry and the barrier.$q$,
   $q$قاد الشاحنة لصالح شركة النقل المتعاقدة؛ وهو الشخص الوحيد الذي لمس الخزان بين المنصة والحاجز.$q$,
   $q$Two sons in school and a clean record until Wednesday. On Monday he filed a written note that the last three loads arrived light — a note nobody at the depot answered.$q$,
   '[]'::jsonb,
   $q$Says he was doing seventy and stood on the brakes; the chart agrees with him.$q$,
   $q$يقول إنه كان يسير على سبعين وأنه ضغط الفرامل بقوة؛ والمخطط يوافقه.$q$,
   $q$None. The audit would have cleared him, not exposed him.$q$,
   $q$لا دافع. الجرد كان سيثبت براءته لا العكس.$q$),

  ('5c0b0000-0000-4000-8000-000000000902', '5c0b0000-0000-4000-8000-000000000002',
   'Maher Abdel-Aal', 'ماهر عبد العال',
   'media/detective/ring-road-1808/suspects/maher.webp',
   $q$Fuel depot supervisor, twenty-two years in the yard and the only man who signs both the dipstick log and the seal sheet.$q$,
   $q$أمين مستودع الوقود، اثنتان وعشرون سنة في الساحة، والرجل الوحيد الذي يوقّع على سجل عصا القياس وورقة الأختام معًا.$q$,
   $q$Controls loading, sealing and stock for every contracted tanker, including the one that burned.$q$,
   $q$يتحكم في التحميل والأختام والمخزون لكل صهريج متعاقد، بما فيها الصهريج الذي احترق.$q$,
   $q$Built the yard's paperwork himself and knows exactly which column an auditor reads first. Bought a flat in September that his salary does not explain.$q$,
   '[]'::jsonb,
   $q$Says he left the yard at 17:20 and was at his sister's flat in Imbaba all evening.$q$,
   $q$يقول إنه غادر الساحة 17:20 وكان في شقة أخته في إمبابة طوال المساء.$q$,
   $q$A ministry audit due at nine the next morning would have found 4,100 litres missing per trip and a sealed tank that had been opened.$q$,
   $q$جرد وزاري في التاسعة من صباح الغد كان سيكشف نقص 4,100 لتر في كل رحلة وخزانًا مختومًا فُتح.$q$),

  ('5c0b0000-0000-4000-8000-000000000903', '5c0b0000-0000-4000-8000-000000000002',
   'Rania Fouad', 'رانيا فؤاد',
   'media/detective/ring-road-1808/suspects/rania.webp',
   $q$Maintenance engineer. She signed every inspection in the fleet except one, and that one is the sheet on the workshop wall.$q$,
   $q$مهندسة الصيانة. وقّعت على كل فحص في الأسطول إلا واحدًا، وهو الورقة المعلقة على حائط الورشة.$q$,
   $q$Responsible for brake and axle inspection; her stamp is the one that releases a truck back onto the road.$q$,
   $q$مسؤولة عن فحص الفرامل والمحاور؛ وختمها هو الذي يعيد الشاحنة إلى الطريق.$q$,
   $q$Refused the release on Monday, wrote the measured lining depth in her own report, and was told the truck was needed for the night shift.$q$,
   '[]'::jsonb,
   $q$Was in the workshop until 19:00 with two fitters who remember her refusing the sheet.$q$,
   $q$كانت في الورشة حتى 19:00 مع فنيَّين يتذكران رفضها توقيع الورقة.$q$,
   $q$None. Her report is the document that convicts the person who overruled her.$q$,
   $q$لا دافع. تقريرها هو المستند الذي يدين من تجاوزها.$q$),

  ('5c0b0000-0000-4000-8000-000000000904', '5c0b0000-0000-4000-8000-000000000002',
   'Hossam Roshdy', 'حسام رشدي',
   'media/detective/ring-road-1808/suspects/hossam.webp',
   $q$Twenty-nine, no fixed job, and a rented sedan with a deposit he cannot account for. He was arrested on Thursday and has been talking since.$q$,
   $q$تسعة وعشرون عامًا، بلا عمل ثابت، وسيارة مستأجرة بدفعة مقدّمة لا يستطيع تفسيرها. أُوقف الخميس وهو يتحدث منذ ذلك الحين.$q$,
   $q$Drove the car that struck the tanker's rear right corner while overtaking.$q$,
   $q$قاد السيارة التي ضربت الركن الخلفي الأيمن للصهريج أثناء التخطي.$q$,
   $q$Three rental contracts in eight months, all paid in cash by a man he describes only as "the uncle from the yard".$q$,
   '[]'::jsonb,
   $q$Admits the collision, denies the cable, and says he was told to "make it stop, not to hurt anyone".$q$,
   $q$يعترف بالاصطدام، وينكر الكابل، ويقول إنه طُلب منه أن «يوقفه، لا أن يؤذي أحدًا».$q$,
   $q$Eleven thousand pounds in cash, half before and half promised after the truck "went off the road".$q$,
   $q$أحد عشر ألف جنيه نقدًا، نصفها مقدمًا ونصفها موعود بعد أن «تخرج الشاحنة عن الطريق».$q$)
on conflict (id) do nothing;

insert into public.detective_statements
  (id, suspect_id, statement, statement_ar, truth_status, conflicting_evidence, admin_explanation, admin_explanation_ar)
values
  ('5c0b0000-0000-4000-8000-000000000911', '5c0b0000-0000-4000-8000-000000000901',
   $q$I was doing seventy and I braked the moment the car cut in. The chart will tell you, not me.$q$,
   $q$كنت أسير على سبعين وفرملت في اللحظة التي اندست فيها السيارة. المخطط سيقول لك، لا أنا.$q$,
   'TRUE', '{}'::uuid[],
   $q$The chart reads 71 km/h and nine seconds of braking; the skid marks match the distance.$q$,
   $q$المخطط يقرأ 71 كم/س وتسع ثوانٍ من الفرملة؛ وآثار الفرملة تطابق المسافة.$q$),
  ('5c0b0000-0000-4000-8000-000000000912', '5c0b0000-0000-4000-8000-000000000901',
   $q$I reported the light loads on Monday in writing. Nobody answered me.$q$,
   $q$أبلغت عن الحمولات الناقصة يوم الاثنين كتابةً. لم يردّ عليّ أحد.$q$,
   'TRUE', '{}'::uuid[],
   $q$His note is filed in the depot office, dated two days before the fire, and carries a received stamp.$q$,
   $q$مذكرته محفوظة في مكتب المستودع، بتاريخ يومين قبل الحريق، وعليها ختم استلام.$q$),
  ('5c0b0000-0000-4000-8000-000000000913', '5c0b0000-0000-4000-8000-000000000902',
   $q$The dipsticks read low when the tanks are cold. Ask any man who has worked a yard.$q$,
   $q$عصا القياس تقرأ أقل عندما تكون الخزانات باردة. اسأل أي رجل عمل في ساحة.$q$,
   'FALSE', array['5c0b0000-0000-4000-8000-000000000201','5c0b0000-0000-4000-8000-000000000202']::uuid[],
   $q$Cold fuel contracts by well under one percent, not by four thousand litres, and the drums beside his gantry are naphtha.$q$,
   $q$الوقود البارد ينكمش بأقل من واحد بالمئة، لا بأربعة آلاف لتر، والبراميل بجوار منصته نفثا.$q$),
  ('5c0b0000-0000-4000-8000-000000000914', '5c0b0000-0000-4000-8000-000000000902',
   $q$That seal number? I wrote what the clerk read to me. The box is his, not mine.$q$,
   $q$رقم الختم؟ كتبت ما قرأه عليّ الكاتب. الصندوق صندوقه لا صندوقي.$q$,
   'FALSE', array['5c0b0000-0000-4000-8000-000000000203']::uuid[],
   $q$The sheet is in his handwriting, and the clerk was off shift at 17:00 with a gate log to prove it.$q$,
   $q$الورقة بخطه، والكاتب كان خارج النوبة في 17:00 ولسجل البوابة ما يثبت ذلك.$q$),
  ('5c0b0000-0000-4000-8000-000000000915', '5c0b0000-0000-4000-8000-000000000903',
   $q$I refused to release that truck on Monday. My report says so in my own hand.$q$,
   $q$رفضت إخراج تلك الشاحنة يوم الاثنين. تقريري يقول ذلك بخط يدي.$q$,
   'TRUE', '{}'::uuid[],
   $q$Her Monday report records the lining depth, the refusal, and the instruction she was given afterwards.$q$,
   $q$تقريرها يوم الاثنين يسجّل عمق البطانة، والرفض، والتعليمات التي أُعطيت لها بعد ذلك.$q$),
  ('5c0b0000-0000-4000-8000-000000000916', '5c0b0000-0000-4000-8000-000000000903',
   $q$That stamp on the sheet is mine. The line under it is not.$q$,
   $q$ذلك الختم على الورقة ختمي. أما السطر تحته فليس لي.$q$,
   'TRUE', array['5c0b0000-0000-4000-8000-000000000401']::uuid[],
   $q$Two inks on one line: the stamp is hers, the measurement was written by someone else after she left.$q$,
   $q$حبران على سطر واحد: الختم ختمها، والقياس كتبه غيرها بعد مغادرتها.$q$),
  ('5c0b0000-0000-4000-8000-000000000917', '5c0b0000-0000-4000-8000-000000000904',
   $q$I hit the truck. I did not touch any cable, and I did not know anyone would die.$q$,
   $q$اصطدمت بالشاحنة. لم ألمس أي كابل، ولم أكن أعلم أن أحدًا سيموت.$q$,
   'INCOMPLETE', array['5c0b0000-0000-4000-8000-000000000103']::uuid[],
   $q$He admits the collision and denies the cable; the cut cable is still unexplained by him, and the camera gap is inside his approach window.$q$,
   $q$يعترف بالاصطدام وينكر الكابل؛ والكابل المقطوع ما زال بلا تفسير منه، وفجوة الكاميرا داخل نافذة اقترابه.$q$),
  ('5c0b0000-0000-4000-8000-000000000918', '5c0b0000-0000-4000-8000-000000000904',
   $q$The uncle from the yard paid the rental. He said the truck was carrying bad fuel and had to be stopped before the audit.$q$,
   $q$«العم من الساحة» دفع الإيجار. قال إن الشاحنة تحمل وقودًا فاسدًا ويجب إيقافها قبل الجرد.$q$,
   'TRUE', '{}'::uuid[],
   $q$The rental deposits trace to a cash account used by the depot supervisor's brother; the phrase matches the audit deadline.$q$,
   $q$دفعات الإيجار تعود إلى حساب نقدي يستخدمه شقيق أمين المستودع؛ والعبارة تطابق موعد الجرد.$q$)
on conflict (id) do nothing;

-- ---------------------------------------------------------------------------
-- Timeline
-- ---------------------------------------------------------------------------
insert into public.detective_timeline_events
  (id, version_id, event_key, label, label_ar, window_key, position, reveal_evidence)
values
  ('5c0b0000-0000-4000-8000-000000001201', '5c0b0000-0000-4000-8000-000000000002', 'load_sealed',
   $q$17:40 — the tanker is loaded and a seal number is written on the sheet.$q$,
   $q$17:40 — تُحمّل الشاحنة ويُكتب رقم ختم على الورقة.$q$, 'evening', 1,
   '5c0b0000-0000-4000-8000-000000000203'),
  ('5c0b0000-0000-4000-8000-000000001202', '5c0b0000-0000-4000-8000-000000000002', 'sedan_enters',
   $q$17:52 — a rented sedan enters the ring road behind the tanker.$q$,
   $q$17:52 — سيارة مستأجرة تدخل الدائري خلف الصهريج.$q$, 'evening', 2,
   '5c0b0000-0000-4000-8000-000000000303'),
  ('5c0b0000-0000-4000-8000-000000001203', '5c0b0000-0000-4000-8000-000000000002', 'camera_dark',
   $q$18:04 — camera twelve goes to static for five minutes.$q$,
   $q$18:04 — الكاميرا الثانية عشرة تتحول إلى تشويش لخمس دقائق.$q$, 'night', 3,
   '5c0b0000-0000-4000-8000-000000000302'),
  ('5c0b0000-0000-4000-8000-000000001204', '5c0b0000-0000-4000-8000-000000000002', 'brakes',
   $q$18:06:40 — the tanker brakes at 71 km/h and holds its lane.$q$,
   $q$18:06:40 — يفرمل الصهريج على سرعة 71 كم/س ويحافظ على حارته.$q$, 'night', 4,
   '5c0b0000-0000-4000-8000-000000000301'),
  ('5c0b0000-0000-4000-8000-000000001205', '5c0b0000-0000-4000-8000-000000000002', 'impact',
   $q$18:08 — the tanker strikes the barrier, the seam opens and the fuel ignites.$q$,
   $q$18:08 — يصطدم الصهريج بالحاجز، ينفتح اللحام ويشتعل الوقود.$q$, 'night', 5,
   '5c0b0000-0000-4000-8000-000000000101'),
  ('5c0b0000-0000-4000-8000-000000001206', '5c0b0000-0000-4000-8000-000000000002', 'shoes_swapped',
   $q$The next morning — new brake shoes are delivered to the workshop.$q$,
   $q$صباح اليوم التالي — يُورّد تيل فرامل جديد إلى الورشة.$q$, 'morning', 6,
   '5c0b0000-0000-4000-8000-000000000403'),
  ('5c0b0000-0000-4000-8000-000000001207', '5c0b0000-0000-4000-8000-000000000002', 'audit',
   $q$09:00 — the ministry audit begins without the truck and without its file.$q$,
   $q$09:00 — يبدأ الجرد الوزاري بلا الشاحنة وبلا ملفها.$q$, 'morning', 7, null)
on conflict (id) do nothing;

-- ---------------------------------------------------------------------------
-- Hints, one per stage
-- ---------------------------------------------------------------------------
insert into public.detective_hints
  (id, version_id, stage_id, hint_text, hint_text_ar, unlock_rule, penalty, position, level)
values
  ('5c0b0000-0000-4000-8000-000000001101', '5c0b0000-0000-4000-8000-000000000002',
   '5c0b0000-0000-4000-8000-000000000011',
   $q$Read the road as a diagram: the marks are straight, the truck is upright, and the cable's end is too clean to have burned.$q$,
   $q$اقرأ الطريق كمخطط: الآثار مستقيمة، والشاحنة واقفة، وطرف الكابل أنظف من أن يكون قد احترق.$q$,
   '{}'::jsonb, -2, 1, 2),
  ('5c0b0000-0000-4000-8000-000000001102', '5c0b0000-0000-4000-8000-000000000002',
   '5c0b0000-0000-4000-8000-000000000012',
   $q$The depot keeps two records of the same tank. Compare what was measured with what was written.$q$,
   $q$المستودع يحتفظ بسجلين للخزان نفسه. قارن ما قيس بما كُتب.$q$,
   '{}'::jsonb, -3, 2, 2),
  ('5c0b0000-0000-4000-8000-000000001103', '5c0b0000-0000-4000-8000-000000000002',
   '5c0b0000-0000-4000-8000-000000000013',
   $q$One room in this case was measuring while everyone else was talking. Use its numbers, not its memories.$q$,
   $q$غرفة واحدة في هذه القضية كانت تقيس بينما الجميع يتكلم. استخدم أرقامها لا ذكرياتها.$q$,
   '{}'::jsonb, -3, 3, 2),
  ('5c0b0000-0000-4000-8000-000000001104', '5c0b0000-0000-4000-8000-000000000002',
   '5c0b0000-0000-4000-8000-000000000014',
   $q$A signature is a claim about a measurement. Ask where the measurement went.$q$,
   $q$التوقيع ادّعاء عن قياس. اسأل أين ذهب القياس.$q$,
   '{}'::jsonb, -3, 4, 3),
  ('5c0b0000-0000-4000-8000-000000001105', '5c0b0000-0000-4000-8000-000000000002',
   '5c0b0000-0000-4000-8000-000000000015',
   $q$The mastermind is the one whose paperwork had to be finished twice: once before the fire, once after.$q$,
   $q$العقل المدبّر هو من احتاج أوراقه إلى إتمام مرتين: مرة قبل الحريق ومرة بعده.$q$,
   '{}'::jsonb, -3, 5, 3)
on conflict (id) do nothing;

-- ---------------------------------------------------------------------------
-- Solution
-- ---------------------------------------------------------------------------
insert into public.detective_solutions
  (id, version_id, public_reveal, public_reveal_ar, solution_key, alternative_hypotheses,
   educational_explanation, educational_explanation_ar)
values
  ('5c0b0000-0000-4000-8000-000000001301', '5c0b0000-0000-4000-8000-000000000002',
   $q$Maher Abdel-Aal, the depot supervisor, arranged the crash. For three trips he had siphoned about four thousand litres out of the tanker's load and topped it up with cheap naphtha, selling the diesel on. A ministry audit was due at nine the next morning, and the dipstick, the drums and the seal sheet would all have pointed at him. He paid Hossam Roshdy eleven thousand pounds to force the truck off the road: the rented sedan closed on the tanker's rear right while overtaking, and the tanker hit the barrier. Before that he cut the camera feed for five minutes, and a fallen cable was written into the file so the crash would have a cause nobody owned — the pole at the scene is merely leaning and its cable never left the air. The truck's brakes were worn past the legal limit because Maher had overruled Rania Fouad's refusal on Monday and used her stamp on a blank measurement line. Sherif El-Deeb braked at 71 km/h and held his lane; he is not the cause of anything except surviving. Nine people died because a man needed a tank destroyed before a spreadsheet was read.$q$,
   $q$ماهر عبد العال، أمين المستودع، هو من دبّر الحادث. على مدى ثلاث رحلات سحب نحو أربعة آلاف لتر من حمولة الصهريج واستبدلها بنفثا رخيصة، وباع الديزل. كان جرد وزاري مقررًا في التاسعة من صباح الغد، وكانت عصا القياس والبراميل وورقة الأختام ستشير إليه جميعًا. دفع لحسام رشدي أحد عشر ألف جنيه ليدفع الشاحنة خارج الطريق: اقتربت السيارة المستأجرة من الركن الخلفي الأيمن للصهريج أثناء التخطي، فاصطدم الصهريج بالحاجز. وقبل ذلك قطع تغذية الكاميرا خمس دقائق، واختُلق في الملف كابل ساقط ليكون للحادث سبب لا يتحمله أحد — أما العمود في الموقع فمائل فقط وكابله لم يغادر الهواء. وكانت فرامل الشاحنة متآكلة تحت الحد القانوني لأن ماهر تجاوز رفض رانيا فؤاد يوم الاثنين واستخدم ختمها على سطر قياس فارغ. أما شريف الديب فقد فرمل على 71 كم/س وحافظ على حارته؛ وهو ليس سببًا في شيء سوى أنه نجا. مات تسعة أشخاص لأن رجلًا احتاج تدمير خزان قبل أن يُقرأ جدول.$q$,
   $j${"culprit":"5c0b0000-0000-4000-8000-000000000902","final_question":"5c0b0000-0000-4000-8000-000000001012","key_evidence":["5c0b0000-0000-4000-8000-000000000201","5c0b0000-0000-4000-8000-000000000202","5c0b0000-0000-4000-8000-000000000203","5c0b0000-0000-4000-8000-000000000301"]}$j$::jsonb,
   $j$[{"en":"Sherif El-Deeb caused the crash by speeding and losing control.","ar":"شريف الديب سبب الحادث بسرعته وفقدانه السيطرة.","why_wrong_en":"The tachograph reads 71 km/h with nine seconds of braking, and the skid marks cover exactly that distance in one lane.","why_wrong_ar":"التاكوغراف يقرأ 71 كم/س مع تسع ثوانٍ من الفرملة، وآثار الفرملة تغطي تلك المسافة بالضبط في حارة واحدة."},{"en":"The fallen high-voltage cable caused the driver to lose control.","ar":"كابل الجهد العالي الساقط هو ما أفقد السائق السيطرة.","why_wrong_en":"The cable's end is clean and square with intact insulation: it was cut while dead and placed after the braking had already begun.","why_wrong_ar":"طرف الكابل نظيف ومستقيم وعزله سليم: قُطع وهو مفصول ووُضع بعد أن بدأت الفرملة بالفعل."},{"en":"Hossam Roshdy acted alone for the money.","ar":"حسام رشدي تصرف وحده من أجل المال.","why_wrong_en":"He could not have cut the camera feed, known the audit date, or paid his own deposit; the money and the instruction both come from the yard.","why_wrong_ar":"لم يكن يستطيع قطع تغذية الكاميرا ولا معرفة موعد الجرد ولا دفع مقدمه بنفسه؛ المال والتعليمات كلاهما من الساحة."}]$j$::jsonb,
   $q$Two lessons. A tachograph, a dipstick and a seal sequence are records, and records do not negotiate: they are the only witnesses that cannot be frightened. And a signature is a claim about a measurement — when the measurement is missing, the signature is the crime.$q$,
   $q$درسان. التاكوغراف وعصا القياس وتسلسل الأختام سجلات، والسجلات لا تساوم: هي الشهود الوحيدة التي لا تُخاف. والتوقيع ادّعاء عن قياس — وحين يغيب القياس، يكون التوقيع هو الجريمة.$q$)
on conflict (id) do nothing;

-- ---------------------------------------------------------------------------
-- Confrontations
-- ---------------------------------------------------------------------------
insert into public.detective_confrontations
  (id, version_id, suspect_id, evidence_id, response, response_ar, reveals_contradiction, points)
values
  ('5c0b0000-0000-4000-8000-000000001401', '5c0b0000-0000-4000-8000-000000000002',
   '5c0b0000-0000-4000-8000-000000000902', '5c0b0000-0000-4000-8000-000000000201',
   $q$A dipstick reads low in the cold. Every yard in Egypt loses a few litres a month.$q$,
   $q$عصا القياس تقرأ أقل في البرد. كل ساحة في مصر تفقد بضعة لترات شهريًا.$q$, true, 15),
  ('5c0b0000-0000-4000-8000-000000001402', '5c0b0000-0000-4000-8000-000000000002',
   '5c0b0000-0000-4000-8000-000000000902', '5c0b0000-0000-4000-8000-000000000202',
   $q$Those drums are gantry solvent. They have stood there since before you were posted here.$q$,
   $q$تلك البراميل مذيب للمنصة. واقفة هناك قبل أن تُنتدب إلى هنا.$q$, true, 15),
  ('5c0b0000-0000-4000-8000-000000001403', '5c0b0000-0000-4000-8000-000000000002',
   '5c0b0000-0000-4000-8000-000000000902', '5c0b0000-0000-4000-8000-000000000203',
   $q$Seals go missing. I sign for what the clerk hands me, nothing more.$q$,
   $q$الأختام تُفقد. أوقّع على ما يناوله الكاتب لي، لا أكثر.$q$, true, 10),
  ('5c0b0000-0000-4000-8000-000000001404', '5c0b0000-0000-4000-8000-000000000002',
   '5c0b0000-0000-4000-8000-000000000901', '5c0b0000-0000-4000-8000-000000000102',
   $q$Forty metres of my own brakes on the road. I want that measured, not remembered.$q$,
   $q$أربعون مترًا من فراملي على الطريق. أريد أن تُقاس لا أن تُتذكّر.$q$, false, 5),
  ('5c0b0000-0000-4000-8000-000000001405', '5c0b0000-0000-4000-8000-000000000002',
   '5c0b0000-0000-4000-8000-000000000901', '5c0b0000-0000-4000-8000-000000000101',
   $q$That tank passed inspection on paper the day before. Ask them how a paper inspection holds a seam.$q$,
   $q$ذلك الخزان مرّ بفحص على الورق قبل يوم. اسألهم كيف يمسك فحص ورقي بلحام.$q$, true, 15),
  ('5c0b0000-0000-4000-8000-000000001406', '5c0b0000-0000-4000-8000-000000000002',
   '5c0b0000-0000-4000-8000-000000000903', '5c0b0000-0000-4000-8000-000000000401',
   $q$That is my stamp and not my hand. I refused to sign that line on Monday and said so in writing.$q$,
   $q$هذا ختمي وليس خطي. رفضت التوقيع على ذلك السطر يوم الاثنين وقلت ذلك كتابةً.$q$, true, 20),
  ('5c0b0000-0000-4000-8000-000000001407', '5c0b0000-0000-4000-8000-000000000002',
   '5c0b0000-0000-4000-8000-000000000903', '5c0b0000-0000-4000-8000-000000000402',
   $q$I wrote the lining depth in my report. The truck went out anyway, and it was not my decision.$q$,
   $q$كتبت عمق البطانة في تقريري. وخرجت الشاحنة رغم ذلك، ولم يكن القرار قراري.$q$, true, 15),
  ('5c0b0000-0000-4000-8000-000000001408', '5c0b0000-0000-4000-8000-000000000002',
   '5c0b0000-0000-4000-8000-000000000904', '5c0b0000-0000-4000-8000-000000000303',
   $q$I was behind a truck for two exits. Half this road was behind that truck.$q$,
   $q$كنت خلف شاحنة لمخرجين. نصف هذا الطريق كان خلف تلك الشاحنة.$q$, false, 5),
  ('5c0b0000-0000-4000-8000-000000001409', '5c0b0000-0000-4000-8000-000000000002',
   '5c0b0000-0000-4000-8000-000000000904', '5c0b0000-0000-4000-8000-000000000103',
   $q$I never touched that cable. I do not climb poles for anybody.$q$,
   $q$لم ألمس ذلك الكابل. أنا لا أصعد الأعمدة لأحد.$q$, true, 10)
on conflict (id) do nothing;

commit;
