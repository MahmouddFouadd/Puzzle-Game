# Phase 0.9.1-B — Test Evidence

**Branch:** `phase-0.9.1-b/asset-security-remediation`
**Base commit:** `4db18e4e0166de5927ab96ad9a40d624f6f2ada2`

## 1. Commands and exit codes

| # | command | exit | result |
|---|---|---|---|
| 1 | `npx tsc --noEmit` | 0 | no type errors |
| 2 | `npm run build` | 0 | built in 9.76 s |
| 3 | `npx vitest run` | 0 | 27 files, 265 tests pass |
| 4 | `sh supabase/tests/run_asset_checks.sh assets` (PG 16 @ 5433) | 0 | 18 `ok` assertions, `##### detective asset policy checks passed` |
| 5 | `sh supabase/tests/run_guard_checks.sh guard` | 0 | 34 assertions, `##### asset guard checks passed` |
| 6 | `sh supabase/tests/run_migration_checks.sh mig` | 0 | 9/9 (table-count guard now **87**, was 86: 0043 adds `detective_asset_cleanups`) |
| 7 | `sh supabase/tests/run_all.sh t` | 0 | 134 assertions |
| 8 | `sh supabase/tests/run_detective.sh` (via `audit.sh`) | 0 | 30 assertions |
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

### Server — `supabase/functions/detective-asset-upload/` (28 tests, run by Vitest)

`validate.test.ts` (24):

- PNG/JPEG/WebP signatures accepted with real dimensions; PNG without an IHDR chunk rejected.
- GIF, SVG, PDF bytes rejected as unsupported.
- `<!doctype html>`, `<svg>`, `<?php`, `<?xml`, `<script>`, shebang and JSP payloads flagged as active content.
- HTML/SVG/PHP disguised as `.png` rejected (`unsafe_content`).
- Declared type that disagrees with the bytes rejected (`mime_mismatch`), including `image/png` + JPEG bytes.
- `application/octet-stream` accepted when the signature is valid (the header is not trusted).
- `x.png.php`, `x.png.svg`, `x.jpg.html`, `x.webp.exe`, `x.png.sh`, `../cover.png` rejected (`invalid_filename`).
- 5 MiB + 1 byte rejected; 9000 px edge rejected; 0×0 rejected; empty rejected.
- Key building refuses a non-UUID case, unknown kind, bad hash and `.svg`; no path can escape the namespace.

`request-body.test.ts` (4): chunked bodies joined, exact-limit body accepted, over-limit body aborted
mid-stream, absent body treated as empty.

### SQL — `supabase/tests/detective_asset_policies.sql` (18 assertions)

- No client INSERT policy remains for case assets (0044).
- A `story.manage` administrator is **denied** a direct upload, while reads/lists and deletes still work.
- The 0042 key helper still accepts a namespaced key and rejects stray, traversal, `.svg` and unknown-kind keys.
- Player and anonymous upload/delete/list remain denied; the object survives every non-admin session.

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
- Upload now goes through the endpoint: multipart carries `case_id`, `kind`, `file`; a returned key
  outside the case namespace is refused; HTTP 401/403/413/415/404 map to `not_authenticated`,
  `forbidden`, `file_too_large`, the server's validation code and `invalid_case_id`; an unreachable
  endpoint maps to `uploader_unavailable` instead of a generic failure.
- Duplicate retry is reported as `duplicate` from the endpoint's response.

## 3. Adversarial scenarios executed

| scenario | result |
|---|---|
| Player writes to another case folder | DENIED (policy + client) |
| Content editor writes outside allowed paths | DENIED |
| Anonymous listing and deletion | DENIED (0 rows / DENIED) |
| Forged MIME types and extensions | DENIED at client + bucket |
| SVG and HTML payloads | rejected by the Edge Function from the bytes (`unsafe_content`); the client copy rejects them too |
| Direct client upload with a valid JWT | DENIED — no INSERT policy exists after 0044 |
| Traversal and malformed paths | 18/18 DENIED |
| Concurrent replacement and deletion | no broken reference; queue records failures |
| Upload success + DB persist failure | compensating delete invoked |
| DB update success + storage delete failure | queued for retry; idempotent |
| Same file reused by multiple records | not deleted while referenced |
| Same file uploaded concurrently twice | second treated as success (duplicate) |

## 4. Hosted-only items (BLOCKED, not executed)

- Edge Function at runtime: Deno execution, service-role upload, duplicate handling, and the
  401/403/413/415 responses. The validator and body limiter are executed by Vitest; the HTTP handler is not.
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
