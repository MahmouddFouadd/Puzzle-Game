-- Issue #26 regression: inspect the real client-facing payload of EVERY published case.
-- Content-agnostic, so it also holds for case versions edited directly in production.
-- For each case, as a fresh player:
--   1. before any discovery: no scene evidence (and no coordinates) is returned, evidence_total is the
--      real count, the timeline only holds events with no reveal evidence, timeline_hidden counts the
--      rest, locked stages hide prompts/options, and nothing answer-shaped appears anywhere;
--   2. after discovering one evidence item through detective_inspect (the only gameplay path), exactly
--      that item is returned (with zoom_image_path), and timeline events it reveals become visible;
--   3. a non-member and an anonymous caller get no payload.
-- Self-contained: creates its two test players, so it also runs against a production-data replica.
insert into auth.users(id) values ('00000000-0000-0000-0000-0000000000d2'), ('00000000-0000-0000-0000-0000000000d3') on conflict do nothing;
do $$
declare
  c record; e record; v_s uuid; p jsonb; r jsonb; v_ver uuid; v_total int; v_public int; v_hidden int;
  v_found uuid; v_cases int := 0; v_found_cases int := 0; v_txt text;
begin
  for c in select id, slug from detective_cases where status = 'PUBLISHED' order by slug loop
    select v.id into v_ver from detective_case_versions v where v.case_id = c.id and v.status = 'PUBLISHED' order by v.version_number desc limit 1;
    if v_ver is null then continue; end if;
    v_cases := v_cases + 1;
    perform set_config('app.uid', '00000000-0000-0000-0000-0000000000d3', false);
    v_s := (start_detective_session(c.id, 'SOLO')->>'session_id')::uuid;
    p := get_detective_session_payload(v_s);
    v_txt := p::text;

    -- 1. nothing undiscovered, nothing answer-shaped
    if exists (select 1 from jsonb_array_elements(p->'scenes') s where jsonb_array_length(s->'evidence') <> 0) then
      raise exception 'FAIL % undiscovered evidence returned before any discovery', c.slug;
    end if;
    if v_txt ~ '"answer_key"|"admin_explanation|"truth_status"|"internal_title"|"unlock_rule"|"accepted_alternatives"' then
      raise exception 'FAIL % payload carries hidden fields', c.slug;
    end if;
    for e in select s->>'id' sid, (s->>'evidence_total')::int tot from jsonb_array_elements(p->'scenes') s loop
      select count(*) into v_total from detective_evidence where scene_id = e.sid::uuid;
      if e.tot is distinct from v_total then raise exception 'FAIL % scene % evidence_total % <> %', c.slug, e.sid, e.tot, v_total; end if;
    end loop;
    select count(*) filter (where reveal_evidence is null), count(*) filter (where reveal_evidence is not null)
      into v_public, v_hidden from detective_timeline_events where version_id = v_ver;
    if jsonb_array_length(p->'timeline') <> v_public or (p->>'timeline_hidden')::int <> v_hidden then
      raise exception 'FAIL % timeline before discovery: % shown / % hidden, expected % / %', c.slug,
        jsonb_array_length(p->'timeline'), p->>'timeline_hidden', v_public, v_hidden;
    end if;
    if exists (select 1 from jsonb_array_elements(p->'questions') q
               where (q->>'locked')::boolean and (q->>'prompt' is not null or jsonb_array_length(coalesce(q->'options', '[]'::jsonb)) <> 0)) then
      raise exception 'FAIL % a locked question exposes its prompt or options', c.slug;
    end if;

    -- 2. discover through gameplay: inspect evidence centres until the server reports a find
    v_found := null;
    for e in select ev.id, ev.scene_id, ev.x, ev.y, ev.width, ev.height
               from detective_evidence ev join detective_scenes sc on sc.id = ev.scene_id
              where sc.version_id = v_ver order by sc.position, ev.evidence_key loop
      r := detective_inspect(v_s, e.scene_id, e.x + e.width / 2, e.y + e.height / 2);
      if (r->>'found')::boolean and not coalesce((r->>'already')::boolean, false) then v_found := (r->'evidence'->>'id')::uuid; exit; end if;
    end loop;
    if v_found is not null then
      v_found_cases := v_found_cases + 1;
      p := get_detective_session_payload(v_s);
      if (select count(*) from jsonb_array_elements(p->'scenes') s, jsonb_array_elements(s->'evidence') x) <> 1
         or not exists (select 1 from jsonb_array_elements(p->'scenes') s, jsonb_array_elements(s->'evidence') x
                        where (x->>'id')::uuid = v_found and x ? 'zoom_image_path' and x ? 'x') then
        raise exception 'FAIL % after one discovery the payload should return exactly that evidence', c.slug;
      end if;
      select count(*) into v_public from detective_timeline_events
       where version_id = v_ver and (reveal_evidence is null or reveal_evidence = v_found);
      if jsonb_array_length(p->'timeline') <> v_public then
        raise exception 'FAIL % timeline after discovery shows %, expected %', c.slug, jsonb_array_length(p->'timeline'), v_public;
      end if;
    end if;

    -- 3. outsiders get nothing
    perform set_config('app.uid', '00000000-0000-0000-0000-0000000000d2', false);
    begin
      perform get_detective_session_payload(v_s);
      raise exception 'FAIL % a non-member read another player''s session payload', c.slug;
    exception when others then
      if sqlerrm like 'FAIL%' then raise; end if;
    end;
    perform set_config('app.uid', '', false);
    begin
      perform get_detective_session_payload(v_s);
      raise exception 'FAIL % an anonymous caller read a session payload', c.slug;
    exception when others then
      if sqlerrm like 'FAIL%' then raise; end if;
    end;
  end loop;
  if v_cases = 0 then raise exception 'FAIL no published case was checked'; end if;
  raise notice 'ok payload gating holds for % published cases (% exercised a gameplay discovery)', v_cases, v_found_cases;
end $$;
