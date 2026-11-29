-- Minimal stand-ins for Supabase's auth/storage/realtime schemas so the migrations and the SQL
-- suites can run on plain PostgreSQL.
--
-- TEST STUBS, NOT SUPABASE. Two different levels of fidelity are used on purpose:
--
--   * auth / storage  — only the tables and columns the migrations actually touch. `storage.buckets`
--     carries `file_size_limit` and `allowed_mime_types` because 0035 writes them and Supabase has
--     them (bigint / text[]); omitting them made the migration suite fail on a healthy repository.
--
--   * realtime        — reproduces the *authorisation surface*: the `realtime.messages` table with
--     its row-level security enabled, `realtime.topic()` (the topic of the caller's subscription),
--     and `realtime.send()` (server-side broadcast, used by the detective change-ping trigger).
--     This is what the channel policies in 0028/0030 are written against, so they can be exercised
--     locally instead of being skipped.
--     It does NOT reproduce the Realtime server itself: no websocket delivery, no channel
--     multiplexing, no replication slot/WAL, no `postgres_changes` consumers, no presence engine,
--     no payload size or rate limits. A row landing in this table means "the policy allowed the
--     write", not "a client received a message".
--
-- No policy is created here and no policy is ever relaxed here: with RLS enabled and no INSERT
-- policy a client write is denied, exactly as on Supabase. All policies come from the migrations.
do $$ begin
  if not exists (select 1 from pg_roles where rolname = 'anon') then create role anon nologin; end if;
  if not exists (select 1 from pg_roles where rolname = 'authenticated') then create role authenticated nologin; end if;
  if not exists (select 1 from pg_roles where rolname = 'service_role') then create role service_role nologin bypassrls; end if;
end $$;
create schema auth;
create table auth.users (id uuid primary key default gen_random_uuid(), email text, raw_user_meta_data jsonb default '{}');
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('app.uid', true), '')::uuid $$;
create schema storage;
create table storage.buckets (
  id text primary key,
  name text,
  public boolean,
  file_size_limit bigint,
  allowed_mime_types text[]
);
create table storage.objects (id uuid default gen_random_uuid(), bucket_id text, name text);
alter table storage.objects enable row level security;
grant usage on schema public, auth, storage to authenticated, anon;
grant select on storage.objects, storage.buckets to authenticated;

-- ---------- realtime (authorisation surface only) ----------
create schema realtime;
create table realtime.messages (
  id bigserial primary key,
  topic text not null,
  extension text not null,
  payload jsonb,
  event text,
  private boolean not null default true,
  inserted_at timestamptz not null default now()
);
alter table realtime.messages enable row level security;

-- The topic the caller is currently subscribed/authorising for, mirroring Supabase's helper.
create function realtime.topic() returns text language sql stable as $$
  select nullif(current_setting('realtime.topic', true), '') $$;

-- Server-side broadcast. Supabase runs this as a definer with client EXECUTE revoked; the detective
-- trigger (0030) calls it from a security definer function, so revoking it from clients keeps the
-- local harness at least as strict as production.
create function realtime.send(payload jsonb, event text, topic text, private boolean default true)
returns void language sql as $$
  insert into realtime.messages (topic, extension, payload, event, private)
  values (topic, 'broadcast', payload, event, private) $$;

revoke all on function realtime.send(jsonb, text, text, boolean) from public, anon, authenticated;
revoke all on function realtime.topic() from public, anon;
grant execute on function realtime.topic() to authenticated;

grant usage on schema realtime to authenticated;
grant select, insert on realtime.messages to authenticated;
grant usage, select on sequence realtime.messages_id_seq to authenticated;
