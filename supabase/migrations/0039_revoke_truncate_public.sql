-- 0039: TRUNCATE bypasses RLS, so no client role may hold it on any public table.
-- 0031 covered detective_% only, 0020 covered bakasa_% only. Production still grants TRUNCATE to
-- anon and authenticated on 48 non-Detective tables (verified read-only 2026-11-28).
-- PostgREST has no SQL endpoint, so this is a policy-level exposure rather than a live remote vector —
-- but a single leaked direct connection would let a client empty any table.
do $$
declare t text;
begin
  for t in select c.relname from pg_class c join pg_namespace n on n.oid = c.relnamespace
           where n.nspname = 'public' and c.relkind = 'r' loop
    execute format('revoke truncate on table public.%I from anon, authenticated', t);
  end loop;
end $$;
