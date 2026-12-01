-- Evidence visual audit (0056): overview counters, atomic commit, optimistic concurrency,
-- duplicate-batch protection, coordinate validation, image replacement, review trail and
-- administrator-only access.
--
-- Self-contained: creates its own DRAFT case, scene and evidence rows with fixed UUIDs, so it can
-- run after run_detective.sh has seeded the packs (or alone on a migrated database). It never
-- publishes a case and never touches real content.
do $$
declare
  A constant uuid := '7a000000-0000-4000-8000-0000000000a1';   -- administrator
  P constant uuid := '7b000000-0000-4000-8000-0000000000b1';   -- player (no story.manage)
  C constant uuid := '7c000000-0000-4000-8000-0000000000c1';
  V constant uuid := '7c000000-0000-4000-8000-0000000000c2';
  S constant uuid := '7c000000-0000-4000-8000-0000000000c3';
  E1 constant uuid := '7c000000-0000-4000-8000-0000000000c4';
  E2 constant uuid := '7c000000-0000-4000-8000-0000000000c5';
  B1 constant uuid := '7d000000-0000-4000-8000-0000000000b1';
  B2 constant uuid := '7d000000-0000-4000-8000-0000000000b2';
  B3 constant uuid := '7d000000-0000-4000-8000-0000000000b3';
  B4 constant uuid := '7d000000-0000-4000-8000-0000000000b4';
  B5 constant uuid := '7d000000-0000-4000-8000-0000000000b5';
  B6 constant uuid := '7d000000-0000-4000-8000-0000000000b6';
  B7 constant uuid := '7d000000-0000-4000-8000-0000000000b7';
  E3 constant uuid := '7c000000-0000-4000-8000-0000000000c6';   -- temporary third item on S
  CROSS_CASE constant uuid := '7c000000-0000-4000-8000-0000000000d1';
  CROSS_VERSION constant uuid := '7c000000-0000-4000-8000-0000000000d2';
  CROSS_SCENE constant uuid := '7c000000-0000-4000-8000-0000000000d3';
  FOREIGN_EVIDENCE constant uuid := '7c000000-0000-4000-8000-0000000000d4';
  OLD_IMAGE constant text := 'media/detective/audit/scene-old.webp';
  NEW_IMAGE constant text := 'media/detective/audit/scene-new.webp';
  r jsonb;
  n numeric;
  m int;
  img text;
begin
  insert into auth.users(id, email) values (A, 'audit-admin@test.local'), (P, 'audit-player@test.local')
    on conflict (id) do nothing;
  insert into user_roles(user_id, role) values (A, 'SUPER_ADMIN'), (P, 'PLAYER') on conflict do nothing;

  delete from public.detective_evidence_audit where case_id = C;
  delete from public.detective_audit_batches where case_id = C;
  delete from public.detective_cases where id = C;

  insert into public.detective_cases(id, slug, title, title_ar, status, created_by)
    values (C, 'visual-audit-fixture', 'Visual audit fixture', 'قضية مراجعة', 'DRAFT', A);
  insert into public.detective_case_versions(id, case_id, version_number, status, created_by)
    values (V, C, 1, 'DRAFT', A);
  insert into public.detective_scenes(id, version_id, position, title, title_ar, image_path)
    values (S, V, 1, 'Audit scene', 'مشهد المراجعة', OLD_IMAGE);
  insert into public.detective_evidence(id, scene_id, evidence_key, internal_title, public_title, public_title_ar,
      x, y, width, height, public_description, public_description_ar)
    values (E1, S, 'knife', 'Knife', 'Knife', 'سكين', 10, 10, 10, 10, 'A stained knife', 'سكين عليها بقعة'),
           (E2, S, 'towel', 'Towel', 'Towel', 'فوطة', 40, 40, 10, 10, 'A dropped towel', 'فوطة على الأرض');

  perform set_config('app.uid', A::text, false);

  -- ------------------------------------------------------------------ overview
  r := public.detective_audit_overview();
  select (x->>'evidence_count')::int into m from jsonb_array_elements(r) x where x->>'case_id' = C::text;
  if m is null or m <> 2 then raise exception 'FAIL overview did not list the fixture evidence (%)', m; end if;
  select (x->>'scene_count')::int into m from jsonb_array_elements(r) x where x->>'case_id' = C::text;
  if m <> 1 then raise exception 'FAIL overview scene_count %', m; end if;
  select (x->>'valid_regions')::int into m from jsonb_array_elements(r) x where x->>'case_id' = C::text;
  if m <> 2 then raise exception 'FAIL overview valid_regions %', m; end if;
  select (x->>'needs_review')::int into m from jsonb_array_elements(r) x where x->>'case_id' = C::text;
  if m <> 2 then raise exception 'FAIL overview needs_review %', m; end if;
  select (x->>'reviewed')::int into m from jsonb_array_elements(r) x where x->>'case_id' = C::text;
  if m <> 0 then raise exception 'FAIL overview reviewed before any commit %', m; end if;
  raise notice 'ok overview counts every evidence item as waiting for review';

  -- ------------------------------------------------------------------ successful commit
  r := public.detective_audit_commit(C, S, B1, null, jsonb_build_array(
    jsonb_build_object('evidence_id', E1, 'old_x', 10, 'old_y', 10, 'old_width', 10, 'old_height', 10,
                       'x', 20, 'y', 12, 'width', 10, 'height', 8, 'status', 'CORRECTED', 'note', 'moved onto the blade',
                       'old_image_path', OLD_IMAGE),
    jsonb_build_object('evidence_id', E2, 'old_x', 40, 'old_y', 40, 'old_width', 10, 'old_height', 10,
                       'x', 40, 'y', 40, 'width', 10, 'height', 10, 'status', 'CORRECT', 'note', null,
                       'old_image_path', OLD_IMAGE)));
  if (r->>'duplicate')::boolean then raise exception 'FAIL first commit reported duplicate'; end if;
  if (r->>'items')::int <> 2 then raise exception 'FAIL commit items %', r->>'items'; end if;
  if (r->>'updated')::int <> 1 then raise exception 'FAIL commit updated %', r->>'updated'; end if;

  select x into n from public.detective_evidence where id = E1;
  if n <> 20 then raise exception 'FAIL corrected x was not stored (%)', n; end if;
  select height into n from public.detective_evidence where id = E1;
  if n <> 8 then raise exception 'FAIL corrected height was not stored (%)', n; end if;
  select count(*) into m from public.detective_evidence_reviews where case_id = C;
  if m <> 2 then raise exception 'FAIL review rows after commit %', m; end if;
  select count(*) into m from public.detective_evidence_audit where case_id = C;
  if m <> 2 then raise exception 'FAIL audit rows after commit %', m; end if;
  select count(*) into m from public.detective_evidence_audit
    where case_id = C and (old_x <> 10 or new_x <> 20 or old_image_path <> OLD_IMAGE or admin_id <> A);
  if m <> 1 then raise exception 'FAIL audit trail did not record old/new coordinates and the administrator'; end if;
  raise notice 'ok commit updates coordinates and writes one audit row per reviewed item';

  select (x->>'reviewed')::int into m from jsonb_array_elements(public.detective_audit_overview()) x where x->>'case_id' = C::text;
  if m <> 2 then raise exception 'FAIL overview reviewed after commit %', m; end if;
  select (x->>'needs_review')::int into m from jsonb_array_elements(public.detective_audit_overview()) x where x->>'case_id' = C::text;
  if m <> 0 then raise exception 'FAIL overview needs_review after review %', m; end if;
  select (x->>'corrected')::int into m from jsonb_array_elements(public.detective_audit_overview()) x where x->>'case_id' = C::text;
  if m <> 1 then raise exception 'FAIL overview corrected %', m; end if;
  raise notice 'ok overview reflects the current review state';

  -- ------------------------------------------------------------------ duplicate batch
  r := public.detective_audit_commit(C, S, B1, null, jsonb_build_array(
    jsonb_build_object('evidence_id', E2, 'old_x', 40, 'old_y', 40, 'old_width', 10, 'old_height', 10,
                       'x', 40, 'y', 40, 'width', 10, 'height', 10, 'status', 'CORRECT', 'note', null,
                       'old_image_path', OLD_IMAGE)));
  if not (r->>'duplicate')::boolean then raise exception 'FAIL replaying the same batch was not refused as duplicate'; end if;
  select count(*) into m from public.detective_evidence_audit where batch_id = B1;
  if m <> 2 then raise exception 'FAIL duplicate commit appended extra audit rows (%)', m; end if;
  raise notice 'ok a repeated batch id is idempotent and never audits twice';

  -- ------------------------------------------------------------------ optimistic concurrency
  begin
    perform public.detective_audit_commit(C, S, B2, null, jsonb_build_array(
      jsonb_build_object('evidence_id', E1, 'old_x', 10, 'old_y', 10, 'old_width', 10, 'old_height', 10,
                         'x', 30, 'y', 10, 'width', 10, 'height', 10, 'status', 'CORRECTED', 'note', null,
                         'old_image_path', OLD_IMAGE)));
    raise exception 'FAIL stale coordinates were accepted';
  exception when others then
    if sqlerrm <> 'audit_stale' then raise; end if;
  end;
  select x into n from public.detective_evidence where id = E1;
  if n <> 20 then raise exception 'FAIL a refused commit changed coordinates (%)', n; end if;
  select count(*) into m from public.detective_evidence_audit where batch_id = B2;
  if m <> 0 then raise exception 'FAIL a refused commit left audit rows'; end if;
  raise notice 'ok a stale review is refused and writes nothing';

  -- ------------------------------------------------------------------ null / missing old coordinates
  -- A JSON null (or an omitted key) reaches the function as SQL NULL. If it were allowed through,
  -- "round(current, 3) <> round(NULL, 3)" is NULL and the OR chain never becomes true, so the
  -- stale check in step 6 would be skipped. Every field is rejected before that comparison, and
  -- nothing is written.
  declare
    v_fields constant text[] := array['old_x','old_y','old_width','old_height'];
    v_field text;
    v_mode text;
    v_item jsonb;
    v_before int;
    v_after int;
    v_x numeric;
    v_y numeric;
  begin
    foreach v_field in array v_fields loop
      foreach v_mode in array array['missing','null'] loop
        v_item := jsonb_build_object(
          'evidence_id', E1, 'old_x', 20, 'old_y', 12, 'old_width', 10, 'old_height', 8,
          'x', 50, 'y', 50, 'width', 10, 'height', 10, 'status', 'CORRECTED', 'note', null,
          'old_image_path', OLD_IMAGE);
        if v_mode = 'missing' then
          v_item := v_item - v_field;
        else
          v_item := jsonb_set(v_item, array[v_field], 'null'::jsonb);
        end if;

        select count(*) into v_before from public.detective_evidence_audit where case_id = C;
        begin
          perform public.detective_audit_commit(C, S, gen_random_uuid(), null, jsonb_build_array(v_item));
          raise exception 'FAIL a % old % was accepted', v_mode, v_field;
        exception when others then
          if sqlerrm <> 'audit_item_invalid' then raise; end if;
        end;
        select count(*) into v_after from public.detective_evidence_audit where case_id = C;
        if v_after <> v_before then raise exception 'FAIL a % old % wrote an audit row', v_mode, v_field; end if;
        select x, y into v_x, v_y from public.detective_evidence where id = E1;
        if v_x <> 20 or v_y <> 12 then
          raise exception 'FAIL a % old % changed the hotspot to %,%', v_mode, v_field, v_x, v_y;
        end if;
        raise notice 'ok a % old % is rejected as audit_item_invalid', v_mode, v_field;
      end loop;
    end loop;
    raise notice 'ok every missing or null old coordinate is refused before the stale comparison';
  end;

  -- ------------------------------------------------------------------ validation and atomicity
  begin
    perform public.detective_audit_commit(C, S, B3, NEW_IMAGE, jsonb_build_array(
      jsonb_build_object('evidence_id', E1, 'old_x', 20, 'old_y', 12, 'old_width', 10, 'old_height', 8,
                         'x', 95, 'y', 12, 'width', 10, 'height', 8, 'status', 'CORRECTED', 'note', null,
                         'old_image_path', OLD_IMAGE),
      jsonb_build_object('evidence_id', E2, 'old_x', 40, 'old_y', 40, 'old_width', 10, 'old_height', 10,
                         'x', 40, 'y', 40, 'width', 10, 'height', 10, 'status', 'CORRECT', 'note', null,
                         'old_image_path', OLD_IMAGE)));
    raise exception 'FAIL an out-of-bounds hotspot was accepted';
  exception when others then
    if sqlerrm <> 'audit_out_of_bounds' then raise; end if;
  end;
  select image_path into img from public.detective_scenes where id = S;
  if img <> OLD_IMAGE then raise exception 'FAIL image changed even though the commit failed (%)', img; end if;
  select count(*) into m from public.detective_audit_batches where batch_id = B3;
  if m <> 0 then raise exception 'FAIL a failed commit left a batch row'; end if;
  raise notice 'ok out-of-bounds coordinates are refused and the image change rolls back atomically';

  begin
    perform public.detective_audit_commit(C, S, B4, null, jsonb_build_array(
      jsonb_build_object('evidence_id', E1, 'old_x', 20, 'old_y', 12, 'old_width', 10, 'old_height', 8,
                         'x', 30, 'y', 12, 'width', 10, 'height', 8, 'status', 'CORRECT', 'note', null,
                         'old_image_path', OLD_IMAGE)));
    raise exception 'FAIL a moved hotspot was accepted without CORRECTED';
  exception when others then
    if sqlerrm <> 'audit_status_conflict' then raise; end if;
  end;
  raise notice 'ok moving a hotspot requires the corrected status';

  begin
    perform public.detective_audit_commit(C, S, B5, null, jsonb_build_array(
      jsonb_build_object('evidence_id', E2, 'old_x', 40, 'old_y', 40, 'old_width', 10, 'old_height', 10,
                         'x', 40, 'y', 40, 'width', 10, 'height', 10, 'status', 'NOT_VISIBLE_IN_IMAGE', 'note', '  ',
                         'old_image_path', OLD_IMAGE)));
    raise exception 'FAIL a not-visible status without a note was accepted';
  exception when others then
    if sqlerrm <> 'audit_note_required' then raise; end if;
  end;
  r := public.detective_audit_commit(C, S, B5, null, jsonb_build_array(
    jsonb_build_object('evidence_id', E2, 'old_x', 40, 'old_y', 40, 'old_width', 10, 'old_height', 10,
                       'x', 40, 'y', 40, 'width', 10, 'height', 10, 'status', 'NOT_VISIBLE_IN_IMAGE',
                       'note', 'the towel is cropped out of frame', 'old_image_path', OLD_IMAGE)));
  if (r->>'updated')::int <> 0 then raise exception 'FAIL an invisible object moved its hotspot'; end if;
  select (x->>'not_visible')::int into m from jsonb_array_elements(public.detective_audit_overview()) x where x->>'case_id' = C::text;
  if m <> 1 then raise exception 'FAIL overview not_visible %', m; end if;
  raise notice 'ok an invisible object is marked without inventing a new hotspot position';

  -- ------------------------------------------------------------------ image replacement
  -- The RPC stamps every review in the batch with the new image, so a partial batch would approve
  -- evidence the reviewer skipped. It must be refused before the scene row or any review is written.
  declare
    v_batches_before int;
    v_reviews_before int;
    v_audit_before int;
    v_batches_md5 text;
    v_reviews_md5 text;
    v_audit_md5 text;
  begin
    select count(*) into v_batches_before from public.detective_audit_batches where case_id = C;
    select count(*) into v_reviews_before from public.detective_evidence_reviews where case_id = C;
    select count(*) into v_audit_before from public.detective_evidence_audit where case_id = C;
    select md5(coalesce(string_agg(doc, '|' order by doc), '')) into v_batches_md5
      from (select to_jsonb(bt)::text as doc from public.detective_audit_batches bt where bt.case_id = C) q;
    select md5(coalesce(string_agg(doc, '|' order by doc), '')) into v_reviews_md5
      from (select to_jsonb(rv)::text as doc from public.detective_evidence_reviews rv where rv.case_id = C) q;
    select md5(coalesce(string_agg(doc, '|' order by doc), '')) into v_audit_md5
      from (select to_jsonb(au)::text as doc from public.detective_evidence_audit au where au.case_id = C) q;
    begin
      perform public.detective_audit_commit(C, S, gen_random_uuid(), NEW_IMAGE, jsonb_build_array(
        jsonb_build_object('evidence_id', E1, 'old_x', 20, 'old_y', 12, 'old_width', 10, 'old_height', 8,
                           'x', 22, 'y', 14, 'width', 9, 'height', 8, 'status', 'CORRECTED', 'note', 're-placed on the new art',
                           'old_image_path', OLD_IMAGE)));
      raise exception 'FAIL a partial image replacement was accepted';
    exception when others then
      if sqlerrm <> 'audit_image_replacement_incomplete' then raise; end if;
    end;
    select image_path into img from public.detective_scenes where id = S;
    if img <> OLD_IMAGE then raise exception 'FAIL a refused image replacement still changed the scene image (%)', img; end if;
    select count(*) into m from public.detective_audit_batches where case_id = C;
    if m <> v_batches_before then raise exception 'FAIL a refused image replacement left a batch row'; end if;
    select count(*) into m from public.detective_evidence_reviews where case_id = C;
    if m <> v_reviews_before then raise exception 'FAIL a refused image replacement wrote a review'; end if;
    select count(*) into m from public.detective_evidence_audit where case_id = C;
    if m <> v_audit_before then raise exception 'FAIL a refused image replacement wrote an audit row'; end if;
    if (select md5(coalesce(string_agg(doc, '|' order by doc), '')) from
          (select to_jsonb(bt)::text as doc from public.detective_audit_batches bt where bt.case_id = C) q) <> v_batches_md5 then
      raise exception 'FAIL a refused image replacement changed a batch row';
    end if;
    if (select md5(coalesce(string_agg(doc, '|' order by doc), '')) from
          (select to_jsonb(rv)::text as doc from public.detective_evidence_reviews rv where rv.case_id = C) q) <> v_reviews_md5 then
      raise exception 'FAIL a refused image replacement changed a review row';
    end if;
    if (select md5(coalesce(string_agg(doc, '|' order by doc), '')) from
          (select to_jsonb(au)::text as doc from public.detective_evidence_audit au where au.case_id = C) q) <> v_audit_md5 then
      raise exception 'FAIL a refused image replacement changed an audit row';
    end if;
    select x into n from public.detective_evidence where id = E1;
    if n <> 20 then raise exception 'FAIL a refused image replacement moved a hotspot (%)', n; end if;
    raise notice 'ok a partial image replacement is refused and writes nothing';
  end;

  -- A complete replacement payload with one repeated evidence id has the right DISTINCT count but
  -- would apply that item twice. It must be refused up front, before any write.
  declare
    v_batches_before int;
    v_reviews_before int;
    v_audit_before int;
    v_batches_md5 text;
    v_reviews_md5 text;
    v_audit_md5 text;
    v_e1_before numeric;
    v_e2_before numeric;
  begin
    select count(*) into v_batches_before from public.detective_audit_batches where case_id = C;
    select count(*) into v_reviews_before from public.detective_evidence_reviews where case_id = C;
    select count(*) into v_audit_before from public.detective_evidence_audit where case_id = C;
    select md5(coalesce(string_agg(doc, '|' order by doc), '')) into v_batches_md5
      from (select to_jsonb(bt)::text as doc from public.detective_audit_batches bt where bt.case_id = C) q;
    select md5(coalesce(string_agg(doc, '|' order by doc), '')) into v_reviews_md5
      from (select to_jsonb(rv)::text as doc from public.detective_evidence_reviews rv where rv.case_id = C) q;
    select md5(coalesce(string_agg(doc, '|' order by doc), '')) into v_audit_md5
      from (select to_jsonb(au)::text as doc from public.detective_evidence_audit au where au.case_id = C) q;
    select x into v_e1_before from public.detective_evidence where id = E1;
    select x into v_e2_before from public.detective_evidence where id = E2;
    begin
      perform public.detective_audit_commit(C, S, gen_random_uuid(), NEW_IMAGE, jsonb_build_array(
        jsonb_build_object('evidence_id', E1, 'old_x', 20, 'old_y', 12, 'old_width', 10, 'old_height', 8,
                           'x', 20, 'y', 12, 'width', 10, 'height', 8, 'status', 'CORRECT', 'note', null,
                           'old_image_path', OLD_IMAGE),
        jsonb_build_object('evidence_id', E2, 'old_x', 40, 'old_y', 40, 'old_width', 10, 'old_height', 10,
                           'x', 40, 'y', 40, 'width', 10, 'height', 10, 'status', 'CORRECT', 'note', null,
                           'old_image_path', OLD_IMAGE),
        jsonb_build_object('evidence_id', E2, 'old_x', 40, 'old_y', 40, 'old_width', 10, 'old_height', 10,
                           'x', 40, 'y', 40, 'width', 10, 'height', 10, 'status', 'CORRECT', 'note', null,
                           'old_image_path', OLD_IMAGE)));
      raise exception 'FAIL a payload with a duplicate evidence id was accepted';
    exception when others then
      if sqlerrm <> 'audit_items_duplicate' then raise; end if;
    end;
    select image_path into img from public.detective_scenes where id = S;
    if img <> OLD_IMAGE then raise exception 'FAIL a duplicate-id payload changed the scene image (%)', img; end if;
    select count(*) into m from public.detective_audit_batches where case_id = C;
    if m <> v_batches_before then raise exception 'FAIL a duplicate-id payload left a batch row'; end if;
    select count(*) into m from public.detective_evidence_reviews where case_id = C;
    if m <> v_reviews_before then raise exception 'FAIL a duplicate-id payload wrote a review'; end if;
    select count(*) into m from public.detective_evidence_audit where case_id = C;
    if m <> v_audit_before then raise exception 'FAIL a duplicate-id payload wrote an audit row'; end if;
    if (select md5(coalesce(string_agg(doc, '|' order by doc), '')) from
          (select to_jsonb(bt)::text as doc from public.detective_audit_batches bt where bt.case_id = C) q) <> v_batches_md5 then
      raise exception 'FAIL a duplicate-id payload changed a batch row';
    end if;
    if (select md5(coalesce(string_agg(doc, '|' order by doc), '')) from
          (select to_jsonb(rv)::text as doc from public.detective_evidence_reviews rv where rv.case_id = C) q) <> v_reviews_md5 then
      raise exception 'FAIL a duplicate-id payload changed a review row';
    end if;
    if (select md5(coalesce(string_agg(doc, '|' order by doc), '')) from
          (select to_jsonb(au)::text as doc from public.detective_evidence_audit au where au.case_id = C) q) <> v_audit_md5 then
      raise exception 'FAIL a duplicate-id payload changed an audit row';
    end if;
    if (select x from public.detective_evidence where id = E1) <> v_e1_before
       or (select x from public.detective_evidence where id = E2) <> v_e2_before then
      raise exception 'FAIL a duplicate-id payload moved a hotspot';
    end if;
    raise notice 'ok a complete payload with a duplicate evidence id is refused and writes nothing';
  end;

  -- A payload may carry the right number of distinct ids while one of them belongs to another
  -- scene. The completeness guard cannot see that, so the per-item lookup must refuse it with
  -- audit_evidence_not_found, rolling back the scene image and every write attempted before it.
  declare
    v_batches_md5 text;
    v_reviews_md5 text;
    v_audit_md5 text;
    v_e1_before numeric;
    v_e2_before numeric;
    v_e3_before numeric;
    v_foreign_before numeric;
  begin
    insert into public.detective_cases(id, slug, title, title_ar, status, created_by)
      values (CROSS_CASE, 'visual-audit-cross-fixture', 'Cross-scene fixture', 'قضية مشهد آخر', 'DRAFT', A);
    insert into public.detective_case_versions(id, case_id, version_number, status, created_by)
      values (CROSS_VERSION, CROSS_CASE, 1, 'DRAFT', A);
    insert into public.detective_scenes(id, version_id, position, title, title_ar, image_path)
      values (CROSS_SCENE, CROSS_VERSION, 1, 'Other scene', 'مشهد آخر', 'media/detective/audit/other.webp');
    insert into public.detective_evidence(id, scene_id, evidence_key, internal_title, public_title, public_title_ar,
        x, y, width, height)
      values (FOREIGN_EVIDENCE, CROSS_SCENE, 'foreign', 'Foreign', 'Foreign', 'دليل خارجي', 30, 30, 10, 10);
    -- A third item keeps the payload length equal to the scene count, so the request passes the
    -- duplicate and completeness guards and reaches the ownership lookup.
    insert into public.detective_evidence(id, scene_id, evidence_key, internal_title, public_title, public_title_ar,
        x, y, width, height)
      values (E3, S, 'cross_guard', 'Guard', 'Guard', 'حارس', 60, 60, 10, 10);

    select md5(coalesce(string_agg(doc, '|' order by doc), '')) into v_batches_md5
      from (select to_jsonb(bt)::text as doc from public.detective_audit_batches bt where bt.case_id = C) q;
    select md5(coalesce(string_agg(doc, '|' order by doc), '')) into v_reviews_md5
      from (select to_jsonb(rv)::text as doc from public.detective_evidence_reviews rv where rv.case_id = C) q;
    select md5(coalesce(string_agg(doc, '|' order by doc), '')) into v_audit_md5
      from (select to_jsonb(au)::text as doc from public.detective_evidence_audit au where au.case_id = C) q;
    select x into v_e1_before from public.detective_evidence where id = E1;
    select x into v_e2_before from public.detective_evidence where id = E2;
    select x into v_e3_before from public.detective_evidence where id = E3;
    select x into v_foreign_before from public.detective_evidence where id = FOREIGN_EVIDENCE;

    begin
      perform public.detective_audit_commit(C, S, gen_random_uuid(), NEW_IMAGE, jsonb_build_array(
        jsonb_build_object('evidence_id', E1, 'old_x', 20, 'old_y', 12, 'old_width', 10, 'old_height', 8,
                           'x', 22, 'y', 14, 'width', 9, 'height', 8, 'status', 'CORRECTED', 'note', 're-placed on the new art',
                           'old_image_path', OLD_IMAGE),
        jsonb_build_object('evidence_id', E2, 'old_x', 40, 'old_y', 40, 'old_width', 10, 'old_height', 10,
                           'x', 40, 'y', 40, 'width', 10, 'height', 10, 'status', 'CORRECT', 'note', 'still correct',
                           'old_image_path', OLD_IMAGE),
        jsonb_build_object('evidence_id', FOREIGN_EVIDENCE, 'old_x', 30, 'old_y', 30, 'old_width', 10, 'old_height', 10,
                           'x', 32, 'y', 32, 'width', 10, 'height', 10, 'status', 'CORRECTED', 'note', 'other scene',
                           'old_image_path', OLD_IMAGE)));
      raise exception 'FAIL an evidence id from another scene was accepted';
    exception when others then
      if sqlerrm <> 'audit_evidence_not_found' then raise; end if;
    end;

    select image_path into img from public.detective_scenes where id = S;
    if img <> OLD_IMAGE then raise exception 'FAIL a cross-scene payload changed the scene image (%)', img; end if;
    if (select x from public.detective_evidence where id = E1) <> v_e1_before
       or (select x from public.detective_evidence where id = E2) <> v_e2_before
       or (select x from public.detective_evidence where id = E3) <> v_e3_before
       or (select x from public.detective_evidence where id = FOREIGN_EVIDENCE) <> v_foreign_before then
      raise exception 'FAIL a cross-scene payload moved a hotspot';
    end if;
    if (select md5(coalesce(string_agg(doc, '|' order by doc), '')) from
          (select to_jsonb(bt)::text as doc from public.detective_audit_batches bt where bt.case_id = C) q) <> v_batches_md5 then
      raise exception 'FAIL a cross-scene payload changed a batch row';
    end if;
    if (select md5(coalesce(string_agg(doc, '|' order by doc), '')) from
          (select to_jsonb(rv)::text as doc from public.detective_evidence_reviews rv where rv.case_id = C) q) <> v_reviews_md5 then
      raise exception 'FAIL a cross-scene payload changed a review row';
    end if;
    if (select md5(coalesce(string_agg(doc, '|' order by doc), '')) from
          (select to_jsonb(au)::text as doc from public.detective_evidence_audit au where au.case_id = C) q) <> v_audit_md5 then
      raise exception 'FAIL a cross-scene payload changed an audit row';
    end if;
    raise notice 'ok an evidence id from another scene is refused and writes nothing';

    delete from public.detective_evidence where id = E3;
    delete from public.detective_cases where id = CROSS_CASE;
  end;

  r := public.detective_audit_commit(C, S, B6, NEW_IMAGE, jsonb_build_array(
    jsonb_build_object('evidence_id', E1, 'old_x', 20, 'old_y', 12, 'old_width', 10, 'old_height', 8,
                       'x', 22, 'y', 14, 'width', 9, 'height', 8, 'status', 'CORRECTED', 'note', 're-placed on the new art',
                       'old_image_path', OLD_IMAGE),
    jsonb_build_object('evidence_id', E2, 'old_x', 40, 'old_y', 40, 'old_width', 10, 'old_height', 10,
                       'x', 40, 'y', 40, 'width', 10, 'height', 10, 'status', 'CORRECT', 'note', 'still correct on the new art',
                       'old_image_path', OLD_IMAGE)));
  if not (r->>'image_changed')::boolean then raise exception 'FAIL image change was not reported'; end if;
  if (r->>'items')::int <> 2 then raise exception 'FAIL a complete replacement did not review the whole scene'; end if;
  select image_path into img from public.detective_scenes where id = S;
  if img <> NEW_IMAGE then raise exception 'FAIL scene image not replaced (%)', img; end if;
  select count(*) into m from public.detective_evidence_audit
    where batch_id = B6 and old_image_path = OLD_IMAGE and new_image_path = NEW_IMAGE;
  if m <> 2 then raise exception 'FAIL audit trail did not record the image path change for both items (%)', m; end if;
  select count(*) into m from public.detective_evidence_reviews
    where evidence_id = E1 and image_path_at_review = NEW_IMAGE and reviewed_x = 22 and reviewed_y = 14;
  if m <> 1 then raise exception 'FAIL review state did not record the new image and coordinates'; end if;
  select (x->>'reviewed')::int into m from jsonb_array_elements(public.detective_audit_overview()) x where x->>'case_id' = C::text;
  if m <> 2 then raise exception 'FAIL overview reviewed after image change %', m; end if;
  select (x->>'needs_review')::int into m from jsonb_array_elements(public.detective_audit_overview()) x where x->>'case_id' = C::text;
  if m <> 0 then raise exception 'FAIL a complete replacement still left items needing review %', m; end if;

  -- An image swapped outside the RPC (case editor) must make every earlier review stale again.
  update public.detective_scenes set image_path = 'media/detective/audit/scene-out-of-band.webp' where id = S;
  select (x->>'reviewed')::int into m from jsonb_array_elements(public.detective_audit_overview()) x where x->>'case_id' = C::text;
  if m <> 0 then raise exception 'FAIL an out-of-band image change kept % reviews current', m; end if;
  select (x->>'needs_review')::int into m from jsonb_array_elements(public.detective_audit_overview()) x where x->>'case_id' = C::text;
  if m <> 2 then raise exception 'FAIL an out-of-band image change did not flag % items', m; end if;
  update public.detective_scenes set image_path = NEW_IMAGE where id = S;
  select (x->>'reviewed')::int into m from jsonb_array_elements(public.detective_audit_overview()) x where x->>'case_id' = C::text;
  if m <> 2 then raise exception 'FAIL restoring the image did not restore current reviews %', m; end if;
  raise notice 'ok an out-of-band image change makes every earlier review stale';

  -- A hotspot may stay in the same place on the new art; a fresh review makes it current again.
  r := public.detective_audit_commit(C, S, B7, NEW_IMAGE, jsonb_build_array(
    jsonb_build_object('evidence_id', E2, 'old_x', 40, 'old_y', 40, 'old_width', 10, 'old_height', 10,
                       'x', 40, 'y', 40, 'width', 10, 'height', 10, 'status', 'CORRECT', 'note', 'still correct on the new art',
                       'old_image_path', NEW_IMAGE)));
  if (r->>'image_changed')::boolean then raise exception 'FAIL an unchanged image path was reported as changed'; end if;
  select (x->>'reviewed')::int into m from jsonb_array_elements(public.detective_audit_overview()) x where x->>'case_id' = C::text;
  if m <> 2 then raise exception 'FAIL re-verified review was not counted as current %', m; end if;
  raise notice 'ok replacing the scene image keeps evidence ids and makes stale reviews come back for re-verification';

  -- ------------------------------------------------------------ publish geometry gate (0060)
  declare
    v_case_status text;
    v_gate_x numeric;
  begin
    insert into public.detective_evidence(scene_id, evidence_key, internal_title, public_title, public_title_ar, x, y, width, height)
      values (S, 'gate_edge', 'Edge', 'Edge', 'حافة', 0, 0, 10, 10);
    r := public.validate_detective_case(C);
    if exists (select 1 from jsonb_array_elements(r->'errors') e where e->>'code' in ('hotspot_out_of_bounds','hotspot_too_small')) then
      raise exception 'FAIL the publish gate rejected a valid hotspot';
    end if;

    update public.detective_evidence set x = 95 where scene_id = S and evidence_key = 'gate_edge';
    r := public.validate_detective_case(C);
    if not exists (select 1 from jsonb_array_elements(r->'errors') e where e->>'code' = 'hotspot_out_of_bounds') then
      raise exception 'FAIL the publish gate accepted a hotspot past the right edge';
    end if;

    -- 100.001 is the tolerance the commit RPC and the editor use; the gate must not be stricter.
    update public.detective_evidence set x = 90.001 where scene_id = S and evidence_key = 'gate_edge';
    r := public.validate_detective_case(C);
    if exists (select 1 from jsonb_array_elements(r->'errors') e where e->>'code' = 'hotspot_out_of_bounds') then
      raise exception 'FAIL the publish gate rejected the shared 100.001 tolerance';
    end if;
    update public.detective_evidence set x = 90.002 where scene_id = S and evidence_key = 'gate_edge';
    r := public.validate_detective_case(C);
    if not exists (select 1 from jsonb_array_elements(r->'errors') e where e->>'code' = 'hotspot_out_of_bounds') then
      raise exception 'FAIL the publish gate accepted a hotspot past the bottom-right tolerance';
    end if;

    update public.detective_evidence set x = 10, y = 95 where scene_id = S and evidence_key = 'gate_edge';
    r := public.validate_detective_case(C);
    if not exists (select 1 from jsonb_array_elements(r->'errors') e where e->>'code' = 'hotspot_out_of_bounds') then
      raise exception 'FAIL the publish gate accepted a hotspot past the bottom edge';
    end if;

    update public.detective_evidence set y = 10, width = 2, height = 2 where scene_id = S and evidence_key = 'gate_edge';
    r := public.validate_detective_case(C);
    if exists (select 1 from jsonb_array_elements(r->'errors') e where e->>'code' = 'hotspot_too_small') then
      raise exception 'FAIL the publish gate rejected a 2x2 hotspot';
    end if;
    update public.detective_evidence set width = 1.999, height = 2 where scene_id = S and evidence_key = 'gate_edge';
    r := public.validate_detective_case(C);
    if not exists (select 1 from jsonb_array_elements(r->'errors') e where e->>'code' = 'hotspot_too_small') then
      raise exception 'FAIL the publish gate accepted a sub-two-percent wide hotspot';
    end if;

    -- validate_detective_case is stable and must never write: nothing may move or change state.
    select status into v_case_status from public.detective_cases where id = C;
    select x into v_gate_x from public.detective_evidence where scene_id = S and evidence_key = 'gate_edge';
    perform public.validate_detective_case(C);
    if (select status from public.detective_cases where id = C) <> v_case_status then
      raise exception 'FAIL validate_detective_case changed the case status';
    end if;
    if (select x from public.detective_evidence where scene_id = S and evidence_key = 'gate_edge') <> v_gate_x then
      raise exception 'FAIL validate_detective_case changed a hotspot';
    end if;

    delete from public.detective_evidence where scene_id = S and evidence_key = 'gate_edge';
    raise notice 'ok the publish gate rejects out-of-bounds and untappable hotspots, at the shared tolerance, without writing';
  end;

  -- ----------------------------------- missing close-up warning (0062, advisory only)
  declare
    v_zoom text;
  begin
    -- The fixture's own evidence had no close-ups; a review warning must not become an error.
    update public.detective_evidence set zoom_image_path = 'media/detective/audit/zoom-' || evidence_key || '.webp' where scene_id = S;
    r := public.validate_detective_case(C);
    if exists (select 1 from jsonb_array_elements(r->'warnings') w where w->>'code' = 'missing_zoom_image') then
      raise exception 'FAIL a scene with close-ups still warned about missing zoom images';
    end if;

    select zoom_image_path into v_zoom from public.detective_evidence where id = E1;
    update public.detective_evidence set zoom_image_path = null where id = E1;
    r := public.validate_detective_case(C);
    if not exists (select 1 from jsonb_array_elements(r->'warnings') w where w->>'code' = 'missing_zoom_image') then
      raise exception 'FAIL a missing close-up was not reported as a warning';
    end if;
    if exists (select 1 from jsonb_array_elements(r->'errors') e where e->>'code' = 'missing_zoom_image') then
      raise exception 'FAIL a missing close-up blocked publishing as an error';
    end if;
    update public.detective_evidence set zoom_image_path = v_zoom where id = E1;
    raise notice 'ok a missing close-up is an advisory warning, never a publish error';
  end;

  -- --------------------------------- 0029 hybrid validator regressions (0060 must not drop these)
  declare
    C2 uuid := gen_random_uuid();
    V2 uuid := gen_random_uuid();
    S2 uuid := gen_random_uuid();
    S3 uuid := gen_random_uuid();
    EA uuid := gen_random_uuid();
    EB uuid := gen_random_uuid();
    EC uuid := gen_random_uuid();
    ED uuid := gen_random_uuid();
    EDUP uuid := gen_random_uuid();
    ST2 uuid := gen_random_uuid();
    Q2 uuid := gen_random_uuid();
    SP2 uuid := gen_random_uuid();
    TE2 uuid := gen_random_uuid();
  begin
    insert into public.detective_cases(id, slug, title, title_ar, created_by)
      values (C2, 'validator-fixture', 'Validator', 'مدقق', A);
    insert into public.detective_case_versions(id, case_id, version_number, created_by)
      values (V2, C2, 1, A);
    insert into public.detective_scenes(id, version_id, position, title, title_ar, image_path) values
      (S2, V2, 1, 'One', 'واحد', 'media/detective/validator/one.webp'),
      (S3, V2, 2, 'Two', 'اثنان', 'media/detective/validator/two.webp');
    insert into public.detective_evidence(id, scene_id, evidence_key, internal_title, public_title, public_title_ar, x, y, width, height, zoom_image_path) values
      (EA, S2, 'va', 'A', 'A', 'أ', 10, 10, 10, 10, 'media/detective/validator/zoom-va.webp'),
      (EB, S2, 'vb', 'B', 'B', 'ب', 30, 10, 10, 10, 'media/detective/validator/zoom-vb.webp'),
      (EC, S2, 'vc', 'C', 'C', 'ج', 50, 10, 10, 10, 'media/detective/validator/zoom-vc.webp'),
      (ED, S3, 'vd', 'D', 'D', 'د', 10, 10, 10, 10, 'media/detective/validator/zoom-vd.webp');
    insert into public.detective_stages(id, version_id, stage_key, position, title, title_ar)
      values (ST2, V2, 'stage-1', 1, 'Stage', 'مرحلة');
    insert into public.detective_questions(id, version_id, stage_id, question_type, prompt, prompt_ar)
      values (Q2, V2, ST2, 'TRUE_FALSE', 'Prompt', 'سؤال');
    insert into public.detective_solutions(version_id, public_reveal, public_reveal_ar)
      values (V2, 'Reveal', 'كشف');
    insert into public.detective_suspects(id, version_id, name, name_ar)
      values (SP2, V2, 'Suspect', 'مشتبه');
    insert into public.detective_timeline_events(id, version_id, event_key, label, label_ar, position)
      values (TE2, V2, 'event-1', 'Event', 'حدث', 1);

    r := public.validate_detective_case(C2);
    if jsonb_array_length(r->'errors') <> 0 then raise exception 'FAIL validator baseline has errors: %', r->'errors'; end if;
    if jsonb_array_length(r->'warnings') <> 0 then raise exception 'FAIL validator baseline has warnings: %', r->'warnings'; end if;

    -- duplicate evidence_key across two scenes of the same version
    insert into public.detective_evidence(id, scene_id, evidence_key, internal_title, public_title, public_title_ar, x, y, width, height)
      values (EDUP, S3, 'va', 'Dup', 'Dup', 'مكرر', 40, 10, 10, 10);
    r := public.validate_detective_case(C2);
    if not exists (select 1 from jsonb_array_elements(r->'errors') e where e->>'code' = 'duplicate_evidence_keys') then
      raise exception 'FAIL 0029 duplicate_evidence_keys was dropped';
    end if;
    delete from public.detective_evidence where id = EDUP;

    -- unlock rule pointing at an evidence id that is not in this version
    update public.detective_evidence
       set unlock_rule = jsonb_build_object('requires_evidence', jsonb_build_array(gen_random_uuid()::text))
     where id = EA;
    r := public.validate_detective_case(C2);
    if not exists (select 1 from jsonb_array_elements(r->'errors') e where e->>'code' = 'unreachable_evidence') then
      raise exception 'FAIL 0029 unreachable_evidence was dropped';
    end if;
    update public.detective_evidence set unlock_rule = '{}'::jsonb where id = EA;

    -- lab procedure referencing evidence from another version
    insert into public.detective_lab_procedures(version_id, procedure_key, evidence_id, exam_type, title, title_ar, result, result_ar)
      values (V2, 'lab-foreign', E1, 'DNA', 'Lab', 'مختبر', 'ok', 'تم');
    r := public.validate_detective_case(C2);
    if not exists (select 1 from jsonb_array_elements(r->'errors') e where e->>'code' = 'lab_evidence_not_in_case') then
      raise exception 'FAIL 0029 lab_evidence_not_in_case was dropped';
    end if;
    delete from public.detective_lab_procedures where version_id = V2 and procedure_key = 'lab-foreign';

    -- lab procedure missing its Arabic result
    insert into public.detective_lab_procedures(version_id, procedure_key, evidence_id, exam_type, title, title_ar, result, result_ar)
      values (V2, 'lab-empty', null, 'DNA', 'Lab', 'مختبر', 'ok', '');
    r := public.validate_detective_case(C2);
    if not exists (select 1 from jsonb_array_elements(r->'errors') e where e->>'code' = 'lab_result_missing') then
      raise exception 'FAIL 0029 lab_result_missing was dropped';
    end if;
    delete from public.detective_lab_procedures where version_id = V2 and procedure_key = 'lab-empty';

    -- confrontation pointing at evidence from another version
    insert into public.detective_confrontations(version_id, suspect_id, evidence_id, response, response_ar)
      values (V2, SP2, E1, 'R', 'رد');
    r := public.validate_detective_case(C2);
    if not exists (select 1 from jsonb_array_elements(r->'errors') e where e->>'code' = 'broken_confrontation_reference') then
      raise exception 'FAIL 0029 broken_confrontation_reference was dropped';
    end if;
    delete from public.detective_confrontations where version_id = V2;

    -- verdict criteria whose answer is absent from the options and whose evidence list is empty
    insert into public.detective_verdict_criteria(version_id, suspect_id, motive_options, motive_answer, method_options, method_answer, key_evidence, timeline_order)
      values (V2, SP2, '[]'::jsonb, 'm', '[]'::jsonb, 'x', '{}'::uuid[], '{}'::text[]);
    r := public.validate_detective_case(C2);
    if not exists (select 1 from jsonb_array_elements(r->'errors') e where e->>'code' = 'invalid_verdict_criteria') then
      raise exception 'FAIL 0029 invalid_verdict_criteria was dropped';
    end if;
    delete from public.detective_verdict_criteria where version_id = V2;

    -- verdict key evidence that belongs to another version
    insert into public.detective_verdict_criteria(version_id, suspect_id, motive_options, motive_answer, method_options, method_answer, key_evidence, timeline_order)
      values (V2, SP2, '[{"id":"m1"}]'::jsonb, 'm1', '[{"id":"x1"}]'::jsonb, 'x1', array[E1], '{}'::text[]);
    r := public.validate_detective_case(C2);
    if not exists (select 1 from jsonb_array_elements(r->'errors') e where e->>'code' = 'verdict_evidence_not_in_case') then
      raise exception 'FAIL 0029 verdict_evidence_not_in_case was dropped';
    end if;
    delete from public.detective_verdict_criteria where version_id = V2;

    -- verdict timeline naming an unknown event key
    insert into public.detective_verdict_criteria(version_id, suspect_id, motive_options, motive_answer, method_options, method_answer, key_evidence, timeline_order)
      values (V2, SP2, '[{"id":"m1"}]'::jsonb, 'm1', '[{"id":"x1"}]'::jsonb, 'x1', array[EA], array['ghost']);
    r := public.validate_detective_case(C2);
    if not exists (select 1 from jsonb_array_elements(r->'errors') e where e->>'code' = 'verdict_timeline_unknown_event') then
      raise exception 'FAIL 0029 verdict_timeline_unknown_event was dropped';
    end if;
    delete from public.detective_verdict_criteria where version_id = V2;

    -- translation warnings stay warnings, not errors
    update public.detective_evidence set public_title_ar = '' where id = EA;
    r := public.validate_detective_case(C2);
    if not exists (select 1 from jsonb_array_elements(r->'warnings') w where w->>'code' = 'missing_evidence_translation') then
      raise exception 'FAIL 0029 missing_evidence_translation warning was dropped';
    end if;
    if jsonb_array_length(r->'errors') <> 0 then raise exception 'FAIL a translation gap became an error: %', r->'errors'; end if;
    update public.detective_evidence set public_title_ar = 'أ' where id = EA;

    update public.detective_questions set prompt_ar = '' where id = Q2;
    r := public.validate_detective_case(C2);
    if not exists (select 1 from jsonb_array_elements(r->'warnings') w where w->>'code' = 'missing_question_translation') then
      raise exception 'FAIL 0029 missing_question_translation warning was dropped';
    end if;
    update public.detective_questions set prompt_ar = 'سؤال' where id = Q2;

    -- 0029's own invalid_hotspot_coordinates rule must still fire (x + width = 105 > 100.01)
    update public.detective_evidence set x = 95, width = 10 where id = EB;
    r := public.validate_detective_case(C2);
    if not exists (select 1 from jsonb_array_elements(r->'errors') e where e->>'code' = 'invalid_hotspot_coordinates') then
      raise exception 'FAIL 0029 invalid_hotspot_coordinates was dropped';
    end if;
    if not exists (select 1 from jsonb_array_elements(r->'errors') e where e->>'code' = 'hotspot_out_of_bounds') then
      raise exception 'FAIL the new geometry check did not also fire';
    end if;
    update public.detective_evidence set x = 30, width = 10 where id = EB;

    r := public.validate_detective_case(C2);
    if jsonb_array_length(r->'errors') <> 0 or jsonb_array_length(r->'warnings') <> 0 then
      raise exception 'FAIL validator did not return to a clean baseline: % / %', r->'errors', r->'warnings';
    end if;
    delete from public.detective_cases where id = C2;
    raise notice 'ok 0060 preserves every 0029 hybrid validation and translation warning';
  end;

  -- ------------------------------------------------------------------ access control
  perform set_config('app.uid', P::text, false);
  begin
    perform public.detective_audit_overview();
    raise exception 'FAIL a player could read the audit overview';
  exception when others then
    if sqlerrm <> 'forbidden' then raise; end if;
  end;
  begin
    perform public.detective_audit_commit(C, S, gen_random_uuid(), null, jsonb_build_array(
      jsonb_build_object('evidence_id', E1, 'old_x', 22, 'old_y', 14, 'old_width', 9, 'old_height', 8,
                         'x', 22, 'y', 14, 'width', 9, 'height', 8, 'status', 'CORRECT', 'note', null,
                         'old_image_path', NEW_IMAGE)));
    raise exception 'FAIL a player could commit an audit';
  exception when others then
    if sqlerrm <> 'forbidden' then raise; end if;
  end;
  perform set_config('app.uid', A::text, false);
  raise notice 'ok only administrators can read or commit an audit';

  -- Leave the fixture in place (DRAFT) so a follow-up inspection is possible; clean the trail only.
  delete from public.detective_evidence_audit where case_id = C;
  delete from public.detective_audit_batches where case_id = C;
  delete from public.detective_evidence_reviews where case_id = C;
  delete from public.detective_cases where id = C;
  raise notice 'PASS detective visual audit (overview, atomic commit, duplicates, stale rows, validation, image replacement, access)';
end $$;
