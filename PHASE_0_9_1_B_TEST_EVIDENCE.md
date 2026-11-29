# Phase 0.9.1-B — Test Evidence

**Branch:** `phase-0.9.1-b/asset-security-remediation`
**Base commit:** `4db18e4e0166de5927ab96ad9a40d624f6f2ada2`

## 1. Commands and exit codes

| # | command | exit | result |
|---|---|---|---|
| 1 | `npx tsc --noEmit` | 0 | no type errors |
| 2 | `npm run build` | 0 | built in 9.47 s |
| 3 | `npx vitest run` | 0 | 25 files, 226 tests pass |
| 4 | `sh supabase/tests/run_asset_checks.sh assets` (PG 16 @ 5433) | 0 | 17 `ok` assertions, `##### detective asset policy checks passed` |
| 5 | `sh supabase/tests/run_guard_checks.sh guard` | 0 | 34 assertions, `##### asset guard checks passed` |
| 6 | `sh supabase/tests/run_migration_checks.sh mig` | 0 | 9/9 (table-count guard now **87**, was 86: 0043 adds `detective_asset_cleanups`) |
| 7 | `sh supabase/tests/run_all.sh t` | 0 | 134 assertions |
| 8 | `sh supabase/tests/run_detective.sh t` | 0 | 39 assertions |
| 9 | `bash .verify-tools/audit.sh` | 0 | 31 expected denials, stage1=134, stage2=30, `AUDIT_STATUS=0` |

Environment: PostgreSQL 16.16 at 127.0.0.1:5433, Node v24.22.1, npm 11.19.1. PATH prefixed with `.verify-tools/pg/bin`.

## 2. New executable tests

### SQL — `supabase/tests/detective_asset_guard.sql` (34 assertions, 34/34 PASS in the matrix)

- A1–A4: metadata-only UPDATE, in-namespace extension change (png→jpg), in-namespace kind change? denied, in-namespace case change? denied — actually A3/A4 assert that changing kind or case is denied.
- A5–A10: rename out of namespace, change extension to `.svg`, rename into another case's folder, rename a legacy object into the namespace, rename with a double extension, rename to a malformed UUID — all DENIED.
- A11: legacy object updated in place — ALLOWED.
- B1–B6: referenced asset delete blocked (`asset_in_use`) for cover/scene/evidence/suspect; unreferenced delete allowed; concurrent reference insert blocks delete.
- C1–C7: reference counting across the 4 tables; shared reference prevents deletion.
- D1–D4: cleanup queue insert/read (admin), player cannot read, anon cannot insert, retry idempotency.

### Client — `src/detective/imageSignature.test.ts` (17 tests)

- Valid PNG/JPEG/WebP signatures accepted; MIME normalised.
- HTML disguised as PNG rejected (`unsafe_content`).
- SVG disguised as PNG rejected.
- PHP payload rejected.
- Spoofed MIME (PNG bytes declared `image/svg+xml`) rejected.
- Double extension `foo.png.jpg` rejected.
- Trailing garbage / truncated header rejected.
- Oversized (> 5 MiB) rejected with `too_large`.
- Empty file rejected with `empty`.

### Client — `src/detective/assets.test.ts` (updated)

- Persist failure after upload → compensating delete of the new object.
- Delete failure → object queued in cleanup queue, `pendingCleanup` populated.
- `retryPendingCleanup` succeeds on second attempt and empties the queue.
- Shared reference: two records pointing at the same key — removing one does not delete the object.
- Concurrent duplicate upload → second resolves as duplicate (409 treated as success).

## 3. Adversarial scenarios executed

| scenario | result |
|---|---|
| Player writes to another case folder | DENIED (policy + client) |
| Content editor writes outside allowed paths | DENIED |
| Anonymous listing and deletion | DENIED (0 rows / DENIED) |
| Forged MIME types and extensions | DENIED at client + bucket |
| SVG and HTML payloads | rejected by magic bytes (client); bucket MIME list blocks at server |
| Traversal and malformed paths | 18/18 DENIED |
| Concurrent replacement and deletion | no broken reference; queue records failures |
| Upload success + DB persist failure | compensating delete invoked |
| DB update success + storage delete failure | queued for retry; idempotent |
| Same file reused by multiple records | not deleted while referenced |
| Same file uploaded concurrently twice | second treated as success (duplicate) |

## 4. Hosted-only items (BLOCKED, not executed)

- Real Storage upload against a hosted Supabase project.
- Hosted `nosniff` / served content-type verification.
- Duplicate 409 behaviour on the real service.
- Storage listing denial via the list API.
- Signed-in AR/EN browser walkthrough and screenshots.
- Android APK build (no JDK/SDK).
- Private-bucket migration.

These are listed in `PHASE_0_9_1_B_RELEASE_DECISION.md` as blockers/conditions.

## 5. CI gate correction found during remediation

The first push of this branch failed the workflow at step *Migration privilege assertions on an
isolated database*: that suite asserts the exact number of `public` tables (`86`) as a schema-size
regression guard, and migration `0043` legitimately adds `detective_asset_cleanups` (now **87**).
The guard was updated to 87 together with the migration — the assertion is a deliberate tripwire, not
a bug, and it did its job. The workflow's own audit step also counted guard assertions with the
asset-suite pattern (`^NOTICE:  ok`), which the guard suite prints only once; it now counts the
matrix's `PASS` verdict column instead. Both fixes are in commit `40900f3`..`HEAD` of this branch.
