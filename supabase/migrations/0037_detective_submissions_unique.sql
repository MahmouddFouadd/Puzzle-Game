-- 0037: Exactly one answer per (session, question, user).
--
-- Preconditions verified read-only on 2026-11-28: 49 rows, 49 distinct triples, 0 duplicate groups,
-- 0 NULLs, and all three columns are NOT NULL (no NULL-uniqueness bypass).
-- The constraint is per user on purpose: a (session_id, question_id) constraint would make COMPETITIVE mode
-- impossible (each member must be able to answer the same question). The "one answer per shared session"
-- rule stays in submit_detective_answer(), where detective_shared() can decide it.
--
-- Deploy ONLY together with 0036, which maps SQLSTATE 23505 back to an idempotent `{duplicate:true}` reply.
-- Plain ADD CONSTRAINT (not CONCURRENTLY): migrations run inside a transaction and the table is tiny.
-- For a large table later: CREATE UNIQUE INDEX CONCURRENTLY + ADD CONSTRAINT ... USING INDEX, outside a tx.

do $$
begin
  if exists (
    select 1 from public.detective_submissions
    group by session_id, question_id, submitted_by having count(*) > 1
  ) then
    raise exception 'detective_submissions has duplicate (session_id, question_id, submitted_by) rows; refusing to add the constraint. Do not delete or merge rows without an explicit product decision.';
  end if;
end $$;

alter table public.detective_submissions
  add constraint detective_submissions_session_question_user_key
  unique (session_id, question_id, submitted_by);
