# Production migration report — 0035–0042 (2026-11-29)

Project `zrbvgtqspekxrnnzegwh` (Postgres 17, eu-west-1). Applied through the Supabase Management API
apply-migration endpoint, which runs each file and records it in `supabase_migrations.schema_migrations`.
No `supabase db push`. No data rewritten. No secrets handled in this session (Management API token injected by the session proxy; database password never requested).

## Backup
| Item | Status |
| --- | --- |
| Platform backups / PITR | none (`pitr_enabled: false`, `backups: []`) |
| Full `pg_dump` | taken by the owner on their machine; archive listing verified by the owner (not restorable from this session — no direct DB connectivity) |
| Session logical export | 86 public tables, 5,637 rows, `auth.users` ids, Storage manifest, before-images of every changed function/policy/grant/bucket; 91 files, SHA-256 verified; kept in the session scratchpad (not committed: contains personal data) |

## Isolated verification (before touching production)
- Replica = repo `0001–0031` + the 4 production-only hotfixes + `0032–0033`, in production order, plus production's two hand-edited functions and its exact table/function ACLs.
- Catalog fingerprint vs production: **identical** for every column, constraint, index, RLS policy (public, storage, realtime), trigger and grant, except whitespace in `get_detective_case_catalog` and the `pgcrypto` schema.
- All production rows loaded; 145 foreign keys, 0 orphans.
- `0035–0042` applied in order: all succeeded; per-table content hashes identical before/after (no data changes).
- 97/97 client RPCs (live `main` + PR head) resolve with matching argument names and client EXECUTE.
- On the migrated production-data replica: general suites pass (same 31 expected denials as a clean DB); Detective concurrency + grading contract 19/19; Storage RLS 18/18.
- `detective_case_packs` / `detective_room_307` fail on production data **both before and after** the migrations — see KNOWN_ISSUES K13 (pre-existing).
- Drift check immediately before applying: 0 catalog changes, 0 history changes, 0 duplicate submissions.

## Execution (production)
| Migration | History version | HTTP | Verified effect |
| --- | --- | --- | --- |
| 0035 | 20261129163112 | 200 | bucket public, 5 MB, png/jpeg/webp; 3 policies require `story.manage`, none `detective.manage` |
| 0036 | 20261129163125 | 200 | `detective_lock_session` exists, not client-callable; EVENT_ORDERING fix + duplicate handler present; answer/inspect/hint callable by `authenticated` only |
| 0037 | 20261129163137 | 200 | `UNIQUE (session_id, question_id, submitted_by)`; 49 rows intact (0 duplicates beforehand) |
| 0038 | 20261129163148 | 200 | `apply_score` not executable by anon/authenticated (live probe: `42501`); 4 internal callers are SECURITY DEFINER and still callable |
| 0039 | 20261129163206 | 200 | TRUNCATE grants 48 → 0 for anon and authenticated; all other privileges unchanged |
| 0040 | 20261129163218 | 200 | `id = m.id` bug present before, absent after; composite key; callable by `authenticated` |
| 0041 | 20261129163229 | 200 | admin read policy added; upload limited to `cases/<uuid>/<kind>/<file>` |
| 0042 | 20261129163239 | 200 | upload policy uses `strpos(name, '..') = 0`; old regex gone |
| 0043 | 20261129165840 | 200 | `get_detective_session_payload` gated again (evidence only when discovered, timeline by `reveal_evidence`, locked stages hidden, authz via `detective_session_version`); only object changed; hash identical to the replica version that passed for all 12 published cases (issue #26) |
| 0044 | 20261129165956 | 200 | 6 covers + 24 scenes + 2 close-ups moved from `files.manuscdn.com` to self-hosted `media/detective/…` (files verified live 28/28 first); 0 external refs left; row counts unchanged |

## Post-migration production verification
- Production catalog before→after changed **only** the intended objects (7 functions redefined, `detective_lock_session` added, unique constraint + index, 4 case-asset Storage policies).
- Production vs migrated replica: identical except the two known artifacts plus `pg_dump` parenthesisation on two untouched objects (production's own definitions of those are unchanged byte-for-byte).
- Table ACLs (9 groups) and function EXECUTE grants (175 functions) identical to the tested replica.
- Row counts in all 86 tables identical to the backup.
- 97/97 client RPCs OK on production.
- Read-only smoke: auth health 200; anon catalog returns 12 published cases with no answer keys; anon cannot read `detective_questions` (401), cannot call `apply_score` (42501), cannot list case assets; site routes 200.

## Rollback
Forward-only. Each migration header contains its rollback SQL; before-images are in the session export
(`rollback-artifacts.json`). Never delete the bucket row. Full restore: the owner's `pg_dump` archive.

## Final verification after 0043 / 0044 (2026-11-29)
- Migration history: 41 entries, no duplicate names; 0035–0044 each recorded exactly once.
- Catalog vs a replica with 0035–0044 applied: identical except three rendering artifacts (two `pg_dump` parenthesisations, one whitespace).
- Table ACLs (9 groups, 0 TRUNCATE) and function EXECUTE grants (175) identical to the replica; storage policies as intended.
- 97/97 client RPCs OK; all 86 tables' row counts identical to the backup; 145 foreign keys, 0 orphans; 404 constraints validated.
- The owner's `pg_dump` has **not** been restored by this session (no direct DB connectivity); the replica restore used the session's logical export.
