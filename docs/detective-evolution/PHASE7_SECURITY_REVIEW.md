# PHASE 7 — Security review (Phase 0, measured)

Date: 2026-11-28 · Scope: Detective Mode · Method: code review of every Detective RPC/migration + probes against a clean PostgreSQL with the Supabase stand-in schemas.

This review distinguishes **verified** (executed against the schema), **code-verified** (read and traced, not executed), and **unverified** (needs the live project).

## 1. Trust boundaries

| Boundary | Enforced by | State |
|---|---|---|
| Client → case content (answer keys, admin explanations, relations, solutions) | no direct table grants for `anon`/`authenticated`; only `security definer` RPCs that project player-safe fields | **verified** (`has_table_privilege` false; payload scan clean) |
| Client → runtime tables (`detective_discoveries`, `detective_submissions`, `detective_lab_requests`, `detective_confrontation_uses`, `detective_verdicts`, `detective_player_progress`, …) | `revoke all … from anon, authenticated` (0012/0026/0029) | **code-verified** |
| Caller identity | `auth.uid()` inside every RPC; no client-supplied user/team/captain ids are trusted | **code-verified**; probes confirm session/party/captain checks |
| Session ownership | `detective_session_version` = creator ∨ room member ∨ active party member | **verified** (`session_forbidden` for outsiders) |
| Team isolation inside a room | party membership + `detective_shared` (only `SHARED` sessions share discoveries/answers/board) | **verified** for party sessions and private sessions |
| Captain-only decisions | `detective_is_captain` inside `detective_submit_verdict` / `detective_finish` | **verified** (`captain_only`) |
| Score authority | all points come from `detective_add_score`; client never sends points | **code-verified**; `apply_score` not executable by `authenticated` |
| TRUNCATE (bypasses RLS) | 0031 for `detective_%`; 0034 for **all** public tables | **verified: 0 rows** for `anon`/`authenticated` |
| Realtime payload | only `{kind, at}` pings on `detective:<session>`; clients re-fetch through RPCs; receive-only policy on `realtime.messages` | **code-verified**; live delivery unverified |
| Storage | Detective images are static paths under the published bundle (`demo/detective/...`); no case secrets are in image metadata | **code-verified** |

## 2. Issues found and their status

| ID | Issue | Severity | Status |
|---|---|---|---|
| F1 | Duplicate discovery points under overlapping taps | CRITICAL (fair-play / score inflation) | fixed in 0034 + regression test |
| F2 | Duplicate answer submissions and score events; non-idempotent retries leaking a database error | CRITICAL | fixed in 0034 + regression test |
| F3 | Migration 0033 invalid → catalog function missing on any fresh database | HIGH (availability) | fixed |
| F7 | Hint limit / cooldown / finish-bonus races | MEDIUM | fixed in 0034 |

No authorisation bypass, cross-team read, answer-key exposure or privilege escalation was found in the Detective surface.

## 3. Residual risks

1. **Production ≠ migrations.** The live project may hold grants or policies that the repository does not describe (the earlier review reported TRUNCATE on 19 tables). A read-only `pg_policies` / `role_table_grants` / `supabase_migrations.schema_migrations` check is required before any release statement.
2. **Missing uniqueness at the schema level.** `detective_submissions` has no `unique (session_id, question_id, submitted_by)`; the application-level session lock now serialises the path, but defence in depth wants the index. It must not be added blindly — duplicate rows in production would block it. Approval required.
3. **Lab / confrontation awards** rely on the primary key to prevent a second row, not on a lock around the "already awarded" decision. Not exploitable for points in the current code path (points are awarded only when the insert returns a row), but the same session-lock pattern should be applied for uniformity.
4. **Realtime authorisation** (`detective_topic_allowed`, receive-only policy) is not exercised here. It must be tested on the live project with two accounts before the collaboration claims are repeated.
5. **Client-side draft of the accusation** is stored on the device; it is not authoritative and must never be treated as a submitted verdict. Server-side `detective_verdicts` remains the single source of truth.
6. **Rate limiting** exists only for scene taps (40/minute in `detective_inspect`). Answer, hint, lab and confrontation calls have no throttle; the session lock bounds the damage to serialised requests. A generic per-session throttle is worth adding with the next migration.

## 4. What a release gate must require

- Read-only production audit of grants, policies and applied migrations (documented, no writes).
- `detective_concurrency.sql` green in CI together with the three existing Detective suites.
- Two-device Realtime test: member discovery visible on the captain's device, outsider rejected, reconnect recovers.
- No publish/deploy/migration on production without explicit approval.
