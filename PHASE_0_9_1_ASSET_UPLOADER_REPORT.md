# Phase 0.9.1 — Detective Studio Asset Uploader

**Status:** implemented, tested locally, committed on an isolated branch. **Not deployed, not merged, no
production or staging database touched.**

| | |
|---|---|
| Branch | `phase-0.9.1/detective-asset-uploader` |
| Base commit | `55d5c4eed379f4da71e44578f2ca40e372d3f701` (head of `shared/development`) |
| Migration | `supabase/migrations/0041_detective_case_asset_uploader.sql` (new, forward-only) |
| Bucket | `detective-case-assets` — unchanged: public read, 5 MiB, `image/jpeg`, `image/png`, `image/webp` |

## 1. The gap this closes

The Phase 0.9 report recorded that `detective-case-assets` exists (migration `0035`), that the studio
policy requires `story.manage`, and that **nothing in the client ever uploads to it**:

* `src/pages/admin/DetectiveCaseEditor.tsx` inserted a scene with an `image_path` **typed by hand** into
  a text box labelled "Image path or URL";
* `grep -rn "storage.from" src` matched only `story-originals` (the story/content uploader);
* the closest thing to a test, R12, validated an asset *path*, never an upload.

So the bucket was configured but unreachable from the product. Phase 0.9.1 adds the uploader.

## 2. What was audited first

| Area | Finding |
|---|---|
| Detective Studio UI | `src/pages/admin/DetectiveStudio.tsx` (case list) → `DetectiveCaseEditor.tsx` (scenes, hotspots, publish) → `src/detective/HotspotEditor.tsx` (clues) |
| Data model | `detective_cases.cover_image_path`, `detective_scenes.image_path` (NOT NULL), `detective_evidence.zoom_image_path`, `detective_suspects.portrait_path` — all `text`, all already carried through the published payloads (`0021`, `0029`, `0030`, `0033`) |
| Rendering | `src/pages/DetectiveCatalog.tsx#imageUrl()` returns absolute URLs untouched and prefixes anything else with `/`; the same helper feeds the catalog, case page, session, report and party screens. An absolute Storage URL therefore renders everywhere with **no change to the player code**. |
| Storage config | `0035` creates/updates the bucket: `public = true`, `file_size_limit = 5242880`, `allowed_mime_types = {jpeg,png,webp}`; INSERT/UPDATE/DELETE policies require `story.manage` |
| Policies | `0012` gives `story.manage` holders full RLS on cases, versions, scenes, evidence, suspects. There was **no SELECT policy** on the bucket, so an admin client could upload but not list what it had uploaded |
| Migrations/tests | `0035` policies, `migration_privileges.sql` asserts the bucket is public, `run_migration_checks.sh` builds that state from scratch |
| Schema fit | The existing columns can safely store the reference (a public URL). **No new table and no schema change were needed**, which keeps the 86-table regression guard in `migration_privileges.sql` valid. |

**Conclusion:** the schema and RLS *can* support an uploader. The only missing server-side pieces were a
SELECT policy for the studio and a write namespace; both are added by `0041` (see §4).

## 3. What was built

### 3.1 `src/detective/assets.ts` — the upload core

* `validateCaseAssetFile()` — MIME allow-list (`jpeg`/`jpg`/`png`/`webp`), 5 MiB ceiling, non-empty; the
  extension is derived from the MIME type, **never** from the client file name.
* `sanitizeAssetFilename()` — display-only; strips control characters, path separators and leading dots.
* `caseAssetPath()` — `cases/<case-uuid>/<kind>/<sha256>.<ext>`; content-addressed, so identical bytes
  always produce the identical key and different bytes can never collide.
* `isCaseAssetObjectPath()` / `assetObjectPath()` — the key must belong to *this* case's namespace;
  a reference may be a key or a Supabase public/signed URL of **this** bucket, anything else (other
  origin, other bucket, protocol-relative, `javascript:`, traversal) resolves to `null`.
* `uploadCaseAsset()` — validates, hashes (SHA-256 in the browser), uploads with `upsert: false`, and
  treats "already exists"/409 as a **successful duplicate** rather than an error.
* `replaceCaseAsset()` — upload new → persist new reference → delete the previous object; if persisting
  fails the freshly uploaded object is deleted again (compensating action), so a failed replace leaves
  neither an orphan nor a broken row.
* `removeCaseAsset()` / `deleteCaseAssetObject()` — clear the reference first, then delete only if no
  row in `detective_scenes`, `detective_evidence`, `detective_cases` or `detective_suspects` still
  points at the object.
* `assetErrorText()` — every failure code in Arabic and English.

### 3.2 `src/detective/CaseImageField.tsx` — the reusable field

Preview, upload, replace, remove, staged progress (`validating → hashing → uploading → saving →
cleaning`), success/error messages with `role="status"`/`role="alert"`, keyboard-accessible file
picker, `accept` restricted to the three bucket types, disabled state, `dir`-agnostic layout that
follows the app's language switch (all copy is passed in Arabic or English), responsive
(`aspect-video`, `flex-wrap`, small-screen-first buttons).

### 3.3 Studio integration (no separate page)

| Where | Control |
|---|---|
| `DetectiveCaseEditor` → new **Cover image** section | upload/replace/remove `detective_cases.cover_image_path` |
| `DetectiveCaseEditor` → active scene | upload/replace/remove `detective_scenes.image_path` (hotspots are stored as image percentages, so they survive a replacement) |
| `DetectiveCaseEditor` → **New scene** form | the old free-text path box is gone; the scene image is uploaded first and the "Add scene" button stays disabled until it exists |
| `HotspotEditor` → selected clue | optional close-up image → `detective_evidence.zoom_image_path` |

The `suspect` kind is accepted by the path/namespace layer (and by `0041`) for the suspect editor, which
does not exist in the Studio yet — no UI was invented for it in this phase.

## 4. Migration `0041` (new, never rewrites `0035` or `0036`)

```sql
-- 1. SELECT for administrators (the studio can list/preview its own objects).
create policy detective_case_assets_admin_read on storage.objects
for select to authenticated
using (bucket_id = 'detective-case-assets' and public.has_permission('story.manage'));

-- 2. INSERT is restricted to the case namespace (namespaced with string_to_array, so it runs on a
--    plain PostgreSQL scratch database as well as on Supabase).
create policy detective_case_assets_admin_upload on storage.objects
for insert to authenticated
with check (
  bucket_id = 'detective-case-assets'
  and public.has_permission('story.manage')
  and array_length(string_to_array(name, '/'), 1) = 4
  and (string_to_array(name, '/'))[1] = 'cases'
  and (string_to_array(name, '/'))[2] ~* '^[0-9a-f]{8}-…-[0-9a-f]{12}$'
  and (string_to_array(name, '/'))[3] in ('cover','scene','evidence','suspect')
  and (string_to_array(name, '/'))[4] ~* '^[a-z0-9][a-z0-9._-]*\.(png|jpg|webp)$'
  and (string_to_array(name, '/'))[4] !~ '\.\.'
);
```

Deliberately unchanged: the bucket stays **public** (the existing rendering model for every consumer),
`UPDATE` and `DELETE` keep `0035`'s `story.manage` policies verbatim so any object already stored under
an older key can still be replaced or removed, and no table/column/grant is added.

**Rollback limitation (documented in the migration itself):** rollback means dropping
`detective_case_assets_admin_read` and recreating the upload policy exactly as `0035` wrote it — that
re-opens arbitrary object keys in the bucket and hides the studio's listing. Stored objects, the bucket
row and every case/scene/evidence row are never touched by a rollback.

## 5. Files changed

New (7 code/test/infra + 4 docs):

```
src/detective/assets.ts
src/detective/assets.test.ts
src/detective/CaseImageField.tsx
src/detective/CaseImageField.test.tsx
supabase/migrations/0041_detective_case_asset_uploader.sql
supabase/tests/detective_asset_policies.sql
supabase/tests/run_asset_checks.sh
```

Modified:

```
src/detective/HotspotEditor.tsx          (+ clue close-up field, caseId prop, zoom_image_path selection)
src/detective/api.ts                     (getAdminCase also selects cover_image_path)
src/pages/admin/DetectiveCaseEditor.tsx  (cover/scene/new-scene uploaders replace the text input)
.github/workflows/sql-tests.yml          (runs the new asset policy suite and audits its log)
```

Documents: this report, `PHASE_0_9_1_SECURITY_REVIEW.md`, `PHASE_0_9_1_TEST_EVIDENCE.md`,
`docs/release/PHASE_0_9_1_ASSET_ADMIN_GUIDE.md`.

## 6. Capability checklist

| Requirement | Where |
|---|---|
| Upload images to `detective-case-assets` | `uploadCaseAsset()` → `storage.from('detective-case-assets').upload()` |
| Associate with the correct case / scene / evidence row | `cases/<case-uuid>/…` keys; persist callbacks in the editor write the owning row only |
| Preview selected and uploaded images | `CaseImageField` (instant preview after upload, error fallback) |
| Progress and clear success/error states | staged progress bar + `role=status` / `role=alert` copy |
| Replace without broken references | `replaceCaseAsset()` order: upload → persist → delete old |
| Safe removal | `removeCaseAsset()`: clear → reference count → delete |
| Type/size validation before upload | `validateCaseAssetFile()` + bucket `allowed_mime_types` / `file_size_limit` |
| Unsafe filenames / traversal | file name never reaches the key; namespace + `isSafeObjectKey()` |
| Collision-resistant paths | SHA-256 of the bytes |
| No duplicate on retry | content-addressed key + `upsert:false` + duplicate treated as success |
| Network / interrupted uploads | error surfaced, input reset so the same file can be retried; nothing persisted before the upload succeeds |
| Unauthorised users cannot upload/replace/delete | Storage RLS (`story.manage`) + table RLS (`0012`) |
| Existing references/cases preserved | references are only ever replaced by an explicit action; publish payloads untouched |
| Arabic + English, RTL/LTR, responsive | all copy via `ar`, layout follows the document direction |

## 7. What is still blocked

* **Applying `0041` to staging/production** — needs a provisioned environment and an approved release
  window (`supabase db push` is forbidden here and was not run).
* **A real end-to-end upload against a hosted project** — no Supabase project exists in this workspace,
  so the browser test against live Storage is BLOCKED (see the test evidence file).
* **Screenshots** — no running app with a signed-in administrator was available; none are included
  rather than fabricating one.
* The Android APK was not built (no JDK/SDK here) and is out of scope for this phase.

## 8. Ready for staging?

**Conditionally yes**, as a *code and migration* review artifact: unit, SQL-policy, typecheck, build and
route checks all pass locally, and the migration is additive and reversible by documented forward SQL.
It is not yet "verified in staging": that requires applying `0041`, confirming a bucket object can be
uploaded by a `story.manage` administrator and refused for a player, and one manual smoke test in the
Studio UI (see `PHASE_0_9_1_TEST_EVIDENCE.md` §5 for the exact steps).
