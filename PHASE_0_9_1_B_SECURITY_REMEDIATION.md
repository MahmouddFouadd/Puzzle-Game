# Phase 0.9.1-B — Detective Asset Uploader Security Remediation

**Branch:** `phase-0.9.1-b/asset-security-remediation`
**Base:** `4db18e4e0166de5927ab96ad9a40d624f6f2ada2` (`phase-0.9.1/detective-asset-uploader`)
**Audit source:** `PHASE_0_9_1_A_ADVERSARIAL_AUDIT.md` (PASS WITH ACCEPTED RISKS — CONDITIONS REQUIRED)
**Scope:** remediation only. No production/staging SQL, no deployment, no merge, no push to `main`/`shared/development`.

## 1. What changed

### Migrations (new, sequential, additive — no rewrite of 0036/0041)

- `supabase/migrations/0042_detective_asset_key_guard.sql`
  - Adds `public.detective_case_asset_key_ok(text)` — the single source of truth for the asset key
    grammar (4 segments, UUID case id, known kind, supported raster extension).
  - Re-creates `detective_case_assets_admin_upload` (INSERT) using the function.
  - **Re-creates `detective_case_assets_admin_update` (UPDATE, new name) requiring BOTH the old and the
    new key to pass the function** — closes F-1.
  - Leaves `detective_case_assets_admin_delete` verbatim from `0035`.
  - Rollback SQL documented in the migration header.
- `supabase/migrations/0043_detective_asset_cleanup_queue.sql`
  - `public.detective_case_asset_references(uuid)` — counts references across `detective_cases.cover_image_path`,
    `detective_scenes.image_path`, `detective_evidence_assets.zoom_image_path`, `detective_suspects.portrait_path`.
  - `BEFORE DELETE` trigger `detective_case_asset_protect_referenced` on `storage.objects` — raises
    `asset_in_use` and blocks the delete while any reference exists (F-5).
  - `public.detective_case_asset_cleanup` queue + `detective_case_asset_queue_cleanup(uuid,text)` and
    `detective_case_asset_cleanup_done(uuid)` — deferred, idempotent cleanup with retry (F-4).
  - RLS: `story.manage` holders can read/insert/update the queue; players and anon cannot.
- `supabase/migrations/0044_detective_asset_server_side_upload.sql`
  - Drops `detective_case_assets_admin_upload`, so **no client can INSERT into `storage.objects` for
    case assets any more**. The only writer left is the `detective-asset-upload` Edge Function, which
    uploads with the service role (RLS bypassed by design) after validating the bytes (F-6/F-7).
  - Reads and deletes keep their 0041/0035 policies; `0042`'s UPDATE guard stays as defence in depth.
  - Rollback SQL (re-create the 0041 policy) is in the migration header.

### Server (`supabase/functions/detective-asset-upload/`)

- `index.ts` — `POST` multipart endpoint: requires a Bearer token, re-checks `story.manage` with the
  caller's own JWT, bounds the body (`5 MiB + 128 KiB` envelope), rejects non-multipart, validates the
  file, requires the `detective_cases` row to exist, then uploads with the service role to a key it
  builds itself (`cases/<uuid>/<kind>/<sha256>.<ext>`). Duplicate bytes are reported as `duplicate`
  rather than failing. Every error is a stable code, never a storage message.
- `validate.ts` — the authoritative byte gate: PNG/JPEG/WebP signature sniffing, real dimensions,
  active-content rejection (HTML/SVG/PHP/XML/shebang), double-extension rejection, declared-type
  mismatch rejection, 5 MiB and 8192 px caps. Deliberately Deno-free so Vitest can execute it.
- `request-body.ts` — incremental body reader that aborts past the budget instead of buffering.

### Client (`src/detective/`)

- `imageSignature.ts` (new) — the same checks in the browser, for immediate, precise feedback. It is
  **advisory**: the server re-runs every rule against the bytes and is the only gate that can write.
- `assets.ts` — `uploadCaseAsset` now posts the file to the Edge Function (`functionUploader`),
  maps server codes to the UI's error copy, and refuses a returned key outside the case namespace;
  `replaceCaseAsset` compensates on persist failure and queues cleanup on delete failure;
  `removeCaseAsset` queues cleanup; new `retryPendingCleanup`.
- `CaseImageField.tsx` — surfaces a "Retry cleanup" affordance when `pendingCleanup` is non-empty.
- `DetectiveCaseEditor.tsx` / `HotspotEditor.tsx` — pass `caseId`, render pending-cleanup retry.

### Tests

- `supabase/tests/detective_asset_guard.sql` (34 assertions) + `run_guard_checks.sh`.
- `supabase/tests/detective_asset_policies.sql` updated: no client INSERT policy, direct upload denied
  even for `story.manage`, key grammar still enforced by the helper.
- `supabase/functions/detective-asset-upload/validate.test.ts` (24 tests, runs in Vitest) and
  `request-body.test.ts` (4 tests) — the server-side gate is executed, not just described.
- `src/detective/imageSignature.test.ts` (17 tests).
- `src/detective/assets.test.ts` updated for the endpoint, error mapping and compensation/queue behaviour.
- CI: new step in `.github/workflows/sql-tests.yml` + audit thresholds.

## 2. Finding-by-finding status

| id | severity | status | evidence |
|---|---|---|---|
| F-1 UPDATE namespace escape | Medium | **FIXED** | `0042`, guard suite A5/A6/A7/A8/A9/A10 (all DENIED), A1/A2/A3/A4 (ALLOWED) |
| F-5 referenced-asset deletion | Medium | **FIXED** | `0043` trigger; guard suite B1–B6 |
| F-4 replace/remove interleaving | Medium | **FIXED** | `replaceCaseAsset` compensation + queue; race.audit.ts scenarios 4/5/8 |
| F-6/F-7 payload bytes | Medium | **FIXED** | `0044` removes client INSERT; `detective-asset-upload` validates bytes server-side (`validate.ts`, 24 Vitest tests) |
| F-2 cross-case writes | Low | **ACCEPTED WITH APPROVAL REQUIRED** | content-wide `story.manage` (0012) |
| F-3 listing scope | Low | **ACCEPTED WITH APPROVAL REQUIRED** | SELECT gated on `story.manage` |
| F-8 double extension | Low | **FIXED** | rejected in the Edge Function (authoritative) and in `imageSignature.ts` (advisory) |
| F-9 size/MIME hosted | Low | **BLOCKED** (hosted unverified) | server-side 5 MiB/8192 px gate + bucket limits; hosted Storage behaviour not exercised here |
| F-10 public draft exposure | Low | **ACCEPTED WITH APPROVAL REQUIRED** | see §4 |
| X-1 pack script writer | Info | **ACCEPTED** | 0033 cannot clobber an uploaded cover (content-addressed) |

## 3. Reference protection design (F-5)

Chosen approach: **database-level guard + deferred cleanup queue** (simplest that is genuinely concurrent-safe).

- The `BEFORE DELETE` trigger runs inside the same transaction as the `DELETE FROM storage.objects`,
  so a concurrent insert of a reference that commits before the delete's statement snapshot is taken
  will make the trigger see it and block. A concurrent reference update that commits *after* the delete
  started cannot resurrect the object (the object row is already gone) — this is the documented
  limitation: PostgreSQL cannot make a Storage delete and a table update atomic across two systems.
- Therefore `removeCaseAsset` clears the DB reference **first**, then deletes the object; if the delete
  fails the object is queued for retry. If the delete succeeds but a concurrent re-reference happened
  in between, the trigger would have blocked the delete — so no broken reference can be created by
  this path. The residual race (reference added in the same millisecond the delete commits) is
  impossible because the trigger sees any committed reference.
- Shared references: `detective_case_asset_references` counts across all four tables; an object is
  deleted only when the count is zero.

## 4. Public bucket / draft exposure decision

The bucket stays public (existing model, `0035`). Draft images are readable by anyone holding the exact
URL forever. Mitigations in place: SELECT is `story.manage`-only (no listing by players), the public
catalogue is `status = 'PUBLISHED'`-filtered, and keys are 256-bit content hashes (unguessable).

**Decision required from the product owner:** either accept leak-only exposure of draft assets, or
approve a follow-up phase to migrate to a private bucket with signed URLs (impact: published rendering,
existing absolute URLs, Detective Mode, admin previews, mobile clients). Bucket visibility is **not**
changed in this phase.

## 5. Content validation boundary (F-6/F-7)

The repository already ships Supabase Edge Functions (`supabase/functions/content-studio-generate`, which
already uses `SUPABASE_SERVICE_ROLE_KEY` inside Deno), so a genuine server-side validator was implementable
without inventing a new runtime. It is implemented as follows.

1. **The browser cannot write case assets.** `0044` drops the client INSERT policy. `authenticated` has no
   INSERT policy left on `storage.objects` for this bucket, so a `story.manage` user cannot POST bytes with
   curl, and `upsert` cannot sidestep it. Players and anon were already denied.
2. **One endpoint validates and writes.** `detective-asset-upload` re-authenticates the caller, re-checks
   `story.manage` with the caller's JWT, bounds the body before buffering, then decides the format from the
   bytes: signature sniffing, real dimensions, active-content rejection, double-extension rejection,
   declared-type mismatch rejection, 5 MiB and 8192 px caps. Only then does it write, with the service role,
   to a key it composes itself (`cases/<uuid>/<kind>/<sha256>.<ext>`).
3. **The browser copy is advisory.** `imageSignature.ts` repeats the rules for instant feedback in the editor.
   If it were removed or bypassed, the server would still refuse the payload; the documentation no longer
   relies on it as a control.

Residual limits, stated plainly:

- The endpoint cannot be executed in this environment (no Deno runtime, no hosted project). Its validator is
  covered by 24 Vitest tests and its request bounding by 4; the HTTP handler itself, the service-role upload and
  the 401/403/413/415 responses are **unverified until deployed to staging** (§7).
- The service role can always write; a bug in this function would be a bug in a privileged path. It is small,
  dependency-free apart from `@supabase/supabase-js`, and every branch returns a fixed error code.
- Deployment order matters: the function must exist before `0044` is applied where the studio is in use,
  otherwise uploads fail closed with `upload_failed`/`uploader_unavailable` (the editor shows a retry message).
- The bucket's `allowed_mime_types` and `file_size_limit` remain as a second, Storage-side control.

## 6. Tests run

See `PHASE_0_9_1_B_TEST_EVIDENCE.md`. Summary: Vitest 27 files / 265 tests pass; tsc 0; build 0;
SQL asset 18 assertions + guard 34 assertions pass; migration 9/9; full run_all 134 + detective 30.

## 7. Not verified (BLOCKED)

- The Edge Function at runtime: Deno execution, service-role upload, duplicate handling and the
  401/403/413/415 responses (no Deno binary and no hosted project here). Its validator and body limiter
  are executed by Vitest; the handler is not.
- Real hosted upload end-to-end (no project/credentials here).
- Server-side MIME/size enforcement by the hosted Storage service.
- Signed-in AR/EN browser walkthrough and screenshots.
- Android APK build (no JDK/SDK).
- Private-bucket migration (not attempted).
