# DATABASE MIGRATION REPORT

**Production:** `zrbvgtqspekxrnnzegwh`, PostgreSQL 17.12.0.000.
**Applied this session: none.** Files were created for review only.

## 1. Repository ↔ production map

| Repo file | Production entry | State |
| --- | --- | --- |
| `0001`–`0011` | *(none)* | **pre-history**: objects live (86 relations), no history row |
| `0012`–`0026` | matching names | OK |
| `0027`, `0028` | rows exist, `statements = '{}'` | recorded without SQL |
| `0029`, `0030`, `0031` | `20261127170000`, `…170100`, `…141646` | OK — **0031 applied before 0029/0030** |
| `0032`, `0033` | `20261128173909`, `…175210` | OK |
| `0034` (working tree) | *(none)* | **superseded by `0036` — do not deploy** |
| `0035`–`0039` (new) | *(none)* | **created this session, unapplied, unverified** |

Production-only entries (**no repository file**), all recoverable verbatim from
`supabase_migrations.schema_migrations.statements`:

1. `grant_ai_generation_function_write_permissions` (20261125062407)
2. `grant_ai_generation_job_write_permissions` (20261125062840)
3. `normalize_ai_multiple_choice_options` (20261125063212)
4. `mark_ai_draft_questions_ready` (20261125065704)
5. `detective_revoke_truncate_all` (20261127170200) — byte-identical to `0031`
6. `detective_inspection_stage_and_score_guard_20261128` (20261128093800)
7. `detective_area_hint_stage_guard_20261128` (20261128093917)
8. `detective_case_public_media_20261128` (20261128100832)
9. `player_identity_and_detective_media` (20261128173717)

## 2. New migrations

| File | Purpose | Risk if wrong | Rollback |
| --- | --- | --- | --- |
| `0035_detective_public_case_assets.sql` | recreate `detective-case-assets` + policies; fix `detective.manage` → `story.manage` | low (bucket config + policies) | drop policies, restore old one |
| `0036_detective_scoring_integrity.sql` | rebased 0034: session locks, prod hotfix bodies preserved, 5-type grading, `23505` handler | **high if the bodies drift from production** | restore the six function bodies from the captured definitions |
| `0037_detective_submissions_unique.sql` | `UNIQUE (session_id, question_id, submitted_by)` with fail-closed pre-check | low (49 rows, 0 dupes) | `drop constraint` |
| `0038_apply_score_authorization.sql` | revoke client EXECUTE + identity/authority/bounds | **medium** (could block a legitimate scoring path) | restore body from this report's appendix + `grant execute … to authenticated` |
| `0039_revoke_truncate_public.sql` | revoke TRUNCATE on all `public` tables | very low | re-grant |

## 3. Ordering and dependencies

`0035` → `0036` → `0037` → `0038` → `0039`. `0037` **must** follow `0036` in the same deploy window: `0036`
maps `23505` to `{duplicate:true}`, so the constraint never surfaces a raw error to a player.

Do **not** apply `0034` first: it would remove `requires_stage_key`, per-evidence `discovery_points`, the
NULL-coordinate guard and the `{found:false,warm:false}` contract from `detective_inspect`, and the area-hint
stage guard from `detective_use_hint`.

## 4. Verification status

**NOT EXECUTED.** No PostgreSQL server is available in this sandbox (no binaries, no root to install), so the
new SQL has been reviewed against the verbatim production definitions but never parsed by a server. Treat
`syntax = unverified` until the replay in `PROGRESS.md` §1 passes.

## 5. Reproducible baseline strategy (no fabricated history)

1. Never insert a `schema_migrations` row by hand.
2. Document `0001`–`0011` as pre-history in `supabase/migrations/BASELINE.md` (not created yet).
3. Reproduce the 9 unrecorded entries as **new** files with new versions, each header naming the production
   version it reproduces; verify by diffing `pg_get_functiondef()` against production.
4. Linearise history only through the CLI on a **new, empty** environment.
5. Acceptance test: the object-existence query in `PHASE0_2_MIGRATION_RECONCILIATION.md` §5.3 must return 0
   rows on a rebuilt database.

## 6. Rollback plan for the deploy window

1. Before applying, capture every function body:
   `select proname, pg_get_functiondef(oid) from pg_proc where proname in ('detective_inspect', …);`
2. Apply in one transaction per file.
3. Verify: locks present, `requires_stage_key` and `discovery_points` still present, `apply_score` EXECUTE =
   false for `authenticated`, constraint present, duplicate count 0.
4. On any failure: restore the captured bodies, `drop constraint`, done — none of the five migrations changes
   table data.
