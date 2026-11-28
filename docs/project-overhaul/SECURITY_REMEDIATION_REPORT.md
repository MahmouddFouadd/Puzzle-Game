# SECURITY REMEDIATION REPORT

**Scope:** the vulnerabilities confirmed in Phase 0.1/0.2 and the migrations that close them.
**Status:** fixes written as reviewable migrations; **none applied to production** (see §6).

---

## 1. `apply_score` — unauthenticated score manipulation (Critical → fixed in code)

**Confirmed production state**

| Fact | Value |
| --- | --- |
| `proacl` | `{postgres=X/postgres, authenticated=X/postgres}` |
| `PUBLIC` EXECUTE | false |
| `anon` EXECUTE | false |
| Recorded migrations mentioning `apply_score` | **0** (and `0008:476` revokes it) |
| Authorization predicates in body | none (`auth.uid()` is only used to stamp the ledger actor) |

Any signed-in player could call `POST /rest/v1/rpc/apply_score` with any `p_team` and any `p_points`,
crossing rooms and teams, in either direction, with no bound.

**Fix (`0038_apply_score_authorization.sql`)**

1. `REVOKE ALL … FROM public, anon, authenticated` — restores the intent of `0008` and removes the
   PostgREST route. The four internal callers are `SECURITY DEFINER` owned by `postgres`, so they keep
   working.
2. In-function authorization, layered so a future blanket grant cannot re-open the hole:
   `auth.uid() is null` → `42501`; target team must exist; caller must be `game.control` **or** the team's
   captain *and* a `team_members` row; `p_points` must be non-zero and within ±1000.
3. Business rules preserved, not invented: gameplay events stay captain-only through `lock_team_for_action`;
   `adjust_score` keeps its `game.control` + reason + bound checks; room hosts gain **no** scoring authority.

**Regression tests specified** (10 cases, `PHASE0_2_APPLY_SCORE_SECURITY_PLAN.md` §7): non-captain member,
cross-team member, captain success, staff success, out-of-range amounts, and each legitimate RPC path.

## 2. Detective score duplication (Critical → fixed in code)

`0036_detective_scoring_integrity.sql` rebases the fix onto the production hotfix bodies and adds:

| Control | Mechanism |
| --- | --- |
| Session serialisation | `detective_lock_session` = `SELECT … FOR UPDATE` on `detective_sessions` |
| Discovery idempotency | `ON CONFLICT (session_id, evidence_id, discovered_by) DO NOTHING RETURNING id`; score only when an id returns |
| Answer idempotency | lock → key replay → duplicate check → insert; `23505` mapped to `{duplicate:true}` |
| Hint limits | lock before counting `max_hints`/`cooldown_seconds` |
| LINK_BONUS | progress row locked; bonus skipped when the row is absent (no new exception) |
| Verdict | lock + `captain_only` + single-verdict invariant |
| Constraint | `0037`: `UNIQUE (session_id, question_id, submitted_by)` with a fail-closed duplicate pre-check |

Compatibility with production hotfixes is explicit: the bodies are the **verbatim** production text plus the
lock. `requires_stage_key`, per-evidence `discovery_points`, the NULL-coordinate guard and
`{found:false,warm:false}` are preserved. `0034` in the working tree must be deleted/superseded before any
deploy.

## 3. TRUNCATE exposure (Medium → fixed in code)

`0039_revoke_truncate_public.sql` revokes `TRUNCATE` from `anon`/`authenticated` on every `public` table.
Production grants it on 48 non-Detective tables. PostgREST has no SQL endpoint, so this is a
least-privilege/policy issue rather than a live remote vector.

## 4. Storage authorization (High, functional → fixed in code)

The only upload policy for `detective-case-assets` required `has_permission('detective.manage')` — a
permission that **does not exist**. Only SUPER_ADMIN (`*`) could upload cover/scene images; ADMIN and
CONTENT_EDITOR could not. `0035` aligns the policy with `story.manage` (used by every other Detective studio
policy) and adds UPDATE/DELETE policies that were missing entirely.

## 5. Remaining, not fixed here

| Item | Why not fixed | Risk |
| --- | --- | --- |
| 34 non-Detective `SECURITY DEFINER` RPCs with no identity predicate (`emit_event` etc.) | wide blast radius; needs per-RPC design | High |
| `anonymous` sign-in users can create rooms/teams (intended), so "authenticated" is a low bar | product design | Medium |
| `authenticated` holds USAGE/SELECT on 8 sequences | cosmetic under RLS | Low |
| `FORCE ROW LEVEL SECURITY` off everywhere | only affects the owner role | Low |
| No rate limiting on answers/hints/lab/confront | needs an edge/DB counter design | Medium |

## 6. Why nothing was deployed

1. The connected Supabase integration exposes a **read-only** role. Writing DDL would require the beta
   write tool, which bypasses the guarantees this work depends on.
2. The project rules require a **verified backup/recovery path** before production migrations; nothing in
   this environment can verify Supabase PITR or take a logical backup.
3. `0035`–`0039` have **not been executed against any Postgres** (no server binaries and no root here), so
   their syntax/semantics are reviewed but unproven. Deploying unverified DDL is explicitly forbidden.

**Required before deploy:** run the replay + the 10 authorization cases + the concurrency cases on a
disposable database, confirm PITR, then apply `0035`→`0039` in order.
