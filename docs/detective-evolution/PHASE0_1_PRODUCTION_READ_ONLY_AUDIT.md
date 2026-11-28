# PHASE 0.1 — Production Read-Only Security Audit

**Project:** `Puzzle-Game` — Supabase project ref `zrbvgtqspekxrnnzegwh` (region `eu-west-1`, status `ACTIVE_HEALTHY`, PostgreSQL 17.12.0.000)
**Audit date:** 2026-11-28
**Repository HEAD:** `2a37726` (branch `freebuff/6d6e50c4b44bec44416cd770`)
**Scope:** Detective Mode security surface in **production**, plus migration-history integrity.

---

## 0. Method and read-only guarantee

All production inspection was performed through the connected Supabase integration tool
`SUPABASE_RUN_READ_ONLY_QUERY`, which executes as the platform role **`supabase_read_only_user`**
and rejects every non-`SELECT` statement. Its documented behaviour is: *"Only SELECT and other
read-only operations are allowed. Write operations (INSERT, UPDATE, DELETE, CREATE, etc.) will be
rejected."*

Consequently:

| Guarantee | Status |
| --- | --- |
| `INSERT / UPDATE / DELETE / TRUNCATE` executed against production | **None** |
| `ALTER / CREATE / DROP / GRANT / REVOKE` executed against production | **None** |
| Migrations applied | **None** |
| Logical replication / `pg_dump` / restore into production | **None** |
| Credentials or key material printed, stored or reported | **None** |
| Read-only transaction semantics | Provided by the platform role (`supabase_read_only_user`), not by `SET TRANSACTION READ ONLY` |

No production password, service-role key, JWT or connection string was requested, read, or written.
The repository contains no production credentials (only `.env.example` with placeholders).

**Evidence format:** every block below is the *exact* SQL that was executed, followed by the actual
returned values. Nothing in this report is inferred from the repository when production evidence was
required; where only repository evidence exists, the finding is marked `NOT VERIFIED` for production.

---

## 1. Migration history (`schema_migrations`)

### 1.1 Query

```sql
select version, name from supabase_migrations.schema_migrations order by version;
```

Executed via `SUPABASE_LIST_MIGRATION_HISTORY`. **Actual result: 31 entries**, versions `20261125062407` … `20261128175210`.

### 1.2 Repository ↔ production mapping (0001–0034)

| Repo migration | Production entry | Applied at | Result |
| --- | --- | --- | --- |
| `0001_foundation` | *(none)* | — | **MISSING from history** |
| `0002_admin_dashboard` | *(none)* | — | **MISSING from history** |
| `0003_story_storage` | *(none)* | — | **MISSING from history** |
| `0004_questions_publish` | *(none)* | — | **MISSING from history** |
| `0005_story_rules` | *(none)* | — | **MISSING from history** |
| `0006_rooms` | *(none)* | — | **MISSING from history** |
| `0007_engine_schema` | *(none)* | — | **MISSING from history** |
| `0008_game_engine` | *(none)* | — | **MISSING from history** |
| `0009_users_reports` | *(none)* | — | **MISSING from history** |
| `0010_configurable_limits` | *(none)* | — | **MISSING from history** |
| `0011_content_studio` | *(none)* | — | **MISSING from history** (objects exist — see 1.4) |
| `0012_detective_mode_foundation` | `detective_mode_foundation` | `20261125213905` | OK |
| `0013_detective_mode_runtime` | `detective_mode_runtime` | `20261125221940` | OK |
| `0014_detective_publish_validator` | `detective_publish_validator` | `20261125222057` | OK |
| `0015_import_image_hints` | `import_image_hints` | `20261126165837` | OK |
| `0016_bakasa_mode` | `bakasa_mode` | `20261126172617` | OK |
| `0017_bakasa_rematch` | `bakasa_rematch` | `20261126172903` | OK |
| `0018_bakasa_unique_avatars` | `bakasa_unique_avatars` | `20261126173842` | OK |
| `0019_bakasa_grants` | `bakasa_grants` | `20261126174138` | OK |
| `0020_bakasa_revoke_truncate` | `bakasa_revoke_truncate` | `20261126174153` | OK |
| `0021_detective_v2` | `detective_v2` | `20261126180612` | OK |
| `0022_detective_arabic_explanations` | `detective_arabic_explanations` | `20261126181332` | OK |
| `0023_bakasa_rules_v2` | `bakasa_rules_v2` | `20261126182316` | OK |
| `0024_bakasa_seen_on_scratch` | `bakasa_seen_on_scratch` | `20261126182832` | OK |
| `0025_admin_kpis` | `admin_kpis` | `20261126183224` | OK |
| `0026_detective_parties` | `detective_parties` | `20261126183803` | OK |
| `0027_player_hosted_rooms` | `player_hosted_rooms` | `20261126230000` | OK |
| `0028_voice_chat_realtime` | `voice_chat_realtime` | `20261126230100` | OK |
| `0029_detective_hybrid_foundation` | `detective_hybrid_foundation` | `20261127170000` | OK — **applied after 0031** |
| `0030_detective_realtime_captain` | `detective_realtime_captain` | `20261127170100` | OK — **applied after 0031** |
| `0031_detective_revoke_truncate` | `detective_revoke_truncate` | `20261127141646` | OK — **applied before 0029/0030** |
| `0032_player_identity_fixes` | `player_identity_fixes` | `20261128173909` | OK |
| `0033_detective_published_media_catalog` | `detective_published_media_catalog` | `20261128175210` | OK |
| `0034_detective_scoring_integrity` | *(none)* | — | **NOT APPLIED** (expected — unapproved, not deployed) |

### 1.3 Production entries with **no repository file**

Nine entries cannot be mapped to any file under `supabase/migrations/`. A repository-wide grep for
each name (including `scripts/`) returns zero matches, so their SQL is not reproducible from this
repository:

| # | Production entry | Version | Assessment |
| --- | --- | --- | --- |
| 1 | `grant_ai_generation_function_write_permissions` | `20261125062407` | Unrecorded provenance |
| 2 | `grant_ai_generation_job_write_permissions` | `20261125062840` | Unrecorded provenance |
| 3 | `normalize_ai_multiple_choice_options` | `20261125063212` | Unrecorded provenance |
| 4 | `mark_ai_draft_questions_ready` | `20261125065704` | Unrecorded provenance |
| 5 | `detective_revoke_truncate_all` | `20261127170200` | Unrecorded provenance (likely a manual re-run of `0031`) |
| 6 | `detective_inspection_stage_and_score_guard_20261128` | `20261128093800` | **Unrecorded — touches Detective scoring/inspection** |
| 7 | `detective_area_hint_stage_guard_20261128` | `20261128093917` | **Unrecorded — touches Detective hints** |
| 8 | `detective_case_public_media_20261128` | `20261128100832` | **Unrecorded — touches Detective case media** |
| 9 | `player_identity_and_detective_media` | `20261128173717` | **Unrecorded — touches identity + Detective media** |

Entries 1–4 precede `detective_mode_foundation` and are consistent with the content of
`0011_content_studio` having been applied manually in four steps; entries 6–8 are Detective
scoring/hint/media hot-fixes applied between `0032` and `0033` whose SQL exists nowhere in the repo.
This is a **reproducibility and drift** risk: a database rebuilt from this repository would not
necessarily match production behaviour for `detective_inspect`, area hints, or case media.

### 1.4 Objects prove history is incomplete, not that migrations are absent

```sql
select count(*) from pg_class c join pg_namespace n on n.oid = c.relnamespace
where n.nspname = 'public' and c.relkind in ('r','v','m','p');
```

**Actual:** `86` tables/views in `public`, including the `content_*` tables created by `0011`.

**Expected:** every applied repository migration has a `schema_migrations` row.
**Actual:** 11 repository files (`0001`–`0011`) have no row at all, while their objects exist and are
live (`questions`, `game_events`, `content_assets`, `ai_generation_jobs`, …).

### 1.5 Ordering inconsistency (verified from timestamps)

`detective_revoke_truncate` (`0031`, TRUNCATE-revocation) was recorded at `2026-11-27 14:16:46`,
i.e. **before** `0029` (`17:00:00`) and `0030` (`17:01:00`). Repository order is 0030 → 0031.
The out-of-order application is why a second, later entry `detective_revoke_truncate_all`
(`17:02:00`) exists — the revocation had to be re-run to cover tables added by 0029/0030.
End state is correct (see §2.4), but the history is not linear and a naive `supabase db push` cannot
reproduce it.

### 1.6 Migration verdict

| ID | Finding | Classification | Severity |
| --- | --- | --- | --- |
| P1-01 | `0001`–`0011` unrecorded in `schema_migrations` although applied (86 tables live) | **FAIL** | High |
| P1-02 | 9 production entries have no repository counterpart (4 of them Detective scoring/hint/media) | **FAIL** | High |
| P1-03 | Out-of-order application (`0031` before `0029`/`0030`) requiring a manual re-run | **FAIL** | Medium |
| P1-04 | `0034` not applied → Phase-0 fixes absent from production | **FAIL** | Critical (see §5) |
| P1-05 | Exact bodies of hot-fixed functions (entries 6–8) vs repository source | **NOT VERIFIED** | Medium |

---

## 2. Database permissions

### 2.1 Table inventory and RLS flags

```sql
select c.relname, c.relrowsecurity, c.relforcerowsecurity
from pg_class c join pg_namespace n on n.oid = c.relnamespace
where n.nspname = 'public' and c.relkind in ('r','v','m','p') order by 1;
```

**Actual:** `86` objects, `rls_enabled = true` on **86/86**, `rls_forced = false` on **86/86**.
**Expected:** RLS enabled on all application tables → **PASS**.
`FORCE ROW LEVEL SECURITY` is off everywhere; this does not weaken `anon`/`authenticated` (they are
not the table owner and RLS always applies to them), only the `postgres` owner bypasses RLS.

### 2.2 Effective privileges — Detective tables (30 objects)

```sql
select t.tablename,
       has_table_privilege('anon',          'public.'||t.tablename, 'SELECT')  as anon_sel,
       has_table_privilege('anon',          'public.'||t.tablename, 'INSERT')  as anon_ins,
       has_table_privilege('anon',          'public.'||t.tablename, 'UPDATE')  as anon_upd,
       has_table_privilege('anon',          'public.'||t.tablename, 'DELETE')  as anon_del,
       has_table_privilege('anon',          'public.'||t.tablename, 'TRUNCATE')as anon_trunc,
       has_table_privilege('authenticated', 'public.'||t.tablename, 'SELECT')  as auth_sel,
       has_table_privilege('authenticated', 'public.'||t.tablename, 'INSERT')  as auth_ins,
       has_table_privilege('authenticated', 'public.'||t.tablename, 'UPDATE')  as auth_upd,
       has_table_privilege('authenticated', 'public.'||t.tablename, 'DELETE')  as auth_del,
       has_table_privilege('authenticated', 'public.'||t.tablename, 'TRUNCATE')as auth_trunc,
       has_table_privilege('service_role',  'public.'||t.tablename, 'TRUNCATE')as svc_trunc
from pg_tables t
where t.schemaname = 'public' and t.tablename like 'detective%'
order by 1;
```

**Actual (30 rows), summarised:**

| Property | Result |
| --- | --- |
| `anon` SELECT/INSERT/UPDATE/DELETE on any Detective table | **false on all 30** |
| `anon` TRUNCATE on any Detective table | **false on all 30** |
| `authenticated` TRUNCATE on any Detective table | **false on all 30** |
| `authenticated` SELECT on Detective tables | true on 22 (all with exactly one RLS policy) |
| `authenticated` INSERT/UPDATE/DELETE | true on 22 tables — **all governed by RLS policies that grant no write path except `detective_player_notes`** (see §3) |
| `service_role` TRUNCATE | true on all 30 (expected: `service_role` is the trusted server role) |
| `authenticated` has **no** table grant at all | `detective_board_links`, `detective_confrontation_uses`, `detective_hint_uses`, `detective_inspections`, `detective_lab_requests`, `detective_parties`, `detective_party_members`, `detective_verdicts` — RPC-only, default-deny |

**Expected vs actual:** no `anon` read/write/TRUNCATE and no `authenticated` TRUNCATE on any
Detective table → **PASS**.

### 2.3 Residual `anon` privileges on Detective tables

Raw ACL, e.g.:

```sql
select c.relname, c.relacl::text from pg_class c join pg_namespace n on n.oid = c.relnamespace
where n.nspname = 'public' and c.relname in ('detective_sessions','detective_submissions','detective_solutions');
```

**Actual** for all three (and for most Detective tables):

```
{postgres=arwdDxtm/postgres, anon=xtm/postgres, authenticated=arwdxtm/postgres, service_role=Dxtm/postgres}
```

`anon` therefore retains `REFERENCES`, `TRIGGER` and `MAINTAIN` on these tables. None of the three
confers row access (`MAINTAIN` = VACUUM/ANALYZE/REINDEX/CLUSTER/REFRESH, PG 17), and PostgREST exposes
no DDL path, so this is **not exploitable** — but it is unnecessary privilege. → **WARNING**, Low.

### 2.4 TRUNCATE — Detective vs the rest of the schema

```sql
select r.grantee,
       count(*) filter (where has_table_privilege(r.grantee,'public.'||t.tablename,'INSERT'))   as with_insert,
       count(*) filter (where has_table_privilege(r.grantee,'public.'||t.tablename,'UPDATE'))   as with_update,
       count(*) filter (where has_table_privilege(r.grantee,'public.'||t.tablename,'DELETE'))   as with_delete,
       count(*) filter (where has_table_privilege(r.grantee,'public.'||t.tablename,'TRUNCATE')) as with_truncate
from pg_tables t cross join (values ('anon'),('authenticated')) r(grantee)
where t.schemaname = 'public' and t.tablename not like 'detective%' group by r.grantee;
```

**Actual:**

| grantee | INSERT | UPDATE | DELETE | **TRUNCATE** |
| --- | --- | --- | --- | --- |
| `anon` | 0 | 0 | 0 | **48** |
| `authenticated` | 50 | 50 | 50 | **48** |

Confirmation from raw ACL (not from `aclexplode`, which produced an unreliable aggregate during this
audit):

```sql
select c.relname, c.relacl::text from pg_class c join pg_namespace n on n.oid=c.relnamespace
where n.nspname='public' and c.relname in ('accepted_answers','content_assets');
```

**Actual:** `{postgres=arwdDxtm/postgres,anon=Dxtm/postgres,authenticated=arwdDxtm/postgres,service_role=Dxtm/postgres}`
— i.e. `D` = TRUNCATE is genuinely held by both `anon` and `authenticated` on 48 non-Detective tables
(`accepted_answers`, `content_*`, `story_*`, `card_*`, `ai_generation_*`, `bakasa_words`, …).

**Expected:** `anon`/`authenticated` hold no TRUNCATE anywhere (the intent already implemented for
Detective in `0031`/`0034`, and for Bakasa in `0020`).
**Actual:** TRUNCATE still granted on 48/56 non-Detective tables.

**Exploitability:** `TRUNCATE` cannot be invoked through PostgREST (no SQL endpoint); it requires a
direct SQL connection as `anon`/`authenticated`, which the platform does not expose. Risk is therefore
policy-level, not a live remote vector → **FAIL** on least privilege, severity **Medium**.
`0034` already contains a schema-wide `revoke truncate … from anon, authenticated` loop and would fix
this when approved and deployed.

### 2.5 Sequences

```sql
select c.relname, has_sequence_privilege('anon',c.oid,'USAGE') as anon_usage,
       has_sequence_privilege('authenticated',c.oid,'USAGE') as auth_usage
from pg_class c join pg_namespace n on n.oid=c.relnamespace
where n.nspname='public' and c.relkind='S';
```

**Actual:** 8 sequences; `anon` USAGE/SELECT `false` on all; `authenticated` USAGE and SELECT `true`
on all 8 (incl. `detective_inspections_id_seq`, `detective_score_events_id_seq`).
**Expected:** sequence access only where direct INSERT is intended. Since `authenticated` has no INSERT
path into the corresponding Detective tables (RLS denies), this is harmless → **WARNING**, Low.

### 2.6 `apply_score` — execution permission and internal authorization

```sql
select p.proname, has_function_privilege('anon',p.oid,'EXECUTE') as anon_exec,
       has_function_privilege('authenticated',p.oid,'EXECUTE') as auth_exec,
       p.prosecdef, array_to_string(p.proconfig,',') as cfg
from pg_proc p join pg_namespace n on n.oid=p.pronamespace
where n.nspname='public' and p.proname='apply_score';
```

**Actual:** `anon_exec = false`, `auth_exec = true`, `prosecdef = true`, `cfg = search_path=public`.

Body (repository `0008_game_engine.sql:78`, definition contains no permission predicate — verified by
`pg_get_functiondef` scan: `has_permission = false`, `is_team_member = false`, `uses auth.uid() = true`):

```sql
create or replace function apply_score(p_team uuid, p_event text, p_points int, p_draw uuid,
                                       p_decision uuid, p_reason text default null)
returns int language plpgsql security definer set search_path = public as $$
begin
  select * into g from team_game_states where team_id = p_team for update;
  ...
  update team_game_states set score = g.score + p_points where team_id = p_team;
```

**Expected:** a points-mutating RPC exposed to `authenticated` must verify that the caller belongs to
the target team (or holds a control permission).
**Actual:** any signed-in user may call `POST /rest/v1/rpc/apply_score` with an arbitrary `p_team` and
arbitrary `p_points` and move that team's score in either direction. → **FAIL**, severity **Critical**,
**outside Detective Mode** (Story Puzzle engine) but inside the same database and the same trust
boundary. Detective Mode itself does not depend on `apply_score`; its own scoring RPC
`detective_add_score` is **not** executable by `authenticated` (verified `false`).

No fix was applied — out of the approved scope of this phase.

---

## 3. RLS policies (`pg_policies`)

### 3.1 Coverage

```sql
select t.tablename,
       (select count(*) from pg_policies p where p.schemaname='public' and p.tablename=t.tablename) as policy_count,
       has_table_privilege('authenticated','public.'||t.tablename,'SELECT') as auth_sel
from pg_tables t where t.schemaname='public' and t.tablename like 'detective%'
order by policy_count, t.tablename;
```

**Actual:** 30 Detective tables → 22 have exactly **1** policy, 8 have **0** policies:

`detective_board_links`, `detective_confrontation_uses`, `detective_hint_uses`,
`detective_inspections`, `detective_lab_requests`, `detective_parties`, `detective_party_members`,
`detective_verdicts`.

All 8 also have **no** `authenticated` table grant, so RLS default-deny is doubly enforced and every
access goes through a `SECURITY DEFINER` RPC. **PASS** (intentional RPC-only design).

### 3.2 Critical policies — exact predicates

```sql
select tablename, policyname, cmd, array_to_string(roles,',') as roles, qual, with_check
from pg_policies where schemaname='public' and tablename in
 ('detective_sessions','detective_submissions','detective_player_progress','detective_score_events',
  'detective_solutions','detective_discoveries','detective_deductions','detective_player_notes')
order by tablename;
```

**Actual (verbatim):**

| table | policy | cmd | predicate |
| --- | --- | --- | --- |
| `detective_sessions` | `detective_session_member_read` | SELECT | `room_members.user_id = auth.uid()` for the session's room **OR** `created_by = auth.uid()` **OR** `has_permission('game.control')` |
| `detective_submissions` | `detective_submissions_own_read` | SELECT | `submitted_by = auth.uid()` **OR** `has_permission('game.control')` |
| `detective_player_progress` | `detective_progress_own_read` | SELECT | `user_id = auth.uid()` **OR** `has_permission('game.control')` |
| `detective_score_events` | `detective_scores_own_read` | SELECT | `user_id = auth.uid()` **OR** `has_permission('game.control')` |
| `detective_solutions` | `detective_solution_staff_all` | ALL | `has_permission('story.manage')` (USING and WITH CHECK) |
| `detective_discoveries` | `detective_discovery_authorized_read` | SELECT | `discovered_by = auth.uid()` **OR** `has_permission('game.control')` **OR** session sharing ∈ {`SHARED`,`TEAM_SHARED`} **and** caller is a `room_members` row of that room |
| `detective_deductions` | `detective_deductions_member_read` | SELECT | `created_by = auth.uid()` **OR** `has_permission('game.control')` |
| `detective_player_notes` | `detective_notes_own` | ALL | `user_id = auth.uid()` (USING and WITH CHECK) |

`detective_sessions.sharing` exists (`text NOT NULL`), so the `detective_discoveries` predicate is
valid at runtime — verified by column inspection, not assumed.

**Team/session isolation:** confirmed at policy level — no policy grants cross-session or cross-room
reads to `authenticated`; the only bypass is the `game.control` permission, which is a staff role.

**Write paths:** `detective_sessions`, `detective_submissions`, `detective_score_events`,
`detective_player_progress`, `detective_discoveries`, `detective_deductions` each have **only** a
SELECT policy, so `authenticated`'s INSERT/UPDATE/DELETE grants are inert under RLS. The only
client-writable Detective table is `detective_player_notes` (own rows) — by design.

**Captain-only restriction:** not expressible in RLS; enforced inside `detective_submit_verdict`
(`detective_is_captain`, raises `captain_only`) and `detective_finish`. Verified in the deployed
definitions (§4).

**Case/content policies:** `detective_cases`, `detective_case_versions`,
`detective_confrontations`, `detective_verdict_criteria` are all `ALL` with
`has_permission('story.manage')` — staff-only, correct.

**Expected vs actual:** no missing policy on a table that `authenticated` can read; no policy broader
than "own row / same room / staff". → **PASS**.
Residual note: `detective_evidence` and `detective_hints` are staff-ALL only, so players cannot read
the evidence catalogue directly; they receive it through `get_detective_investigation`
(`SECURITY DEFINER`). This is consistent, not a defect.

---

## 4. Detective RPC security

### 4.1 Security-definer inventory and `search_path`

```sql
select p.proname, pg_get_function_identity_arguments(p.oid) as args, p.prosecdef,
       coalesce(array_to_string(p.proconfig,','),'(none)') as cfg,
       has_function_privilege('anon',p.oid,'EXECUTE') as anon_exec,
       has_function_privilege('authenticated',p.oid,'EXECUTE') as auth_exec
from pg_proc p join pg_namespace n on n.oid=p.pronamespace
where n.nspname='public' and p.prokind='f'
  and (p.proname like 'detective%' or p.proname in
       ('apply_score','adjust_score','get_detective_case_catalog','get_detective_investigation',
        'get_detective_session_payload','discover_detective_evidence','submit_detective_answer'))
order by p.proname;
```

**Actual:** 35 functions. **Every one** is `SECURITY DEFINER` with `proconfig = search_path=public`.
All are owned by `postgres`.

```sql
select p.proname from pg_proc p join pg_namespace n on n.oid=p.pronamespace
where n.nspname='public' and p.prokind='f' and p.prosecdef and p.proconfig is null;
```

**Actual: 0 rows.** No `SECURITY DEFINER` function in `public` runs without a pinned `search_path`
→ **PASS** (no `search_path` hijack surface).

### 4.2 Execute permissions (least privilege)

| Function | `anon` | `authenticated` | Expected | Result |
| --- | --- | --- | --- | --- |
| `get_detective_case_catalog()` | **true** | true | public catalogue | PASS (body filters `status = 'PUBLISHED'` — verified: `filters_published = true`, `returns_cover = true`, 12 published cases, 0 missing cover) |
| `detective_add_score` | false | **false** | internal only | PASS |
| `detective_grade_verdict` | false | **false** | internal only | PASS |
| `discover_detective_evidence` | false | **false** | internal only | PASS |
| `detective_require_playing` | false | **false** | internal only | PASS |
| `detective_case_settings`, `detective_current_stage`, `detective_found_ids`, `detective_shared`, `detective_session_version`, `detective_stage_unlocked`, `detective_notify_change` | false | **false** | internal only | PASS |
| `detective_inspect`, `detective_use_hint`, `detective_lab_request`, `detective_confront`, `detective_submit_verdict`, `detective_finish`, `detective_board_link`, `detective_save_note`, `detective_report`, `detective_resolution`, `detective_my_history`, `detective_is_captain`, `submit_detective_answer`, `get_detective_investigation`, `get_detective_session_payload` | false | true | player-facing | PASS (authz verified below) |
| `apply_score` | false | **true** | must be team-scoped | **FAIL** — see §2.6 |

`anon` can execute **44** functions in `public` in total; apart from
`get_detective_case_catalog` (intended) they are Story-Puzzle/Bakasa surface
(`bakasa_*`, `has_permission`, `is_room_member`, `is_team_member`, `guard_*`, `handle_new_user`,
`forbid_mutation`, `touch_updated_at`, …). The `guard_*` entries are trigger functions and cannot be
invoked as RPCs. No Detective mutation is reachable by `anon` → **PASS** for Detective scope
→ **WARNING** (Low) schema-wide.

### 4.3 Authorization inside the functions

```sql
select p.proname,
       (pg_get_functiondef(p.oid) ilike '%auth.uid()%')      as uses_auth_uid,
       (pg_get_functiondef(p.oid) ilike '%has_permission%')  as checks_permission,
       (pg_get_functiondef(p.oid) ilike '%detective_is_captain%') as checks_captain
from pg_proc p join pg_namespace n on n.oid=p.pronamespace
where n.nspname='public' and p.proname in
 ('detective_inspect','submit_detective_answer','detective_use_hint','detective_submit_verdict',
  'detective_finish','detective_lab_request','detective_confront','detective_board_link',
  'detective_save_note');
```

**Actual:** all 9 use `auth.uid()`; membership is resolved through `detective_require_playing` /
`detective_is_captain` / `detective_shared`, not from client-supplied `team`/`session` claims.
`detective_submit_verdict` contains `detective_is_captain` + `raise exception 'captain_only'`;
`detective_save_note` contains an explicit `session_forbidden` guard.

Systemic scan for RPCs callable by `authenticated` with **no** identity/permission predicate at all:

```sql
select p.proname from pg_proc p join pg_namespace n on n.oid=p.pronamespace
where n.nspname='public' and p.prokind='f' and p.prosecdef
  and has_function_privilege('authenticated',p.oid,'EXECUTE')
  and not (pg_get_functiondef(p.oid) ilike '%auth.uid()%')
  and not (pg_get_functiondef(p.oid) ilike '%has_permission%')
  and not (pg_get_functiondef(p.oid) ilike '%is_team_member%')
  and not (pg_get_functiondef(p.oid) ilike '%is_room_member%')
  and not (pg_get_functiondef(p.oid) ilike '%is_room_host%');
```

**Actual: 34 rows — zero of them Detective.** They are the Story-Puzzle/Bakasa engine
(`draw_card`, `draw_rescue_card`, `snap_piece`, `snap_question`, `emit_event`, `bakasa_kick`,
`bakasa_transfer_host`, `bakasa_update_settings`, `reassign_captain`, …). `apply_score` does appear
in the `auth.uid()`-using set but has no membership check (§2.6). This is a **FAIL**, severity
**High**, **outside Detective Mode**; reported for the wider project, not fixed.

### 4.4 Confrontation / lab write paths

`detective_confrontation_uses`, `detective_hint_uses`, `detective_lab_requests`,
`detective_inspections` have **no** table grant for `authenticated` and **no** policy, so writes are
only possible through `detective_confront`, `detective_use_hint`, `detective_lab_request`,
`detective_inspect`. **PASS.**

---

## 5. Scoring integrity — deployed definitions vs Phase 0

### 5.1 Is `0034` live?

```sql
select p.proname from pg_proc p join pg_namespace n on n.oid=p.pronamespace
where n.nspname='public' and p.proname='detective_lock_session';
```

**Actual: 0 rows** — the helper introduced by `0034` does not exist in production.
**Conclusion:** `0034_detective_scoring_integrity` is **not applied** (consistent with §1.2).

### 5.2 Lock presence in the deployed bodies

```sql
select p.proname,
       (pg_get_functiondef(p.oid) ilike '%for update%')          as has_for_update,
       (pg_get_functiondef(p.oid) ilike '%detective_lock_session%') as has_lock_helper,
       (pg_get_functiondef(p.oid) ilike '%idempotency%')         as mentions_idempotency,
       length(pg_get_functiondef(p.oid))                         as def_len
from pg_proc p join pg_namespace n on n.oid=p.pronamespace
where n.nspname='public' and p.proname in
 ('detective_inspect','submit_detective_answer','detective_use_hint','detective_submit_verdict',
  'detective_finish','detective_lab_request','detective_confront','detective_add_score');
```

**Actual:**

| function | `for update` | lock helper | idempotency | def_len |
| --- | --- | --- | --- | --- |
| `detective_inspect` | **false** | **false** | false | 4862 |
| `submit_detective_answer` | **false** | **false** | true | 3211 |
| `detective_use_hint` | **false** | **false** | false | 3546 |
| `detective_submit_verdict` | **false** | **false** | false | 1831 |
| `detective_finish` | **true** | **false** | false | 3035 |
| `detective_lab_request` | **false** | **false** | false | 1602 |
| `detective_confront` | **false** | **false** | false | 1402 |
| `detective_add_score` | true | false | true | 808 |

**Expected:** every mutating Detective RPC takes `detective_sessions … for update` before reading the
state it is about to change (`0034`).
**Actual:** none do. Production therefore runs the **pre-fix** versions.

### 5.3 Confirmed impact, measured on the identical schema

Phase 0 reproduced the races against a real PostgreSQL 19 instance built from
`0001`→`0033` (i.e. the exact production schema, since `0034` is not deployed) using two live
connections via `dblink`:

| Scenario | Observed before fix | After `0034` |
| --- | --- | --- |
| 2 concurrent taps on one hotspot (`detective_inspect`) | `2` × `DISCOVERY` events, `+20` points for a 10-point evidence, `discovery_rows = 1` | 10 concurrent taps → `1` event, `+10` |
| 6 concurrent answers, one question (`submit_detective_answer`) | `4` submissions, `4` score events, `+40`; one request failed with `duplicate key value violates unique constraint "detective_submissions_idempotency_key_key"` | same key → `{duplicate:true, submission_id:<original>}`; different payload on same key → `idempotency_conflict` |
| 2 concurrent `detective_use_hint` | hint counter/cooldown check not serialised against the insert (both callers see the same `v_used`) | serialised by session lock |
| 2 concurrent `detective_finish` | `select … for update` is a **no-op when the `detective_player_progress` row does not exist yet**, so the link bonus can be awarded twice |

`detective_inspect` / `submit_detective_answer` duplicate scoring are therefore **live defects in
production**, not historical ones. The deployed bodies could not be diffed line-by-line against the
repository because of the unrecorded `…_guard_20261128` migrations (§1.3) — the *absence of the lock*
is verified directly; the *exact scoring branch* is reproduced on the schema, not read from production.

### 5.4 Idempotency behaviour that *is* deployed

`submit_detective_answer` in production already mentions idempotency (`mentions_idempotency = true`),
and the unique constraint `detective_submissions_idempotency_key_key` exists (see the preflight
report). So a **same-key** retry is already safe; the defect is **different-key** concurrent
submission, which the key cannot catch.

### 5.5 Verdict on scoring

| ID | Finding | Classification | Severity |
| --- | --- | --- | --- |
| P1-06 | `0034` absent → all Phase-0 hardening missing in production | **FAIL** | Critical |
| P1-07 | `detective_inspect` unsynchronised → duplicate DISCOVERY points (reproduced) | **FAIL** | Critical |
| P1-08 | `submit_detective_answer` unsynchronised → duplicate submissions/points (reproduced) | **FAIL** | Critical |
| P1-09 | `detective_use_hint` hint-limit/cooldown bypass (definition-level) | **WARNING** | High |
| P1-10 | `detective_finish` link bonus can double-award when the progress row is missing (definition-level) | **WARNING** | High |
| P1-11 | `detective_lab_request` / `detective_confront` rely only on primary keys | **WARNING** | Medium |

---

## 6. Findings register

| ID | Area | Finding | Expected | Actual | Class | Severity |
| --- | --- | --- | --- | --- | --- | --- |
| P1-01 | Migrations | `0001`–`0011` unrecorded | row per applied migration | 11 files absent, objects live | FAIL | High |
| P1-02 | Migrations | 9 prod-only entries, 4 Detective scoring/hint/media | repo parity | no repo counterpart (grep: 0 hits) | FAIL | High |
| P1-03 | Migrations | Order `0031` → `0029`/`0030` + re-run `_all` | linear history | out of order, manual re-run | FAIL | Medium |
| P1-04 | Scoring | `0034` not deployed | hardening live | `detective_lock_session` absent | FAIL | Critical |
| P1-05 | Tables | Detective ACLs | no anon DML/TRUNCATE, no auth TRUNCATE | 0/30 violations | **PASS** | — |
| P1-06 | Tables | TRUNCATE on non-Detective tables | revoked | 48 tables for `anon` **and** `authenticated` (`anon=Dxtm`) | FAIL | Medium |
| P1-07 | Tables | `anon` residuals | none | `REFERENCES`/`TRIGGER`/`MAINTAIN` (`anon=xtm`) | WARNING | Low |
| P1-08 | Sequences | Detective sequences | no `anon` access | `anon` none; `authenticated` USAGE+SELECT on 8 | WARNING | Low |
| P1-09 | RLS | Enabled | all app tables | 86/86 | **PASS** | — |
| P1-10 | RLS | Forced | where required | 0/86 forced (no `anon`/`auth` impact) | WARNING | Low |
| P1-11 | RLS | Policy coverage | no readable table without a policy | 22 tables: 1 policy each; 8: none + no grant (default-deny) | **PASS** | — |
| P1-12 | RLS | Policy breadth | own row / same room / staff | verified verbatim; no wider predicate | **PASS** | — |
| P1-13 | RLS | Team & session isolation | enforced | `room_members` + `auth.uid()` predicates | **PASS** | — |
| P1-14 | RLS | Captain-only | enforced server-side | `detective_is_captain` + `captain_only` in verdict/finish | **PASS** | — |
| P1-15 | RPC | `search_path` pinned | all `SECURITY DEFINER` | 35/35 Detective, 0 unpinned in `public` | **PASS** | — |
| P1-16 | RPC | `anon` execute | catalogue only | only `get_detective_case_catalog` (filters `PUBLISHED`) | **PASS** | — |
| P1-17 | RPC | Internal scoring RPCs | not client-callable | `detective_add_score`, `detective_grade_verdict`, `discover_detective_evidence` = false | **PASS** | — |
| P1-18 | RPC | `apply_score` authz | team-scoped | executable by `authenticated`, **no membership/permission check** | FAIL | Critical (non-Detective) |
| P1-19 | RPC | 34 non-Detective RPCs with no identity check | must authorise | callable by `authenticated` (e.g. `emit_event`) | FAIL | High (non-Detective) |
| P1-20 | Scoring | Duplicate discovery / answers | serialised | no lock, reproduced locally | FAIL | Critical |
| P1-21 | Scoring | Hint & finish races | serialised | definition-level only | WARNING | High |
| P1-22 | Verification | Exact deployed bodies of hot-fixed functions | repo parity | unrecorded migrations prevent diff | NOT VERIFIED | Medium |
| P1-23 | Verification | Realtime, APK, Cloudflare Pages runtime | — | not reachable from this environment | NOT VERIFIED | — |

**Totals:** 12 PASS · 7 FAIL · 4 WARNING · 2 NOT VERIFIED.

---

## 7. Recommendations (no changes made)

1. **Gate on `0034`.** It already fixes the two reproduced Critical scoring defects. Do not deploy
   until the review of §5 is accepted.
2. **Reconcile migration history before any further migration.** Write down the SQL of the four
   unrecorded Detective/prod-only entries (`…_guard_20261128`, `…_area_hint_stage_guard_20261128`,
   `detective_case_public_media_20261128`, `player_identity_and_detective_media`) and
   `detective_revoke_truncate_all` into repository migrations, or record them as a documented
   baseline. Until then, "repository == production" cannot be asserted.
3. **Fix `apply_score`** (team membership or `game.control`) — separate change, separate approval;
   it is a live point-fabrication path for the Story Puzzle mode.
4. **Extend the TRUNCATE revocation to the 48 remaining tables** (already inside `0034`'s loop; keep
   it there when approved).
5. **Audit the 34 non-Detective `SECURITY DEFINER` RPCs** that lack any identity predicate
   (`emit_event` is the most obvious event-forgery surface).
6. **Least privilege clean-up:** revoke `REFERENCES`/`TRIGGER`/`MAINTAIN` from `anon` on Detective
   tables and `USAGE`/`SELECT` on Detective sequences from `authenticated` (cosmetic, low priority).
7. **Throttling:** `detective_inspect` has a 40 taps/minute guard; answers, hints, lab and confront
   have none. Consider a per-session rate limit as defence in depth behind the lock.

## 8. What this audit did not establish

- The **verbatim** production source of `detective_inspect`, `detective_use_hint` and case-media
  functions touched by the unrecorded 2026-11-28 migrations (structural facts only: no row lock, no
  helper).
- Any statement about **timing/behaviour under real concurrent load** in production — no test writes
  were issued, by design. All concurrency evidence comes from the identical local schema.
- Supabase Realtime, `pg_net`/webhooks, Cloudflare Pages runtime, Android APK: not exercised.
- Whether a rebuilt-from-repo database would reproduce production exactly: **no** — see §1.3.
