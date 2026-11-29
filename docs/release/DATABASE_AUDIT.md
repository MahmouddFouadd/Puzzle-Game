# Database audit

## Sources compared
1. Repository migrations `supabase/migrations/0001`–`0042` (no `0034`: removed upstream as unsafe, see `docs/detective-evolution/PHASE0_2_MIGRATION_RECONCILIATION.md`).
2. Production migration state as recorded by prior read-only audits (`PHASE0_1_PRODUCTION_READ_ONLY_AUDIT.md`, `PHASE0_2_MIGRATION_RECONCILIATION.md`, handoff §4): **`0001`–`0033` + the 2026-11-28 hotfixes**.
3. A disposable PostgreSQL 16.15 database built from the repository with the official harness.
4. A read-only probe of production in this session (see below).

**Limitation:** this session has no Supabase service-role/DB credentials. The PostgREST schema endpoint
refuses the public key (`Only the service_role API key can be used`), so the live schema, migration
history table, RLS policies and checksums could **not** be read directly. Nothing was written to production.

## Read-only production probe (this session)
| Check | Result | Meaning |
| --- | --- | --- |
| `GET /storage/v1/object/public/detective-case-assets/<nonexistent>` | `Object not found` | The **`detective-case-assets` bucket exists and is public in production** (created by a 2026-11-28 hotfix, not by repo `0035`) |
| `GET /auth/v1/health` | 401 without key | Project reachable |

Per the reconciliation doc, the hotfix bucket's upload/update/delete policies require `detective.manage`, a permission no role holds. So **uploads to that bucket are impossible in production today**; `0035` + `0041` + `0042` correct that.

## Migration status
| Range | Production | Repo |
| --- | --- | --- |
| `0001`–`0033` | Applied (per prior audits) | present |
| `0035`–`0039` (Package B: bucket policy fix, scoring integrity, submissions unique, `apply_score` authorization, TRUNCATE revocation) | **Not applied** | present, tested |
| `0040` room_members rejoin fix | **Not applied** | present, tested |
| `0041` asset uploader policies | **Not applied** | present, tested |
| `0042` `..` guard fix (this release) | **Not applied** | new, tested |

`0036` was edited in place upstream (Phase 0.9). That is acceptable only because it was never applied anywhere; confirmed against the production migration list in the reconciliation doc.

## Known issues verified
- **`room_members` join path / `column "id" does not exist`:** reproduced by `rooms_lifecycle.sql`, fixed by `0040` (composite-key update). Verified passing.
- **CI allowlist:** `sql-tests.yml` accepts only an explicit list of 19 intentional denial codes; the temporary `column "id"` allowlist entry was removed in `beebcd4`. Re-applying that exact filter to this session's logs: **0 unexpected errors**, 31 expected denials.
- **`0041` double-dot guard ineffective** (found this session): fixed by `0042`, regression-tested.

## Clean-database results (PostgreSQL 16.15, TCP like CI)
| Stage | Result |
| --- | --- |
| Stage 1 `run_all.sh` (all 41 migrations + 8 suites) | exit 0 — 134 assertions, 31 expected denials |
| Stage 2 `run_detective.sh` (5 seeds + 5 suites, incl. dblink concurrency) | exit 0 — 39 assertions |
| Migration privileges `run_migration_checks.sh` | exit 0 — 9/9 |
| Asset Storage policies `run_asset_checks.sh` | exit 0 — 18/18 |

**Upgrade path against a copy of the production schema: NOT performed** (no production dump available). This is required before applying Packages B/C — see ROLLBACK_GUIDE.md and `docs/release/PHASE0_7_PACKAGE_B.md`.

## Pending forward migrations to apply (in order, after a backup)
`0035 → 0036 → 0037 → 0038 → 0039 → 0040 → 0041 → 0042`. Never `supabase db push` (runbook §0).
