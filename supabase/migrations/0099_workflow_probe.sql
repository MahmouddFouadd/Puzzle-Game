-- 0099_workflow_probe
--
-- Deliberately inert. It exists only to prove that the "Apply production migration"
-- workflow can take a migration name, run it through the Supabase Management API and
-- verify the recorded SQL. It creates, alters and deletes nothing: the only effects are
-- one row in supabase_migrations.schema_migrations and two notices in the job log.
--
-- Safe to leave in history. Do not reuse this number for content.

begin;

do $probe$
begin
  raise notice 'workflow probe: applied without changing any object';
  raise notice 'workflow probe: safe to ignore';
end
$probe$;

commit;
