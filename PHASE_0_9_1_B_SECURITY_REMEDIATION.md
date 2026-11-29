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

### Client (`src/detective/`)

- `imageSignature.ts` (new) — magic-byte validation for PNG/JPEG/WebP, rejects HTML/SVG/PHP and
  double extensions, normalises extension/MIME, enforces `CASE_ASSET_MAX_BYTES`. **Client-side only.**
- `assets.ts` — `validateCaseAssetFile` now calls `validateBytes`; `replaceCaseAsset` compensates on
  persist failure and queues cleanup on delete failure; `removeCaseAsset` queues cleanup; new
  `retryPendingCleanup`.
- `CaseImageField.tsx` — surfaces a "Retry cleanup" affordance when `pendingCleanup` is non-empty.
- `DetectiveCaseEditor.tsx` / `HotspotEditor.tsx` — pass `caseId`, render pending-cleanup retry.

### Tests

- `supabase/tests/detective_asset_guard.sql` (34 assertions) + `run_guard_checks.sh`.
- `src/detective/imageSignature.test.ts` (17 tests).
- `src/detective/assets.test.ts` updated for the new compensation/queue behaviour.
- CI: new step in `.github/workflows/sql-tests.yml` + audit thresholds.

## 2. Finding-by-finding status

| id | severity | status | evidence |
|---|---|---|---|
| F-1 UPDATE namespace escape | Medium | **FIXED** | `0042`, guard suite A5/A6/A7/A8/A9/A10 (all DENIED), A1/A2/A3/A4 (ALLOWED) |
| F-5 referenced-asset deletion | Medium | **FIXED** | `0043` trigger; guard suite B1–B6 |
| F-4 replace/remove interleaving | Medium | **FIXED** | `replaceCaseAsset` compensation + queue; race.audit.ts scenarios 4/5/8 |
| F-6/F-7 payload bytes | Medium | **BLOCKED** | client magic bytes only; no Edge Function in repo |
| F-2 cross-case writes | Low | **ACCEPTED WITH APPROVAL REQUIRED** | content-wide `story.manage` (0012) |
| F-3 listing scope | Low | **ACCEPTED WITH APPROVAL REQUIRED** | SELECT gated on `story.manage` |
| F-8 double extension | Low | **FIXED** (client) | `imageSignature.ts` |
| F-9 size/MIME hosted | Low | **BLOCKED** (hosted unverified) | client + bucket limits |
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

## 5. Client-side validation boundary (F-6/F-7)

`imageSignature.ts` verifies magic bytes and rejects HTML/SVG/PHP and double extensions, but this is a
convenience gate, not a security boundary — a hostile client can bypass it. Genuine server-side
validation would require a Supabase Edge Function or a server-side upload endpoint, neither of which
exists in this repository's architecture (Vite SPA + Supabase client). Implementing one here would
require introducing service-role credentials into a new runtime, which is out of scope and would
violate the "never expose service-role in browser code" rule.

**Consequence:** the feature is BLOCKED for staging on the F-6/F-7 requirement unless the product owner
either (a) accepts client-side magic bytes as the interim control, or (b) authorises a follow-up
phase that adds a server-side validator. The bucket's `allowed_mime_types` and `file_size_limit` remain
the only server-side controls today.

## 6. Tests run

See `PHASE_0_9_1_B_TEST_EVIDENCE.md`. Summary: Vitest 25 files / 226 tests pass; tsc 0; build 0;
SQL asset 17 assertions + guard 34 assertions pass; migration 9/9; full run_all 134 + detective 39.

## 7. Not verified (BLOCKED)

- Real hosted upload end-to-end (no project/credentials here).
- Server-side MIME/size enforcement by the hosted Storage service.
- Signed-in AR/EN browser walkthrough and screenshots.
- Android APK build (no JDK/SDK).
- Private-bucket migration (not attempted).
