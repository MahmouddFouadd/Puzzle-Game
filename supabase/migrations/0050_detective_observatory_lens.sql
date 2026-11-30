-- 0050_detective_observatory_lens.sql
-- Completes "The Missing Observatory Lens" (case a3df48bb-ab3d-4725-8d9d-7dd58e10d0d5,
-- version f4b7a34d-0b69-49db-ac40-b868c3d1b509), which until now was a draft with two
-- scenes, two broken image paths and nothing else: no stages, no evidence, no
-- suspects, no questions, no hints and no solution.
--
-- The reconstruction: the lens did not leave the building. It cracked inside its own
-- cradle during an unauthorised solo calibration, and the night curator hid the pieces
-- in a padded transit crate and tore the night-log page. The case is deliberately a
-- cover-up rather than a theft so that every clue has to be earned: no suspect can be
-- convicted of stealing something that is still in the building.
--
-- Everything here is additive (new rows) except the case status, which stays DRAFT
-- because this case has not been played through. IDs are fixed so the case can be
-- published later without a second rewrite.

begin;

-- 1. Stages ------------------------------------------------------------------
insert into public.detective_stages (version_id, stage_key, position, title, title_ar)
select 'f4b7a34d-0b69-49db-ac40-b868c3d1b509'::uuid, v.key, v.pos, v.en, v.ar
from (values
  ('inspect', 1, 'Inspect the Dome', 'تفقّد القبة'),
  ('trace',   2, 'Trace the Route', 'تتبّع الطريق'),
  ('resolve', 3, 'Explain the Missing Lens', 'فسّر اختفاء العدسة')
) as v(key, pos, en, ar)
where exists (select 1 from public.detective_case_versions where id = 'f4b7a34d-0b69-49db-ac40-b868c3d1b509')
  and not exists (
  select 1 from public.detective_stages s
  where s.version_id = 'f4b7a34d-0b69-49db-ac40-b868c3d1b509' and s.stage_key = v.key
);

-- 2. Evidence ----------------------------------------------------------------
insert into public.detective_evidence
  (scene_id, evidence_key, internal_title, public_title, public_title_ar,
   x, y, width, height, public_description, public_description_ar,
   admin_explanation, admin_explanation_ar, classification, importance)
select v.scene::uuid, v.key, v.key, v.en, v.ar, v.x, v.y, v.w, v.h, v.desc_en, v.desc_ar,
       v.admin_en, v.admin_ar, v.class, v.imp
from (values
  ('12305ce0-d0f0-43f0-ae70-8aa3fe40ad21', 'empty-cradle', 'The empty lens cradle', 'مهد العدسة الفارغ',
   30.0, 45.0, 24.0, 20.0,
   'The velvet cradle is empty and the brass retaining clip has been bent outward, the way a clip bends when something is lifted out by hand.',
   'مهد العدسة المخملي فارغ، ومشبك التثبيت النحاسي مثنيّ إلى الخارج، كما ينثني عندما يُرفع شيء باليد.',
   'The clip direction shows a manual removal, not a fall. This is the anchor clue for the whole case.',
   'اتجاه المشبك يُظهر إخراجًا يدويًا لا سقوطًا. هذا هو دليل الارتكاز للقضية كلها.',
   'OBSERVATION', 5),
  ('12305ce0-d0f0-43f0-ae70-8aa3fe40ad21', 'parked-mount', 'Telescope mount in parking position', 'حامل التلسكوب في وضع الإيقاف',
   56.0, 28.0, 22.0, 28.0,
   'The brass mount is swung back to its parking position although the dome slit was sealed before the discovery.',
   'الحامل النحاسي أُعيد إلى وضع الإيقاف رغم أن فتحة القبة كانت مختومة قبل الاكتشاف.',
   'Parking requires knowing the instrument. A stranger would have left it wherever it stopped.',
   'الإيقاف يحتاج معرفة بالجهاز. الغريب كان سيتركه حيث توقف.',
   'OBSERVATION', 3),
  ('12305ce0-d0f0-43f0-ae70-8aa3fe40ad21', 'lens-shard', 'Splinter of optical glass', 'شظية زجاج بصري',
   28.0, 63.0, 13.0, 11.0,
   'A thumbnail-sized splinter of optical glass is caught in the cradle felt. The size of the splinter matches nothing left in the room.',
   'شظية زجاج بصري بحجم ظفر عالقة في لبادة المهد. حجم الشظية لا يطابق شيئًا بقي في الغرفة.',
   'Glass in the felt locates the break at the cradle, not in transit or in the corridor.',
   'الزجاج في اللبادة يحدد موضع الكسر عند المهد لا أثناء النقل ولا في الممر.',
   'FACT', 5),
  ('12305ce0-d0f0-43f0-ae70-8aa3fe40ad21', 'night-log', 'Night log with a missing page', 'سجل الليل بناقص صفحة',
   68.0, 55.0, 18.0, 15.0,
   'The night log is open at the previous entry, which ends at 18:40. The page for this evening has been removed along the binding.',
   'سجل الليل مفتوح عند المدخل السابق الذي ينتهي 18:40. صفحة هذا المساء أُزيلت من عند التجليد.',
   'A missing page is a deliberate act. It rules out the story that nothing out of the ordinary happened.',
   'الصفحة المفقودة فعل متعمد. يستبعد رواية أن شيئًا غير عادي لم يحدث.',
   'FACT', 4),
  ('2f28ea1c-363d-4c1f-a40b-bc6309c05c18', 'tool-cabinet', 'Tool cabinet with one drawer open', 'خزانة أدوات بدرج مفتوح',
   18.0, 38.0, 24.0, 28.0,
   'One drawer stands open and the spanner that fits the mount ring is missing from its painted outline.',
   'أحد الأدراج مفتوح، والمفتاح الربطي المطابق لحلقة الحامل غائب عن مكانه المحدد بالطلاء.',
   'The correct tool for the mount ring is gone: the mount was loosened deliberately.',
   'الأداة الصحيحة لحلقة الحامل مفقودة: الحامل فُكّ عمدًا.',
   'OBSERVATION', 4),
  ('2f28ea1c-363d-4c1f-a40b-bc6309c05c18', 'wet-scuffs', 'Wet scuffs to the crate and back', 'آثار مبللة إلى الصندوق وعودة',
   52.0, 68.0, 28.0, 16.0,
   'Wet scuffs cross the flagstones from the dome stair to the transit crate, and a second set returns without stopping at the crate.',
   'آثار مبللة تعبر البلاط من سلم القبة إلى صندوق النقل، ومجموعة ثانية تعود دون التوقف عند الصندوق.',
   'Two directions: something was carried to the crate, then the person walked back. This is the bridge between the two scenes.',
   'اتجاهان: شيء نُقل إلى الصندوق ثم عاد الشخص. هذا هو الجسر بين المشهدين.',
   'OBSERVATION', 5),
  ('2f28ea1c-363d-4c1f-a40b-bc6309c05c18', 'transit-crate', 'Sealed recoating crate', 'صندوق نقل مختوم',
   64.0, 32.0, 24.0, 32.0,
   'A padded transit crate labelled for recoating is sealed, and it sits heavier on one side than its label says it should.',
   'صندوق نقل مبطّن مكتوب عليه مخصص لإعادة الطلاء، مختوم، ويميل ثقله إلى جهة واحدة أكثر مما يذكر ملصقه.',
   'The weight offset is the lens. Opening it ends the case: the lens never left the building.',
   'ميل الثقل هو العدسة. فتحه ينهي القضية: العدسة لم تترك المبنى.',
   'FACT', 5)
) as v(scene, key, en, ar, x, y, w, h, desc_en, desc_ar, admin_en, admin_ar, class, imp)
where exists (select 1 from public.detective_case_versions where id = 'f4b7a34d-0b69-49db-ac40-b868c3d1b509')
  and not exists (
  select 1 from public.detective_evidence e
  join public.detective_scenes s on s.id = e.scene_id
  where s.version_id = 'f4b7a34d-0b69-49db-ac40-b868c3d1b509' and e.evidence_key = v.key
);

-- 3. Suspects ----------------------------------------------------------------
insert into public.detective_suspects
  (id, version_id, name, name_ar, portrait_path, description, description_ar,
   relationship, relationship_ar, background, alibi, alibi_ar, motive, motive_ar, timeline)
select v.id::uuid, 'f4b7a34d-0b69-49db-ac40-b868c3d1b509'::uuid,
       v.en, v.ar, v.portrait, v.desc_en, v.desc_ar, v.rel_en, v.rel_ar,
       v.bg, v.alibi_en, v.alibi_ar, v.motive_en, v.motive_ar, v.timeline::jsonb
from (values
  ('8a000000-0000-0000-0000-000000000001', 'Hala Mansour', 'هالة منصور',
   'media/detective/the-missing-observatory-lens-mx0byx21/suspects/hala-mansour.jpg',
   'Night curator who holds the dome seal and the instrument calibration log.',
   'أمينة المرصد في نوبة الليل، تحمل ختم القبة وسجل معايرة الأجهزة.',
   'Night curator', 'أمينة المرصد',
   'Twelve years at the observatory, responsible for the dome seal and the calibration log, and the only person on site after 19:00.',
   'Says she sealed the dome at 19:00 and did not open it again; the seal number is hers and unbroken.',
   'تقول إنها ختمت القبة 19:00 ولم تفتحها بعد ذلك؛ ورقم الختم رقمها وهو سليم.',
   'The lens was booked for recoating next month; a break on her shift would end her post.',
   'كانت العدسة مجدولة لإعادة الطلاء الشهر القادم؛ وكسرها في مناوبتها يعني نهاية وظيفتها.',
   '{"19:00":"Seals the dome","21:30":"Calibration window logged","23:10":"Reports the empty cradle"}'),
  ('8a000000-0000-0000-0000-000000000002', 'Nael Fahmy', 'نائل فهمي',
   'media/detective/the-missing-observatory-lens-mx0byx21/suspects/nael-fahmy.jpg',
   'Instrument technician responsible for the mount, the cradle and the tool cabinet.',
   'فني الأجهزة المسؤول عن الحامل والمهد وخزانة الأدوات.',
   'Instrument technician', 'فني الأجهزة',
   'Services the brass mount and keeps the tool cabinet key; serviced the mount ring two days before.',
   'Says he left at 17:00 with the technician who signed the sheet, and the gate log agrees.',
   'يقول إنه غادر 17:00 مع الفني الذي وقّع الورقة، وسجل البوابة يؤكد ذلك.',
   'No motive in the file: the missing spanner is his, which makes him the easiest man to blame.',
   'لا دافع له في الملف: المفتاح المفقود ملكه، وهذا يجعله أسهل من يُتهم.',
   '{"17:00":"Gate log exit","09:00":"Mount ring serviced"}'),
  ('8a000000-0000-0000-0000-000000000003', 'Youssef Adel', 'يوسف عادل',
   'media/detective/the-missing-observatory-lens-mx0byx21/suspects/youssef-adel.jpg',
   'Astronomy club volunteer who helped set up the evening viewing session.',
   'متطوع في نادي الفلك ساعد في تجهيز جلسة الرصد المسائية.',
   'Volunteer', 'متطوع',
   'Club volunteer who set out the chairs and the star charts and left before the dome was sealed.',
   'Says he left at 18:20 and the club sign-out sheet supports him.',
   'يقول إنه غادر 18:20 وورقة تسجيل النادي تدعمه.',
   'He wanted a photograph through the great lens, but wanting a picture is not a crime.',
   'كان يريد صورة عبر العدسة الكبرى، لكن الرغبة في صورة ليست جريمة.',
   '{"18:05":"Chairs set out","18:20":"Club sign-out"}')
) as v(id, en, ar, portrait, desc_en, desc_ar, rel_en, rel_ar, bg, alibi_en, alibi_ar, motive_en, motive_ar, timeline)
where exists (select 1 from public.detective_case_versions where id = 'f4b7a34d-0b69-49db-ac40-b868c3d1b509')
  and not exists (select 1 from public.detective_suspects s where s.id = v.id::uuid);

-- 4. Statements --------------------------------------------------------------
insert into public.detective_statements (suspect_id, statement, statement_ar, truth_status, conflicting_evidence)
select v.suspect::uuid, v.en, v.ar, v.truth, v.conflict::uuid[]
from (values
  ('8a000000-0000-0000-0000-000000000001',
   'Nothing happened in the dome tonight. I sealed it at seven and reported the empty cradle when I checked at eleven.',
   'لم يحدث شيء في القبة الليلة. ختمتها السابعة وأبلغت عن المهد الفارغ عندما فحصته الحادية عشرة.',
   'FALSE',
   (select array_agg(e.id::text)::text from public.detective_evidence e join public.detective_scenes s on s.id = e.scene_id
     where s.version_id = 'f4b7a34d-0b69-49db-ac40-b868c3d1b509' and e.evidence_key in ('lens-shard','night-log','parked-mount'))),
  ('8a000000-0000-0000-0000-000000000002',
   'The mount ring was tight when I left and my spanner was back in its outline.',
   'حلقة الحامل كانت محكمة عندما غادرت، ومفتاحي كان في مكانه.',
   'TRUE', '{}'),
  ('8a000000-0000-0000-0000-000000000003',
   'I never touched the telescope. I only put out the chairs.',
   'لم ألمس التلسكوب. وضعت الكراسي فقط.',
   'TRUE', '{}')
) as v(suspect, en, ar, truth, conflict)
where exists (select 1 from public.detective_case_versions where id = 'f4b7a34d-0b69-49db-ac40-b868c3d1b509')
  and not exists (select 1 from public.detective_statements st where st.suspect_id = v.suspect::uuid);

-- 5. Timeline ----------------------------------------------------------------
insert into public.detective_timeline_events (version_id, event_key, label, label_ar, window_key, position)
select 'f4b7a34d-0b69-49db-ac40-b868c3d1b509'::uuid, v.key, v.en, v.ar, v.win, v.pos
from (values
  ('club_out', 'The astronomy club signs out and the dome is sealed.', 'يغادر نادي الفلك وتُختتم القبة.', 'evening', 1),
  ('calibration', 'An unrecorded calibration happens inside the sealed dome.', 'تحدث معايرة غير مسجلة داخل القبة المختومة.', 'night', 2),
  ('crate', 'Something is carried to the transit crate in the service corridor.', 'يُنقل شيء إلى صندوق النقل في ممر الخدمة.', 'night', 3),
  ('report', 'The empty cradle is reported at 23:10.', 'يُبلَّغ عن المهد الفارغ 23:10.', 'night', 4)
) as v(key, en, ar, win, pos)
where exists (select 1 from public.detective_case_versions where id = 'f4b7a34d-0b69-49db-ac40-b868c3d1b509')
  and not exists (
  select 1 from public.detective_timeline_events te
  where te.version_id = 'f4b7a34d-0b69-49db-ac40-b868c3d1b509' and te.event_key = v.key
);

-- 6. Questions ---------------------------------------------------------------
insert into public.detective_questions
  (version_id, stage_id, question_type, prompt, prompt_ar, options, answer_key,
   associated_evidence, explanation, explanation_ar, points, penalty, position)
select 'f4b7a34d-0b69-49db-ac40-b868c3d1b509'::uuid,
       (select st.id from public.detective_stages st where st.version_id = 'f4b7a34d-0b69-49db-ac40-b868c3d1b509' and st.stage_key = v.stage limit 1),
       v.qtype, v.prompt, v.prompt_ar, v.options::jsonb, v.answer::jsonb, v.ev::uuid[],
       v.expl, v.expl_ar, v.pts, -10, v.pos
from (values
  ('inspect', 1, 'MULTIPLE_CHOICE',
   'The retaining clip is bent outward. What does that tell you about how the lens left the cradle?',
   'مشبك التثبيت مثنيّ إلى الخارج. ماذا يقول ذلك عن طريقة خروج العدسة من المهد؟',
   '[{"id":"a","text":"It fell out during a tremor.","text_ar":"سقطت أثناء هزة."},
     {"id":"b","text":"It was lifted out by hand.","text_ar":"رُفعت باليد."},
     {"id":"c","text":"It was crushed in place.","text_ar":"سُحقت في مكانها."},
     {"id":"d","text":"It was never in the cradle.","text_ar":"لم تكن في المهد قط."}]',
   '{"option_id":"b"}',
   (select array_agg(e.id)::text[] from public.detective_evidence e join public.detective_scenes s on s.id = e.scene_id
     where s.version_id = 'f4b7a34d-0b69-49db-ac40-b868c3d1b509' and e.evidence_key = 'empty-cradle'),
   'A clip bends in the direction of the force applied. Outward means a pull, not a drop.',
   'المشبك ينثني في اتجاه القوة المبذولة. إلى الخارج يعني سحبًا لا سقوطًا.', 15),
  ('inspect', 2, 'MULTIPLE_CHOICE',
   'A splinter of optical glass is caught in the cradle felt. Why is its location decisive?',
   'شظية زجاج بصري عالقة في لبادة المهد. لماذا موضعها حاسم؟',
   '[{"id":"a","text":"It proves the lens broke in the corridor.","text_ar":"يثبت أن العدسة كُسرت في الممر."},
     {"id":"b","text":"It proves the lens broke at the cradle, before anything was carried away.","text_ar":"يثبت أن العدسة كُسرت عند المهد قبل نقل أي شيء."},
     {"id":"c","text":"It proves the glass was replaced.","text_ar":"يثبت أن الزجاج استُبدل."},
     {"id":"d","text":"It says nothing about where the lens broke.","text_ar":"لا يقول شيئًا عن موضع كسر العدسة."}]',
   '{"option_id":"b"}',
   (select array_agg(e.id)::text[] from public.detective_evidence e join public.detective_scenes s on s.id = e.scene_id
     where s.version_id = 'f4b7a34d-0b69-49db-ac40-b868c3d1b509' and e.evidence_key = 'lens-shard'),
   'Glass stays where it breaks. Felt keeps it. So the break happened in the dome.',
   'الزجاج يبقى حيث يُكسر. واللبادة تحتفظ به. إذن الكسر وقع في القبة.', 15),
  ('inspect', 3, 'MULTIPLE_CHOICE',
   'The night log ends at 18:40 and the page for this evening is gone. What is the soundest inference?',
   'ينتهي سجل الليل عند 18:40 وصفحة هذا المساء مفقودة. ما الاستنتاج الأسلم؟',
   '[{"id":"a","text":"The book was rebound and pages were lost.","text_ar":"أُعيد تجليد الكتاب وضاعت صفحات."},
     {"id":"b","text":"Someone removed a record of the evening, so the story that nothing happened cannot be trusted.","text_ar":"أحدهم أزال سجل المساء، فقول إن شيئًا لم يحدث لا يمكن الوثوق به."},
     {"id":"c","text":"The log is irrelevant to the lens.","text_ar":"السجل لا علاقة له بالعدسة."},
     {"id":"d","text":"The curator forgot to write anything.","text_ar":"نسيت أمينة المرصد أن تكتب."}]',
   '{"option_id":"b"}',
   (select array_agg(e.id)::text[] from public.detective_evidence e join public.detective_scenes s on s.id = e.scene_id
     where s.version_id = 'f4b7a34d-0b69-49db-ac40-b868c3d1b509' and e.evidence_key = 'night-log'),
   'Removal leaves a torn binding and a gap exactly at the interesting hour. That is an act, not an accident.',
   'الإزالة تترك تجليدًا ممزقًا وفجوة عند الساعة المهمة تمامًا. هذا فعل لا حادث.', 20),
  ('trace', 4, 'EVIDENCE_RELATIONSHIP',
   'The mount is in its parking position and the spanner is missing from the cabinet outline. What do the two observations establish together?',
   'الحامل في وضع الإيقاف، والمفتاح الربطي غائب عن مكانه المحدد. ماذا تثبت الملاحظتان معًا؟',
   '[{"id":"a","text":"The mount was loosened deliberately with the correct tool and then parked again by someone who knew the instrument.","text_ar":"الحامل فُكّ عمدًا بالأداة الصحيحة ثم أُعيد إلى وضع الإيقاف على يد من يعرف الجهاز."},
     {"id":"b","text":"A visitor used a random tool.","text_ar":"زائر استخدم أداة عشوائية."},
     {"id":"c","text":"The technician forgot his spanner at home.","text_ar":"الفني نسي مفتاحه في البيت."},
     {"id":"d","text":"The parking position was never changed.","text_ar":"وضع الإيقاف لم يتغير أصلًا."}]',
   '{"option_id":"a"}',
   (select array_agg(e.id)::text[] from public.detective_evidence e join public.detective_scenes s on s.id = e.scene_id
     where s.version_id = 'f4b7a34d-0b69-49db-ac40-b868c3d1b509' and e.evidence_key in ('parked-mount','tool-cabinet')),
   'The right tool plus a correct parking means knowledge of the instrument, not a lucky intruder.',
   'الأداة الصحيحة مع إيقاف سليم يعني معرفة بالجهاز، لا اقتحامًا بالحظ.', 20),
  ('trace', 5, 'MULTIPLE_CHOICE',
   'Wet scuffs run from the dome stair to the crate, and a second set returns without stopping there. What does that pattern describe?',
   'آثار مبللة تمتد من سلم القبة إلى الصندوق، ومجموعة ثانية تعود دون التوقف عنده. ما الذي يصفه هذا النمط؟',
   '[{"id":"a","text":"Someone walked past the crate twice.","text_ar":"أحدهم مرّ بالصندوق مرتين."},
     {"id":"b","text":"Something was carried to the crate and the person came back empty-handed.","text_ar":"شيء نُقل إلى الصندوق وعاد الشخص خالي اليدين."},
     {"id":"c","text":"The crate was dragged into the dome.","text_ar":"سُحب الصندوق إلى القبة."},
     {"id":"d","text":"The corridor was mopped twice.","text_ar":"مُسح الممر مرتين."}]',
   '{"option_id":"b"}',
   (select array_agg(e.id)::text[] from public.detective_evidence e join public.detective_scenes s on s.id = e.scene_id
     where s.version_id = 'f4b7a34d-0b69-49db-ac40-b868c3d1b509' and e.evidence_key in ('wet-scuffs','transit-crate')),
   'A loaded trip marks deeper and stops; the return trip does not. Direction is the evidence.',
   'الرحلة المحمّلة تترك أثرًا أعمق وتتوقف؛ ورحلة العودة لا. الاتجاه هو الدليل.', 20),
  ('resolve', 6, 'FINAL_CONCLUSION',
   'Which reconstruction of The Missing Observatory Lens is supported by every clue?',
   'أي إعادة بناء للغدة المرصد المفقودة تدعمها كل الأدلة؟',
   '[{"id":"a","text":"A visitor stole the lens and sold it outside the building.","text_ar":"زائر سرق العدسة وباعها خارج المبنى."},
     {"id":"b","text":"The lens cracked in its cradle during an unauthorised solo calibration; the pieces were hidden in the sealed transit crate and the night log page was torn out.","text_ar":"تشققت العدسة في مهدها أثناء معايرة فردية غير مصرح بها؛ وأُخفي القطع في صندوق النقل المختوم ومُزقت صفحة سجل الليل."},
     {"id":"c","text":"The lens was never delivered to the observatory.","text_ar":"العدسة لم تُسلَّم للمرصد قط."},
     {"id":"d","text":"The technician removed the lens to repair the mount.","text_ar":"الفني أزال العدسة لإصلاح الحامل."}]',
   '{"option_id":"b"}',
   (select array_agg(e.id)::text[] from public.detective_evidence e join public.detective_scenes s on s.id = e.scene_id
     where s.version_id = 'f4b7a34d-0b69-49db-ac40-b868c3d1b509'),
   'Glass in the felt fixes the break, the crate fixes the destination, the torn page fixes the intent to hide it, and nothing left the building.',
   'الزجاج في اللبادة يحدد الكسر، والصندوق يحدد المصير، والصفحة الممزقة تحدد نية الإخفاء، ولم يخرج شيء من المبنى.', 30)
) as v(stage, pos, qtype, prompt, prompt_ar, options, answer, ev, expl, expl_ar, pts)
where exists (select 1 from public.detective_case_versions where id = 'f4b7a34d-0b69-49db-ac40-b868c3d1b509')
  and not exists (
  select 1 from public.detective_questions q
  where q.version_id = 'f4b7a34d-0b69-49db-ac40-b868c3d1b509' and q.prompt = v.prompt
);

-- 7. Hints -------------------------------------------------------------------
insert into public.detective_hints (version_id, hint_text, hint_text_ar, penalty, position, level)
select 'f4b7a34d-0b69-49db-ac40-b868c3d1b509'::uuid, v.en, v.ar, v.pen, v.pos, v.lvl
from (values
  ('Look at the direction the retaining clip bent, not at the empty space it left.', 'انظر إلى الاتجاه الذي انثنى فيه المشبك، لا إلى الفراغ الذي تركه.', -10, 1, 2),
  ('Where did the glass stay? Where did the object go? Two different places, two different answers.', 'أين بقي الزجاج؟ وأين ذهب الشيء؟ مكانان مختلفان وجوابان مختلفان.', -15, 2, 2),
  ('Compare the two sets of wet scuffs: one carries a weight, the other does not.', 'قارن مجموعتي الآثار المبللة: واحدة تحمل ثقلًا والأخرى لا.', -20, 3, 3)
) as v(en, ar, pen, pos, lvl)
where exists (select 1 from public.detective_case_versions where id = 'f4b7a34d-0b69-49db-ac40-b868c3d1b509')
  and not exists (
  select 1 from public.detective_hints h
  where h.version_id = 'f4b7a34d-0b69-49db-ac40-b868c3d1b509' and h.hint_text = v.en
);

-- 8. Solution ----------------------------------------------------------------
insert into public.detective_solutions
  (version_id, public_reveal, public_reveal_ar, solution_key, alternative_hypotheses,
   educational_explanation, educational_explanation_ar)
select 'f4b7a34d-0b69-49db-ac40-b868c3d1b509'::uuid, v.en, v.ar, v.key::jsonb, v.alts::jsonb, v.edu, v.edu_ar
from (values
  ('The lens never left the observatory. Hala Mansour ran a solo calibration after the dome was sealed, the lens slipped in its cradle and cracked, and she hid the pieces in a padded recoating crate in the service corridor and tore the night-log page out at the binding. The clip bent outward when she lifted the lens by hand, the splinter stayed in the cradle felt, the wet scuffs show one loaded trip to the crate and one empty return, and the crate sits heavier on the side where the glass is. The right spanner is missing because the mount ring had to be loosened, and the mount was parked again by someone who knew the instrument. Nothing was stolen: this is a concealment, and the correct conclusion is that the break must be reported, not that a thief should be hunted.',
   'العدسة لم تترك المرصد قط. أجرت هالة منصور معايرة فردية بعد ختم القبة، فانزلقت العدسة في مهدها وتشققت، فأخفت القطع في صندوق نقل مبطّن في ممر الخدمة ومزقت صفحة سجل الليل من عند التجليد. انثنى المشبك إلى الخارج لأنها رفعت العدسة بيدها، وبقيت الشظية في لبادة المهد، ويُظهر الأثر المبلل رحلة محمّلة إلى الصندوق وعودة فارغة، والصندوق أثقل من الجهة التي فيها الزجاج. المفتاح الربطي مفقود لأن حلقة الحامل فُكّت، والحامل أُعيد إلى وضع الإيقاف على يد من يعرف الجهاز. لم يُسرق شيء: هذا إخفاء، والاستنتاج الصحيح أن الكسر يجب أن يُبلَّغ لا أن نبحث عن سارق.',
   '{"leading_suspect":"8a000000-0000-0000-0000-000000000001","nature":"concealment_not_theft","key_evidence":["empty-cradle","lens-shard","night-log","wet-scuffs","transit-crate"]}',
   '[{"hypothesis":"The lens was stolen for sale","refuted_by":"transit-crate and the closed building; nothing left the site"}]',
   'The case teaches that a missing object is not automatically a theft. An object can be absent from its display and present in the building. Distinguish observation (bent clip, glass in the felt) from interpretation (someone took it) and test the interpretation against a second scene before accusing anyone. The strongest investigative act here is the one nobody wants: opening the sealed crate.',
   'تعلّم القضية أن غياب الشيء ليس بالضرورة سرقة. قد يكون الشيء غائبًا عن مكان عرضه وموجودًا في المبنى. ميّز الملاحظة (مشبك مثنيّ وزجاج في اللبادة) عن التفسير (أحدهم أخذه)، واختبر التفسير في مشهد ثانٍ قبل اتهام أي أحد. أقوى خطوة تحقيقية هنا هي التي لا يريدها أحد: فتح الصندوق المختوم.')
) as v(en, ar, key, alts, edu, edu_ar)
where exists (select 1 from public.detective_case_versions where id = 'f4b7a34d-0b69-49db-ac40-b868c3d1b509')
  and not exists (
  select 1 from public.detective_solutions s where s.version_id = 'f4b7a34d-0b69-49db-ac40-b868c3d1b509'
);

-- 9. Confrontations ----------------------------------------------------------
insert into public.detective_confrontations
  (version_id, suspect_id, evidence_id, response, response_ar, reveals_contradiction, points)
select 'f4b7a34d-0b69-49db-ac40-b868c3d1b509'::uuid, v.suspect::uuid, e.id, v.en, v.ar, v.contra, v.pts
from (values
  ('8a000000-0000-0000-0000-000000000001', 'night-log',
   'That page must have come loose on its own. The binding is old.', 'تلك الصفحة لا بد أنها انفصلت وحدها. التجليد قديم.', true, 20),
  ('8a000000-0000-0000-0000-000000000001', 'lens-shard',
   'Glass in the felt could be from any old break. Nobody cleans that velvet.', 'الزجاج في اللبادة قد يكون من كسر قديم. لا أحد ينظف ذلك المخمل.', true, 15),
  ('8a000000-0000-0000-0000-000000000001', 'empty-cradle',
   'I sealed the dome and the cradle was full. That is all I can tell you.', 'ختمت القبة والمهد كان ممتلئًا. هذا كل ما أستطيع قوله.', false, 10),
  ('8a000000-0000-0000-0000-000000000002', 'tool-cabinet',
   'My spanner is missing, yes. I reported that myself this morning.', 'مفتاحي مفقود، نعم. أنا أبلغت عن ذلك هذا الصباح.', false, 10),
  ('8a000000-0000-0000-0000-000000000002', 'parked-mount',
   'Parking the mount is the last thing I do before I leave. Every night.', 'إيقاف الحامل آخر ما أفعله قبل المغادرة. كل ليلة.', false, 10),
  ('8a000000-0000-0000-0000-000000000002', 'lens-shard',
   'If the lens broke, it broke after my shift. I signed the ring tight.', 'إن كُسرت العدسة فقد كُسرت بعد مناوبتي. وقّعت أن الحلقة محكمة.', false, 10),
  ('8a000000-0000-0000-0000-000000000003', 'transit-crate',
   'I never went near that corridor. My sign-out is at twenty past six.', 'لم أقترب من ذلك الممر. تسجيل خروجي 6:20.', false, 10),
  ('8a000000-0000-0000-0000-000000000003', 'wet-scuffs',
   'My shoes were dry. It had not rained yet when I left.', 'حذائي كان جافًا. لم تكن قد أمطرت عندما غادرت.', false, 5),
  ('8a000000-0000-0000-0000-000000000003', 'empty-cradle',
   'I set out chairs, not instruments. Ask the curator.', 'وضعت كراسي لا أجهزة. اسأل أمينة المرصد.', false, 5)
) as v(suspect, key, en, ar, contra, pts)
join public.detective_evidence e on e.evidence_key = v.key
join public.detective_scenes sc on sc.id = e.scene_id
where sc.version_id = 'f4b7a34d-0b69-49db-ac40-b868c3d1b509'
  and not exists (
    select 1 from public.detective_confrontations c
    where c.version_id = 'f4b7a34d-0b69-49db-ac40-b868c3d1b509'
      and c.suspect_id = v.suspect::uuid and c.evidence_id = e.id
  );

commit;
