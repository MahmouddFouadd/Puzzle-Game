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
  begin
    select count(*) into v_batches_before from public.detective_audit_batches where case_id = C;
    select count(*) into v_reviews_before from public.detective_evidence_reviews where case_id = C;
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
    select x into n from public.detective_evidence where id = E1;
    if n <> 20 then raise exception 'FAIL a refused image replacement moved a hotspot (%)', n; end if;
    raise notice 'ok a partial image replacement is refused and writes nothing';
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
      raise exception 'FAIL the publish gate accepted a sub-2%% wide hotspot';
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
