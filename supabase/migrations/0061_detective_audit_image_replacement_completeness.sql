-- 0061_detective_audit_image_replacement_completeness.sql
-- Server-side companion to the audit workspace's image-replacement guard.
--
-- 0059's detective_audit_commit() stamps every review in a batch with the *new* scene image when
-- the same call replaces it (image_path_at_review = p_image_path). A client could therefore send
-- only the evidence it re-checked, and the rows it omitted would just go stale, while the rows it
-- sent - even with an untouched coordinate and a "CORRECT" carried over from the old art - would be
-- recorded as reviewed against an image nobody had inspected. The admin screen now clears every
-- status when an image is staged, but the guarantee must not depend on one client.
--
-- This migration re-creates the RPC unchanged except for one check: when the call changes the scene
-- image, every evidence item on that scene must appear in p_items. It runs before the scene row is
-- updated, so a partial batch leaves the image, coordinates, reviews, audit trail and batch row
-- untouched. Non-image commits keep the old behaviour (only reviewed items are sent).
--
-- Forward-only and idempotent: CREATE OR REPLACE, re-asserted grants, no table/data changes.
-- Deployment order: ship the frontend first (it sends complete batches), then apply this migration.

begin;

create or replace function public.detective_audit_commit(
  p_case uuid,
  p_scene uuid,
  p_batch uuid,
  p_image_path text,
  p_items jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_scene_image text;
  v_old_image text;
  v_item jsonb;
  v_ev public.detective_evidence%rowtype;
  v_id uuid;
  v_status text;
  v_note text;
  v_old_x numeric; v_old_y numeric; v_old_w numeric; v_old_h numeric;
  v_x numeric; v_y numeric; v_w numeric; v_h numeric;
  v_old_image_item text;
  v_count int := 0;
  v_updated int := 0;
  v_image_changed boolean := false;
  v_moved boolean;
  v_correct int := 0;
  v_corrected int := 0;
  v_not_visible int := 0;
  v_image_replacement int := 0;
  v_manual int := 0;
begin
  if v_uid is null or not public.has_permission('story.manage') then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  if p_batch is null then raise exception 'audit_batch_required'; end if;
  if jsonb_typeof(p_items) is distinct from 'array' or jsonb_array_length(p_items) = 0 then
    raise exception 'audit_items_required';
  end if;
  -- Every item must name a distinct evidence id. Counting the array itself (not just DISTINCT) also
  -- rejects a null id, and closes the hole where "every required id plus one duplicate" satisfied
  -- the image-completeness count below and then applied the repeated item twice. Checked before any
  -- row is locked or written, so a refused payload leaves every table untouched.
  if jsonb_array_length(p_items) <>
     (select count(distinct (i->>'evidence_id')) from jsonb_array_elements(p_items) i
       where i->>'evidence_id' is not null) then
    raise exception 'audit_items_duplicate';
  end if;

  -- Lock the scene row and prove it really belongs to the case.
  select s.image_path into v_scene_image
    from public.detective_scenes s
    join public.detective_case_versions v on v.id = s.version_id
   where s.id = p_scene and v.case_id = p_case
   for update of s;
  if not found then raise exception 'audit_scene_not_found'; end if;
  v_old_image := v_scene_image;

  -- Same batch id ⇒ already committed. Never apply it twice.
  if exists (select 1 from public.detective_audit_batches b where b.batch_id = p_batch) then
    return jsonb_build_object('duplicate', true, 'batch_id', p_batch);
  end if;

  if p_image_path is not null and btrim(p_image_path) <> '' and p_image_path is distinct from v_scene_image then
    if char_length(p_image_path) > 500 or p_image_path like '%..%' or p_image_path ~ '[[:cntrl:]]' then
      raise exception 'audit_invalid_image_path';
    end if;

    -- The reviews written below are stamped with the new image, so a partial batch would record a
    -- decision against art the reviewer never saw. Require one decision per evidence item on the
    -- scene in the same save. Counted before the scene row is touched: a mismatch writes nothing.
    if (select count(*) from public.detective_evidence e where e.scene_id = p_scene)
       <> (select count(distinct (i->>'evidence_id')) from jsonb_array_elements(p_items) i
            where i->>'evidence_id' is not null) then
      raise exception 'audit_image_replacement_incomplete';
    end if;
    update public.detective_scenes set image_path = p_image_path where id = p_scene;
    v_image_changed := true;
  end if;

  for v_item in select * from jsonb_array_elements(p_items)
  loop
    if jsonb_typeof(v_item) is distinct from 'object' then raise exception 'audit_item_invalid'; end if;
    begin
      v_id := (v_item->>'evidence_id')::uuid;
      v_old_x := (v_item->>'old_x')::numeric;
      v_old_y := (v_item->>'old_y')::numeric;
      v_old_w := (v_item->>'old_width')::numeric;
      v_old_h := (v_item->>'old_height')::numeric;
      v_x := (v_item->>'x')::numeric;
      v_y := (v_item->>'y')::numeric;
      v_w := (v_item->>'width')::numeric;
      v_h := (v_item->>'height')::numeric;
    exception when others then
      raise exception 'audit_item_invalid';
    end;
    v_status := coalesce(v_item->>'status', '');
    v_note := nullif(btrim(coalesce(v_item->>'note', '')), '');
    v_old_image_item := coalesce(v_item->>'old_image_path', '');

    if v_status not in ('CORRECT','CORRECTED','NOT_VISIBLE_IN_IMAGE','IMAGE_REPLACEMENT_REQUIRED','MANUAL_REVIEW_REQUIRED') then
      raise exception 'audit_status_invalid';
    end if;
    if v_x is null or v_y is null or v_w is null or v_h is null then raise exception 'audit_item_invalid'; end if;
    -- A missing key or a JSON null arrives here as SQL NULL. "current <> NULL" is NULL, so a NULL
    -- old coordinate would make the stale comparison below evaluate to NULL and never raise:
    -- the concurrency check would be skipped instead of failing. Reject it as invalid input.
    if v_old_x is null or v_old_y is null or v_old_w is null or v_old_h is null then
      raise exception 'audit_item_invalid';
    end if;
    if v_w <= 0 or v_h <= 0 then raise exception 'audit_zero_size'; end if;
    if v_x < 0 or v_y < 0 or v_w > 100 or v_h > 100 or v_x + v_w > 100.001 or v_y + v_h > 100.001 then
      raise exception 'audit_out_of_bounds';
    end if;

    select * into v_ev
      from public.detective_evidence e
     where e.id = v_id and e.scene_id = p_scene
     for update;
    if not found then raise exception 'audit_evidence_not_found'; end if;

    -- Optimistic concurrency: the reviewer must have seen the row we are about to overwrite.
    if round(v_ev.x, 3) <> round(v_old_x, 3) or round(v_ev.y, 3) <> round(v_old_y, 3)
       or round(v_ev.width, 3) <> round(v_old_w, 3) or round(v_ev.height, 3) <> round(v_old_h, 3)
       or coalesce(v_old_image_item, '') <> coalesce(v_old_image, '') then
      raise exception 'audit_stale';
    end if;

    v_moved := round(v_ev.x, 3) <> round(v_x, 3) or round(v_ev.y, 3) <> round(v_y, 3)
            or round(v_ev.width, 3) <> round(v_w, 3) or round(v_ev.height, 3) <> round(v_h, 3);

    if v_moved and v_status <> 'CORRECTED' then raise exception 'audit_status_conflict'; end if;
    if v_moved and v_status in ('NOT_VISIBLE_IN_IMAGE','IMAGE_REPLACEMENT_REQUIRED') then
      raise exception 'audit_status_conflict';
    end if;
    if v_status in ('NOT_VISIBLE_IN_IMAGE','IMAGE_REPLACEMENT_REQUIRED') and v_note is null then
      raise exception 'audit_note_required';
    end if;

    if v_moved then
      update public.detective_evidence
         set x = v_x, y = v_y, width = v_w, height = v_h
       where id = v_id;
      v_updated := v_updated + 1;
    end if;

    insert into public.detective_evidence_reviews
      (evidence_id, case_id, scene_id, status, note, reviewed_x, reviewed_y, reviewed_width, reviewed_height, image_path_at_review, reviewed_by, reviewed_at)
    values
      (v_id, p_case, p_scene, v_status, v_note, v_x, v_y, v_w, v_h,
       case when v_image_changed then p_image_path else v_old_image end, v_uid, now())
    on conflict (evidence_id) do update set
      case_id = excluded.case_id,
      scene_id = excluded.scene_id,
      status = excluded.status,
      note = excluded.note,
      reviewed_x = excluded.reviewed_x,
      reviewed_y = excluded.reviewed_y,
      reviewed_width = excluded.reviewed_width,
      reviewed_height = excluded.reviewed_height,
      image_path_at_review = excluded.image_path_at_review,
      reviewed_by = excluded.reviewed_by,
      reviewed_at = excluded.reviewed_at;

    insert into public.detective_evidence_audit
      (batch_id, case_id, scene_id, evidence_id, admin_id,
       old_x, old_y, old_width, old_height, new_x, new_y, new_width, new_height,
       old_image_path, new_image_path, review_status, note)
    values
      (p_batch, p_case, p_scene, v_id, v_uid,
       v_ev.x, v_ev.y, v_ev.width, v_ev.height, v_x, v_y, v_w, v_h,
       v_old_image, case when v_image_changed then p_image_path else v_old_image end, v_status, v_note);

    v_count := v_count + 1;
    if v_status = 'CORRECT' then v_correct := v_correct + 1;
    elsif v_status = 'CORRECTED' then v_corrected := v_corrected + 1;
    elsif v_status = 'NOT_VISIBLE_IN_IMAGE' then v_not_visible := v_not_visible + 1;
    elsif v_status = 'IMAGE_REPLACEMENT_REQUIRED' then v_image_replacement := v_image_replacement + 1;
    else v_manual := v_manual + 1;
    end if;
  end loop;

  insert into public.detective_audit_batches
    (batch_id, case_id, scene_id, admin_id, image_from, image_to, item_count)
  values
    (p_batch, p_case, p_scene, v_uid, v_old_image,
     case when v_image_changed then p_image_path else v_old_image end, v_count);

  return jsonb_build_object(
    'duplicate', false,
    'batch_id', p_batch,
    'case_id', p_case,
    'scene_id', p_scene,
    'items', v_count,
    'updated', v_updated,
    'image_changed', v_image_changed,
    'image_from', v_old_image,
    'image_to', case when v_image_changed then p_image_path else v_old_image end,
    'statuses', jsonb_build_object(
      'CORRECT', v_correct,
      'CORRECTED', v_corrected,
      'NOT_VISIBLE_IN_IMAGE', v_not_visible,
      'IMAGE_REPLACEMENT_REQUIRED', v_image_replacement,
      'MANUAL_REVIEW_REQUIRED', v_manual
    )
  );
exception
  when unique_violation then
    -- A concurrent request committed the same batch between our check and insert.
    return jsonb_build_object('duplicate', true, 'batch_id', p_batch);
end $$;

revoke all on function public.detective_audit_commit(uuid, uuid, uuid, text, jsonb) from public, anon, authenticated;
grant execute on function public.detective_audit_commit(uuid, uuid, uuid, text, jsonb) to authenticated;

comment on function public.detective_audit_commit(uuid, uuid, uuid, text, jsonb) is
  'Atomically applies reviewed coordinates, review state, the scene image path and the audit trail. An image replacement must re-review the whole scene.';

-- Self-check: the guard must be present in the deployed function, and the privilege posture intact.
do $$
begin
  if position('audit_image_replacement_incomplete' in
       pg_get_functiondef('public.detective_audit_commit(uuid,uuid,uuid,text,jsonb)'::regprocedure)) = 0 then
    raise exception '0061_images_completeness: completeness guard is missing from detective_audit_commit';
  end if;
  if position('audit_items_duplicate' in
       pg_get_functiondef('public.detective_audit_commit(uuid,uuid,uuid,text,jsonb)'::regprocedure)) = 0 then
    raise exception '0061_images_completeness: duplicate-id guard is missing from detective_audit_commit';
  end if;
  if has_function_privilege('anon', 'public.detective_audit_commit(uuid,uuid,uuid,text,jsonb)', 'EXECUTE') then
    raise exception '0061_images_completeness: anon can still execute detective_audit_commit';
  end if;
  if not has_function_privilege('authenticated', 'public.detective_audit_commit(uuid,uuid,uuid,text,jsonb)', 'EXECUTE') then
    raise exception '0061_images_completeness: authenticated lost execute on detective_audit_commit';
  end if;
end $$;

commit;
