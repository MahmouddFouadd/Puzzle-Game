# Deployment Package A — `0040_room_member_rejoin_fix.sql`

**Status:** PREPARED, NOT APPLIED. Requires explicit approval.
**Urgency:** P1 — production defect, live now.
**Risk:** Low. One `create or replace function`, no schema change, no data change, reversible in seconds.

---

## 1. What it changes

A single function: `public.join_room(text, text, text)`.

The reconnect branch addressed a non-existent column:

```sql
-- current production body (from 0032)
update room_members set display_name = v_name where id = m.id;
```

`room_members` is keyed by `(room_id, user_id)` and **has no `id` column**, so every join by an
**existing** member raised `column "id" does not exist`. First-time joins were unaffected.

After:

```sql
update public.room_members
   set display_name = v_name
 where room_id = r.id
   and user_id = auth.uid();
```

No other behaviour changes: auth guard, name validation, `profiles.display_name` refresh, room lookup,
`PENDING`/`ACTIVE`/`REJECTED` mapping, `closed` check, PIN hash check, 5-failures-in-10-minutes rate
limit, `security_events` insert, `room_event('player_joined')`, and the `admin_controlled_joining` path
are all preserved. Grants are re-issued identically.

---

## 2. Preconditions

| # | Precondition | Check |
| --- | --- | --- |
| A-1 | Production `join_room` is the `0032` body (`where id = m.id`) | `select position('where id = m.id' in prosrc) > 0 from pg_proc where proname='join_room';` → **`t`** |
| A-2 | `room_members` has no `id` column | `select string_agg(attname, ',' order by attnum) from pg_attribute where attrelid='public.room_members'::regclass and attnum>0 and not attisdropped;` → `room_id,user_id,display_name,status,joined_at` |
| A-3 | Exactly one `join_room` overload exists | `select count(*) from pg_proc where proname='join_room';` → **`1`** |
| A-4 | Current ACL is authenticated-only | `select proacl from pg_proc where proname='join_room';` → `{postgres=X/postgres,authenticated=X/postgres}` |
| A-5 | `0032` is recorded as applied | `select version,name from supabase_migrations.schema_migrations where name like '%identity%';` → `player_identity_fixes` present |
| A-6 | A functional backup exists (§4) | file written and non-empty |

**Stop** if A-1 is already `f` (someone applied a fix), if A-3 ≠ 1, or if A-4 differs from expected.

---

## 3. Exact execution order

1. Capture the current definition (§4.1).
2. Run §4.2 verification queries and store the output.
3. Apply exactly one file, with `ON_ERROR_STOP`:

```sh
psql "$PROD_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/0040_room_member_rejoin_fix.sql
```

4. Run the after-assertions (§5).
5. Run the live smoke test (§6).

Do **not** re-create `0034`; do not edit `0032` (it stays as applied — `0040` is the forward fix).
`0040` is idempotent, but apply it once and record it in the migration history.

---

## 4. Backup requirements

### 4.1 Capture the current function body (rollback artifact)

```sql
\copy (select pg_get_functiondef('public.join_room(text,text,text)'::regprocedure)) to 'join_room_before_0040.sql'
```

Also capture the ACL:

```sql
\copy (select coalesce(proacl::text,'(null)') from pg_proc where proname='join_room') to 'join_room_acl_before.txt'
```

### 4.2 Data

No table is modified by this migration, so a table backup is not required for correctness.
For audit purposes capture the current memberships:

```sql
\copy (select room_id, user_id, display_name, status, joined_at from public.room_members) to 'room_members_before_0040.csv' csv header
```

Supabase pitr / daily backup should be confirmed as available anyway before any production change.

---

## 5. Before / after assertions

Run the same block before and after; expected values differ only where noted.

```sql
-- 1. broken statement present?           BEFORE t   AFTER f
select position('where id = m.id' in prosrc) > 0 as has_bug
from pg_proc where proname = 'join_room';

-- 2. composite-key update present?       BEFORE f   AFTER t
select position('and user_id = auth.uid()' in prosrc) > 0 as has_fix
from pg_proc where proname = 'join_room';

-- 3. signature unchanged                 BOTH join_room(text,text,text)
select oid::regprocedure::text from pg_proc where proname = 'join_room';

-- 4. SECURITY DEFINER unchanged           BOTH t
select prosecdef from pg_proc where proname = 'join_room';

-- 5. ACL unchanged                        BOTH {postgres=X/postgres,authenticated=X/postgres}
select proacl from pg_proc where proname = 'join_room';

-- 6. anon / PUBLIC still cannot execute   BOTH f, f
select has_function_privilege('anon', 'public.join_room(text,text,text)', 'EXECUTE'),
       has_function_privilege('public', 'public.join_room(text,text,text)', 'EXECUTE');

-- 7. no membership rows changed           BOTH count is identical to §4.2
select count(*) from public.room_members;
```

---

## 6. Live smoke test (after)

As a user who is **already** a member of a `WAITING` room, call the RPC twice:

```sql
select join_room('<code>', null, 'Smoke Test Name');
-- expect {"status":"joined","room_id":"…"}   (previously: ERROR column "id" does not exist)
```

Then confirm in the app: open `/join/<code>`, submit, and reach `/play/<room_id>`.

Expected `status` values remain exactly: `joined | pending | rejected | not_found | closed | bad_pin | too_many_attempts`.

---

## 7. Rollback procedure

Rollback restores the *broken* behaviour, so it is a last resort (e.g. an unexpected regression in
another branch of the function).

```sh
psql "$PROD_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/0032_player_identity_fixes.sql
```

That re-applies the previous `join_room` (and `set_player_display_name`), i.e. the pre-`0040` state.
Alternatively restore the exact captured artifact:

```sh
psql "$PROD_URL" -v ON_ERROR_STOP=1 -f join_room_before_0040.sql
```

Rollback takes effect immediately for new calls; it needs no lock beyond the function replacement and
touches no data.

---

## 8. Expected production impact

| Area | Impact |
| --- | --- |
| Availability | None. `CREATE OR REPLACE FUNCTION` takes a brief lock on the function only |
| Data | None — no DML |
| Schema | None |
| Clients | None — same name, same 3 arguments, same `jsonb` return keys, same status vocabulary (`JoinResult` union unchanged) |
| Behaviour | **Returning members can join again**; display name refreshes; `joined_at` is preserved; exactly one membership row per `(room, user)` |
| Rollback | Seconds, no data loss |
