-- 0059_detective_evidence_visual_audit_repair.sql
-- Forward repair for 0056_detective_evidence_visual_audit.sql.
--
-- Production recorded migration 0056 in supabase_migrations.schema_migrations
-- (version 20261130133429, name detective_evidence_visual_audit) but none of its five
-- objects exist in the public schema: both RPCs answer PostgREST PGRST202 and all three
-- tables answer PGRST205. The history row carries statements = NULL and created_by = NULL,
-- which the Management API apply-migration path does not produce, so the row records a
-- "marked as applied" event, not executed DDL. 0056 is never rewritten or re-recorded;
-- this file creates the same objects forward, under its own history version.
--
-- Same guarantees as 0056: additive only, no gameplay/content rows touched, no case is
-- published or archived, coordinates stay on detective_evidence and images on
-- detective_scenes. Unlike 0056 it is written to be re-runnable even if only part of the
-- previous attempt ever landed: every table/index/policy uses IF NOT EXISTS or is dropped
-- and recreated, both functions are CREATE OR REPLACE, and the final block asserts the
-- resulting shape (objects, columns, RLS, privilege posture) so a mismatch fails the
-- migration instead of leaving a half-working admin screen behind.

begin;

-- ---------------------------------------------------------------------------
-- 1. Current review state (one row per evidence item)
-- ---------------------------------------------------------------------------
create table if not exists public.detective_evidence_reviews (
  evidence_id uuid primary key,
  case_id uuid not null references public.detective_cases(id) on delete cascade,
  scene_id uuid not null references public.detective_scenes(id) on delete cascade,
  status text not null check (status in ('CORRECT','CORRECTED','NOT_VISIBLE_IN_IMAGE','IMAGE_REPLACEMENT_REQUIRED','MANUAL_REVIEW_REQUIRED')),
  note text check (note is null or char_length(note) <= 4000),
  reviewed_x numeric(6,3),
  reviewed_y numeric(6,3),
  reviewed_width numeric(6,3),
  reviewed_height numeric(6,3),
  image_path_at_review text,
  reviewed_by uuid not null references auth.users(id),
  reviewed_at timestamptz not null default now()
);
create index if not exists detective_evidence_reviews_case_idx on public.detective_evidence_reviews(case_id, scene_id);
create index if not exists detective_evidence_reviews_scene_idx on public.detective_evidence_reviews(scene_id);

-- ---------------------------------------------------------------------------
-- 2. Commit batches (one row per reviewed scene save; the idempotency key)
-- ---------------------------------------------------------------------------
create table if not exists public.detective_audit_batches (
  batch_id uuid primary key,
  case_id uuid not null,
  scene_id uuid not null,
  admin_id uuid not null,
  image_from text,
  image_to text,
  item_count integer not null check (item_count >= 0),
  created_at timestamptz not null default now()
);
create index if not exists detective_audit_batches_case_idx on public.detective_audit_batches(case_id, created_at desc);
create index if not exists detective_audit_batches_scene_idx on public.detective_audit_batches(scene_id, created_at desc);

-- ---------------------------------------------------------------------------
-- 3. Append-only audit trail (no foreign keys on purpose: history outlives content)
-- ---------------------------------------------------------------------------
create table if not exists public.detective_evidence_audit (
  id bigint generated always as identity primary key,
  batch_id uuid not null,
  case_id uuid not null,
  scene_id uuid not null,
  evidence_id uuid not null,
  admin_id uuid not null,
  old_x numeric(6,3) not null,
  old_y numeric(6,3) not null,
  old_width numeric(6,3) not null,
  old_height numeric(6,3) not null,
  new_x numeric(6,3) not null,
  new_y numeric(6,3) not null,
  new_width numeric(6,3) not null,
  new_height numeric(6,3) not null,
  old_image_path text,
  new_image_path text,
  review_status text not null check (review_status in ('CORRECT','CORRECTED','NOT_VISIBLE_IN_IMAGE','IMAGE_REPLACEMENT_REQUIRED','MANUAL_REVIEW_REQUIRED')),
  note text,
  committed_at timestamptz not null default clock_timestamp(),
  unique (batch_id, evidence_id)
);
create index if not exists detective_evidence_audit_case_idx on public.detective_evidence_audit(case_id, committed_at desc);
create index if not exists detective_evidence_audit_scene_idx on public.detective_evidence_audit(scene_id, committed_at desc);
create index if not exists detective_evidence_audit_evidence_idx on public.detective_evidence_audit(evidence_id, committed_at desc);

-- ---------------------------------------------------------------------------
-- 4. RLS: administrators read; writes only through the security-definer RPC.
-- ---------------------------------------------------------------------------
alter table public.detective_evidence_reviews enable row level security;
alter table public.detective_audit_batches enable row level security;
alter table public.detective_evidence_audit enable row level security;

drop policy if exists detective_evidence_reviews_staff_read on public.detective_evidence_reviews;
create policy detective_evidence_reviews_staff_read on public.detective_evidence_reviews
  for select using (public.has_permission('story.manage'));

drop policy if exists detective_audit_batches_staff_read on public.detective_audit_batches;
create policy detective_audit_batches_staff_read on public.detective_audit_batches
  for select using (public.has_permission('story.manage'));

drop policy if exists detective_evidence_audit_staff_read on public.detective_evidence_audit;
create policy detective_evidence_audit_staff_read on public.detective_evidence_audit
  for select using (public.has_permission('story.manage'));

-- The trail is append-only: no update/delete policy exists for any role, and direct
-- insert/update/delete grants are revoked below. Inserts only happen inside
-- detective_audit_commit(), which runs as its owner (SECURITY DEFINER).
revoke all on table public.detective_evidence_reviews from public, anon, authenticated;
revoke all on table public.detective_audit_batches from public, anon, authenticated;
revoke all on table public.detective_evidence_audit from public, anon, authenticated;
grant select on table public.detective_evidence_reviews to authenticated;
grant select on table public.detective_audit_batches to authenticated;
grant select on table public.detective_evidence_audit to authenticated;

-- ---------------------------------------------------------------------------
-- 5. Overview: one row per investigation, including drafts and archived cases
-- ---------------------------------------------------------------------------
create or replace function public.detective_audit_overview()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare v_rows jsonb;
begin
  if auth.uid() is null or not public.has_permission('story.manage') then
    raise exception 'forbidden' using errcode = '42501';
  end if;

  with latest as (
    select distinct on (v.case_id) v.id, v.case_id
      from public.detective_case_versions v
     order by v.case_id, v.version_number desc
  ),
  scene_rows as (
    select s.id, s.version_id, s.position, s.image_path
      from public.detective_scenes s
      join latest l on l.id = s.version_id
  ),
  ev as (
    select e.id, e.scene_id, s.version_id, l.case_id, s.image_path as scene_image,
           e.x, e.y, e.width, e.height,
           r.status as review_status,
           (r.evidence_id is not null and r.image_path_at_review is not distinct from s.image_path) as review_current
      from public.detective_evidence e
      join scene_rows s on s.id = e.scene_id
      join latest l on l.id = s.version_id
      left join public.detective_evidence_reviews r on r.evidence_id = e.id
  )
  select coalesce(jsonb_agg(jsonb_build_object(
      'case_id', c.id,
      'slug', c.slug,
      'title', c.title,
      'title_ar', c.title_ar,
      'status', c.status,
      'updated_at', c.updated_at,
      'scene_count', (select count(*) from scene_rows s where s.version_id = l.id),
      'evidence_count', coalesce(st.evidence_count, 0),
      'valid_regions', coalesce(st.valid_regions, 0),
      'reviewed', coalesce(st.reviewed, 0),
      'correct', coalesce(st.correct, 0),
      'corrected', coalesce(st.corrected, 0),
      'not_visible', coalesce(st.not_visible, 0),
      'image_replacement', coalesce(st.image_replacement, 0),
      'manual_review', coalesce(st.manual_review, 0),
      'needs_review', coalesce(st.needs_review, 0),
      'missing_images', (select count(*) from scene_rows s where s.version_id = l.id and nullif(btrim(coalesce(s.image_path, '')), '') is null),
      'images', coalesce((select jsonb_agg(s.image_path order by s.position)
                            from scene_rows s
                           where s.version_id = l.id and nullif(btrim(coalesce(s.image_path, '')), '') is not null), '[]'::jsonb)
    ) order by c.updated_at desc, c.title), '[]'::jsonb)
    into v_rows
    from public.detective_cases c
    left join latest l on l.case_id = c.id
    left join lateral (
      select count(*)::int as evidence_count,
             (count(*) filter (where e.x >= 0 and e.y >= 0 and e.width >= 2 and e.height >= 2
                                and e.width <= 80 and e.height <= 80 and e.width * e.height <= 2500
                                and e.x + e.width <= 100.001 and e.y + e.height <= 100.001))::int as valid_regions,
             (count(*) filter (where e.review_current))::int as reviewed,
             (count(*) filter (where e.review_current and e.review_status = 'CORRECT'))::int as correct,
             (count(*) filter (where e.review_current and e.review_status = 'CORRECTED'))::int as corrected,
             (count(*) filter (where e.review_current and e.review_status = 'NOT_VISIBLE_IN_IMAGE'))::int as not_visible,
             (count(*) filter (where e.review_current and e.review_status = 'IMAGE_REPLACEMENT_REQUIRED'))::int as image_replacement,
             (count(*) filter (where e.review_current and e.review_status = 'MANUAL_REVIEW_REQUIRED'))::int as manual_review,
             (count(*) filter (where not e.review_current or e.review_status = 'MANUAL_REVIEW_REQUIRED'))::int as needs_review
        from ev e
       where e.case_id = c.id
    ) st on true;

  return coalesce(v_rows, '[]'::jsonb);
end $$;
revoke all on function public.detective_audit_overview() from public, anon, authenticated;
grant execute on function public.detective_audit_overview() to authenticated;

-- ---------------------------------------------------------------------------
-- 6. Atomic commit: coordinates + review state + audit trail + image path
-- ---------------------------------------------------------------------------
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

comment on table public.detective_evidence_reviews is
  'Current visual review state per Detective evidence item. Written only by detective_audit_commit().';
comment on table public.detective_audit_batches is
  'One row per reviewed scene save; batch_id is the reviewer idempotency key.';
comment on table public.detective_evidence_audit is
  'Append-only hotspot/image review trail. No update or delete policy; history survives content deletion.';
comment on function public.detective_audit_overview() is
  'Per-investigation audit counters for the admin Evidence Visual Audit screen (all statuses).';
comment on function public.detective_audit_commit(uuid, uuid, uuid, text, jsonb) is
  'Atomically applies reviewed coordinates, review state, the scene image path and the audit trail.';

-- ---------------------------------------------------------------------------
-- 7. Self-check: fail instead of leaving a Half-applied admin screen behind.
--    If a pre-existing table had a different shape, IF NOT EXISTS would keep it,
--    so the required columns, RLS and privilege posture are asserted explicitly.
-- ---------------------------------------------------------------------------
do $$
declare
  v_missing text;
begin
  if to_regclass('public.detective_evidence_reviews') is null
     or to_regclass('public.detective_audit_batches') is null
     or to_regclass('public.detective_evidence_audit') is null then
    raise exception '0059_repair_incomplete: audit tables are still missing';
  end if;
  if to_regprocedure('public.detective_audit_overview()') is null
     or to_regprocedure('public.detective_audit_commit(uuid, uuid, uuid, text, jsonb)') is null then
    raise exception '0059_repair_incomplete: audit functions are still missing';
  end if;

  select string_agg(t || '.' || c, ', ') into v_missing
    from (values
      ('detective_evidence_reviews', 'evidence_id'), ('detective_evidence_reviews', 'case_id'),
      ('detective_evidence_reviews', 'scene_id'), ('detective_evidence_reviews', 'status'),
      ('detective_evidence_reviews', 'note'), ('detective_evidence_reviews', 'reviewed_x'),
      ('detective_evidence_reviews', 'reviewed_y'), ('detective_evidence_reviews', 'reviewed_width'),
      ('detective_evidence_reviews', 'reviewed_height'), ('detective_evidence_reviews', 'image_path_at_review'),
      ('detective_evidence_reviews', 'reviewed_by'), ('detective_evidence_reviews', 'reviewed_at'),
      ('detective_audit_batches', 'batch_id'), ('detective_audit_batches', 'case_id'),
      ('detective_audit_batches', 'scene_id'), ('detective_audit_batches', 'admin_id'),
      ('detective_audit_batches', 'image_from'), ('detective_audit_batches', 'image_to'),
      ('detective_audit_batches', 'item_count'), ('detective_audit_batches', 'created_at'),
      ('detective_evidence_audit', 'id'), ('detective_evidence_audit', 'batch_id'),
      ('detective_evidence_audit', 'case_id'), ('detective_evidence_audit', 'scene_id'),
      ('detective_evidence_audit', 'evidence_id'), ('detective_evidence_audit', 'admin_id'),
      ('detective_evidence_audit', 'old_x'), ('detective_evidence_audit', 'old_y'),
      ('detective_evidence_audit', 'old_width'), ('detective_evidence_audit', 'old_height'),
      ('detective_evidence_audit', 'new_x'), ('detective_evidence_audit', 'new_y'),
      ('detective_evidence_audit', 'new_width'), ('detective_evidence_audit', 'new_height'),
      ('detective_evidence_audit', 'old_image_path'), ('detective_evidence_audit', 'new_image_path'),
      ('detective_evidence_audit', 'review_status'), ('detective_evidence_audit', 'note'),
      ('detective_evidence_audit', 'committed_at')
    ) as required(t, c)
   where not exists (
     select 1 from information_schema.columns ic
      where ic.table_schema = 'public' and ic.table_name = required.t and ic.column_name = required.c
   );
  if v_missing is not null then
    raise exception '0059_repair_incomplete: missing columns %', v_missing;
  end if;

  if exists (
    select 1 from pg_class c join pg_namespace n on n.oid = c.relnamespace
     where n.nspname = 'public'
       and c.relname in ('detective_evidence_reviews','detective_audit_batches','detective_evidence_audit')
       and not c.relrowsecurity
  ) then
    raise exception '0059_repair_incomplete: RLS is not enabled on every audit table';
  end if;

  if has_table_privilege('anon', 'public.detective_evidence_reviews', 'SELECT')
     or has_table_privilege('anon', 'public.detective_audit_batches', 'SELECT')
     or has_table_privilege('anon', 'public.detective_evidence_audit', 'SELECT')
     or has_function_privilege('anon', 'public.detective_audit_overview()', 'EXECUTE')
     or has_function_privilege('anon', 'public.detective_audit_commit(uuid,uuid,uuid,text,jsonb)', 'EXECUTE') then
    raise exception '0059_repair_incomplete: anon still has audit access';
  end if;

  if not has_table_privilege('authenticated', 'public.detective_evidence_reviews', 'SELECT')
     or has_table_privilege('authenticated', 'public.detective_evidence_reviews', 'INSERT')
     or has_table_privilege('authenticated', 'public.detective_evidence_audit', 'UPDATE')
     or not has_function_privilege('authenticated', 'public.detective_audit_overview()', 'EXECUTE')
     or not has_function_privilege('authenticated', 'public.detective_audit_commit(uuid,uuid,uuid,text,jsonb)', 'EXECUTE') then
    raise exception '0059_repair_incomplete: authenticated privilege posture is wrong';
  end if;
end $$;

commit;
