# Deployment Package B — `0035` → `0039`

**Status:** PREPARED, NOT APPLIED. Requires explicit approval, **after** Package A.
**Risk:** Medium. Function replacements, one unique constraint, permission changes, one storage policy.
**Rule:** apply in number order, once, in one batch. `0036` and `0037` **must** be applied together.

---

## 1. What each migration does

| # | File | Effect |
| --- | --- | --- |
| 1 | `0035_detective_public_case_assets.sql` | Recreates the `detective-case-assets` public bucket and replaces the upload/update/delete policies that referenced the non-existent permission `detective.manage` with `story.manage` |
| 2 | `0036_detective_scoring_integrity.sql` | Adds `detective_lock_session`; replaces `detective_inspect`, `submit_detective_answer`, `detective_use_hint`, `detective_submit_verdict`, `detective_finish` — session locking, duplicate/idempotency handling, `LINK_BONUS` guard, server-side grading for 5 answer types |
| 3 | `0037_detective_submissions_unique.sql` | Pre-flight duplicate guard, then `unique (session_id, question_id, submitted_by)` |
| 4 | `0038_apply_score_authorization.sql` | Revokes the out-of-band `authenticated` EXECUTE on `apply_score` and authorises in-function (staff `game.control`, or the team's own captain who is a member; `p_points` non-zero and within ±1000) |
| 5 | `0039_revoke_truncate_public.sql` | Schema-wide `revoke truncate … from anon, authenticated` |

**Do not apply `0034`.** It does not exist in the repository and was never deployed; `0036` supersedes it.
Applying the old `0034` body would delete production behaviours (`requires_stage_key`, per-evidence
`discovery_points`, the warm/locked contract).

---

## 2. Preconditions

| # | Precondition | Check | Expect |
| --- | --- | --- | --- |
| B-1 | `0034` is not in production history | `select count(*) from supabase_migrations.schema_migrations where name like '%scoring_integrity%';` | `0` |
| B-2 | No duplicate submissions (fail-closed guard will abort otherwise) | `select count(*) from (select session_id,question_id,submitted_by from public.detective_submissions group by 1,2,3 having count(*)>1) d;` | `0` |
| B-3 | The three key columns are `NOT NULL` (no NULL-uniqueness bypass) | `select count(*) from pg_attribute where attrelid='public.detective_submissions'::regclass and attname in ('session_id','question_id','submitted_by') and attnotnull;` | `3` |
| B-4 | Constraint not already present | `select count(*) from pg_constraint where conname='detective_submissions_session_question_user_key';` | `0` |
| B-5 | `apply_score` is still client-executable (the hole) | `select has_function_privilege('authenticated','public.apply_score(uuid,text,int,uuid,uuid,text)','EXECUTE');` | `t` |
| B-6 | `detective_lock_session` absent | `select count(*) from pg_proc where proname='detective_lock_session';` | `0` |
| B-7 | Case-asset bucket exists | `select count(*) from storage.buckets where id='detective-case-assets';` | `1` |
| B-8 | Bucket policy still uses the dead permission | `select pg_get_expr(polwithcheck, polrelid) like '%detective.manage%' from pg_policy p join pg_class c on c.oid=p.polrelid where c.relname='objects' and polname='detective_case_assets_admin_upload';` | `t` |
| B-9 | TRUNCATE exposure still present on non-Detective tables | `select count(*) from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relkind='r' and has_table_privilege('authenticated', c.oid, 'TRUNCATE');` | `48` (per 0039's read-only audit; any non-zero is acceptable) |
| B-10 | Backups captured (§4) | files written | all present |

`0036`/`0037` aborts are **fail-closed**: B-2 failing means the migration stops and deletes nothing.
Do not pre-clean `detective_submissions` — that is a product decision, not a migration step.

---

## 3. Exact execution order

Apply as a single ordered batch. A transaction per file is what the Supabase runner does; if applying
manually, wrap each file in `BEGIN; … COMMIT;` and **do not** re-run `0037`.

```sh
for f in 0035_detective_public_case_assets \
         0036_detective_scoring_integrity \
         0037_detective_submissions_unique \
         0038_apply_score_authorization \
         0039_revoke_truncate_public ; do
  echo "== $f"
  psql "$PROD_URL" -v ON_ERROR_STOP=1 -f "supabase/migrations/$f.sql" || { echo "STOP at $f"; exit 1; }
done
```

Why this order:

* `0035` before nothing in particular — it only touches `storage.buckets`/`storage.objects`.
* `0036` **before** `0037`: `0036` maps SQLSTATE `23505` to an idempotent `{duplicate:true}` reply. If
  `0037` lands first, concurrent duplicates surface a raw unique-violation to players during the window.
* `0038` and `0039` are independent and go last.

Idempotency (verified in Phase 0.6): `0035`, `0036`, `0038`, `0039` re-apply cleanly (exit 0).
`0037` **fails** on a second run (`relation "…_key" already exists`) — intentional.

---

## 4. Backup requirements

### 4.1 Function bodies (rollback artifacts — capture BEFORE applying)

```sql
\copy (select p.oid::regprocedure::text || E'\n' || pg_get_functiondef(p.oid) from pg_proc p where p.proname in ('detective_inspect','submit_detective_answer','detective_use_hint','detective_submit_verdict','detective_finish','apply_score')) to 'functions_before_package_b.txt'
```

### 4.2 Tables touched by the package

```sql
\copy (select * from public.detective_submissions) to 'detective_submissions.csv' csv header
\copy (select * from public.apply_score) to 'score_ledger.csv' csv header
```

(`apply_score` inserts into `score_ledger`; capture it even though `0038` changes no rows.)

### 4.3 Storage / policies

```sql
\copy (select * from storage.buckets where id='detective-case-assets') to 'bucket_before.csv' csv header
\copy (select polname, pg_get_expr(polqual,polrelid), pg_get_expr(polwithcheck,polrelid) from pg_policy p join pg_class c on c.oid=p.polrelid where c.relname='objects') to 'storage_policies_before.txt'
```

### 4.4 Table privileges

```sql
\copy (select c.relname, c.relacl::text from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relkind='r') to 'table_acl_before.txt'
```

Confirm Supabase PITR / daily backup availability before any production change.

---

## 5. Before / after assertions

```sql
-- 0035 --------------------------------------------------------------------
-- bucket is public with the wider mime set      BEFORE public=true, {image/jpeg}
--                                               AFTER  public=true, {image/jpeg,image/png,image/webp}
select id, public, file_size_limit, allowed_mime_types from storage.buckets where id='detective-case-assets';

-- upload policy moved to story.manage           BEFORE t (detective.manage)   AFTER f
select pg_get_expr(polwithcheck, polrelid) like '%detective.manage%' as uses_dead_permission
from pg_policy p join pg_class c on c.oid=p.polrelid
where c.relname='objects' and polname='detective_case_assets_admin_upload';

-- three policies exist                          AFTER 3
select count(*) from pg_policy p join pg_class c on c.oid=p.polrelid
where c.relname='objects' and polname like 'detective_case_assets_%';

-- 0036 --------------------------------------------------------------------
-- helper exists                                 BEFORE 0   AFTER 1
select count(*) from pg_proc where proname='detective_lock_session';

-- score_ledger duplicates impossible to create twice: no rows added by the migration
select count(*) from public.score_ledger;

-- 0037 --------------------------------------------------------------------
-- constraint present                            BEFORE 0   AFTER 1
select count(*) from pg_constraint where conname='detective_submissions_session_question_user_key';

-- still zero duplicate groups                   BOTH 0
select count(*) from (select session_id,question_id,submitted_by
                      from public.detective_submissions group by 1,2,3 having count(*)>1) d;

-- no rows deleted / rewritten                   BOTH equal to the §4.2 row count
select count(*) from public.detective_submissions;

-- 0038 --------------------------------------------------------------------
-- client can no longer write scores             BEFORE t   AFTER f
select has_function_privilege('authenticated','public.apply_score(uuid,text,int,uuid,uuid,text)','EXECUTE');

-- anon and PUBLIC also denied                   BOTH f, f
select has_function_privilege('anon','public.apply_score(uuid,text,int,uuid,uuid,text)','EXECUTE'),
       has_function_privilege('public','public.apply_score(uuid,text,int,uuid,uuid,text)','EXECUTE');

-- 0039 --------------------------------------------------------------------
-- no client role holds TRUNCATE anywhere        BEFORE 48   AFTER 0
select count(*) from pg_class c join pg_namespace n on n.oid=c.relnamespace
where n.nspname='public' and c.relkind='r'
  and (has_table_privilege('authenticated', c.oid,'TRUNCATE') or has_table_privilege('anon', c.oid,'TRUNCATE'));
```

Functional smoke after Package B (in the app):

* A Captain can place a card / answer a question and the score moves **once**.
* `POST /rest/v1/rpc/apply_score` as a player returns `404`/`403` (no longer exposed).
* A Detective area hint does not point at stage-locked evidence.
* A duplicate answer replays instead of raising a unique violation.

---

## 6. Rollback procedure

Roll back **in reverse order**. All steps are forward-safe and touch no user data.

### 6.1 `0039` (TRUNCATE)

No functional rollback needed. If a specific operational role truly requires TRUNCATE, re-grant it to
that role only — **never** to `anon`/`authenticated`:

```sql
grant truncate on table public.<table> to <role>;
```

### 6.2 `0038` (`apply_score`)

```sql
-- restore the captured body
\i functions_before_package_b.txt   -- extract the apply_score definition only
```

Do **not** re-grant `EXECUTE` to `authenticated`: that restores the vulnerability where any signed-in
user could move any team's score. Rollback of the body is enough to return to the previous behaviour for
trusted callers.

### 6.3 `0037` (unique constraint)

```sql
alter table public.detective_submissions
  drop constraint detective_submissions_session_question_user_key;
```

Roll back together with `0036`, otherwise duplicate handling loses its backing guarantee.

### 6.4 `0036` (function bodies)

Restore the five captured definitions from `functions_before_package_b.txt`
(`detective_inspect`, `submit_detective_answer`, `detective_use_hint`, `detective_submit_verdict`,
`detective_finish`). `detective_lock_session` may be left in place (unused) or dropped:

```sql
drop function if exists public.detective_lock_session(uuid);
```

### 6.5 `0035` (storage)

Restore the previous upload policy (the dead-permission version) only if you must:

```sql
drop policy if exists detective_case_assets_admin_upload on storage.objects;
create policy detective_case_assets_admin_upload on storage.objects for insert to authenticated
with check (bucket_id='detective-case-assets' and public.has_permission('detective.manage'));
```

**Do not delete the `detective-case-assets` bucket row** to roll back: it may cascade to
`storage.objects` and destroy published case media. Leave the bucket; only the policies need reverting.

---

## 7. Expected production impact

| Migration | Impact | Downtime | Client-visible |
| --- | --- | --- | --- |
| `0035` | ADMIN / CONTENT_EDITOR can now upload Detective case images (previously SUPER_ADMIN only); bucket accepts PNG/WebP as well as JPEG | none | Yes — uploads start working |
| `0036` | Discovery/answer scoring can no longer double-award; `23505` becomes an idempotent replay; `LINK_BONUS` is no longer awarded without proof; 5 answer types graded server-side | none (brief lock per function) | Yes — no more phantom points or raw DB errors |
| `0037` | One answer per `(session, question, user)`; `ALTER TABLE` takes a brief `ACCESS EXCLUSIVE` lock (table has ~49 rows) | sub-second | Yes — duplicate taps replay |
| `0038` | Any client calling `POST /rpc/apply_score` directly loses access; gameplay is unaffected because it goes through definer functions (`decide_card`, `submit_answer`, `draw_rescue_card`, `adjust_score`) | none | Only for out-of-band clients (intended) |
| `0039` | No client role can TRUNCATE any public table; PostgREST never exposed TRUNCATE, so no app behaviour changes | none | No |

**No data is deleted or rewritten by this package.**

---

## 8. Approval gate

Package B must not be applied until:

1. Package A is applied and its smoke test passes.
2. The §4 backups exist and have been read back.
3. The owner has answered the `detective.manage` policy question (B-8 assumes alignment to `story.manage`).
