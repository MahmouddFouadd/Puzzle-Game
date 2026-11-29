# Phase 0.9.1 — Security Review: Detective Studio asset uploader

Scope: `src/detective/assets.ts`, `src/detective/CaseImageField.tsx`, the Studio integration in
`src/pages/admin/DetectiveCaseEditor.tsx` and `src/detective/HotspotEditor.tsx`, migration
`0041_detective_case_asset_uploader.sql`, and the Storage policies of the existing bucket
`detective-case-assets` (created by `0035`).

Uploaded files are treated as untrusted input. Nothing in this phase weakens an existing policy, adds a
public bypass, or introduces a secret.

## 1. Enforcement chain

```
Studio UI (admin only: /admin route + story.manage)
  └─ CaseImageField            client-side gate (type, size, namespace) — convenience, not a boundary
      └─ Storage API            RLS on storage.objects (0035 + 0041)
          └─ PostgREST          RLS on detective_* tables (0012)
```

Every operation therefore has a server-side decision behind it:

| Operation | Server decision |
|---|---|
| Upload | `INSERT` policy: `bucket_id = 'detective-case-assets'` **and** `has_permission('story.manage')` **and** key matches `cases/<uuid>/<kind>/<file>` |
| List / preview | `SELECT` policy (new in `0041`): bucket **and** `story.manage` |
| Replace content | `UPDATE` policy (`0042`): bucket **and** `story.manage` **and** both old and new keys pass `detective_case_asset_key_ok` (case, kind and extension unchanged) |
| Delete object | `DELETE` policy (`0035`): bucket **and** `story.manage` |
| Write the reference into a case/scene/evidence/suspect row | table RLS: `detective_*_staff_all` → `story.manage` (migration `0012`) |

`has_permission('story.manage')` is held by `SUPER_ADMIN` (`*`), `ADMIN` and `CONTENT_EDITOR` only —
verified in `0001_foundation.sql`. Players, hosts and room owners have no path to any of these policies.

## 2. Requirement-by-requirement

### 2.1 Authentication and authorisation on every operation
* No anonymous write path: the bucket's policies are `to authenticated` only, and `anon` has no policy
  (a request without a JWT is refused by RLS, not by the UI).
* No service-role key: the client only ever uses the anon key from `VITE_SUPABASE_ANON_KEY`; the bundle
  contains no `service_role`, `sbp_`, `sk-` or private-key material (secret scan in
  `PHASE_0_9_1_TEST_EVIDENCE.md` §4).
* The Studio route is already gated by the admin layout; the RLS policies are the real boundary.

### 2.2 Storage object ownership and case-level access
The key is `cases/<case-uuid>/<kind>/<sha256>.<ext>`.
* `0041` rejects anything that is not exactly four segments under `cases/`, with a UUID, a known kind
  and an image extension — stray keys, `../` traversal, `.svg`, and unknown kinds are refused
  (asserted in `detective_asset_policies.sql` §4).
* The client refuses to **replace or delete** any object outside the case it is editing
  (`isCaseAssetObjectPath()`), so one case's editor can never mutate another case's files, even though
  an administrator could if they tried directly.
* Honest limitation: every `story.manage` holder can edit every case by design (`0012` grants
  content-wide staff policies), so "case-level" here is data integrity plus an explicit namespace, not
  per-case tenancy. Introducing per-case ownership would require a new column and grants and is out of
  scope for this phase.

### 2.3 RLS for SELECT / INSERT / UPDATE / DELETE (corrected in Phase 0.9.1-B)
`0035` originally covered INSERT/UPDATE/DELETE. `0041` added the missing SELECT and tightened INSERT
to the namespace. `0042` (Phase 0.9.1-B) closes the UPDATE escape that the Phase 0.9.1-A audit
proved: the UPDATE policy now requires **both** the old and the new key to pass
`detective_case_asset_key_ok`, which enforces the same case UUID, kind and extension for both sides.
An UPDATE can no longer move an object outside `cases/<case-uuid>/<kind>/`, change its extension, or
rename it into another case's folder. Legacy objects remain manageable because the *old* key is
validated against the same function; an object that was never in the namespace (for example a manually
uploaded `legacy/cover.png`) cannot be renamed into the namespace, but it can still be updated in place
or deleted. DELETE is deliberately left exactly as `0035` wrote it so pre-existing objects at legacy
keys remain removable. All four policies are asserted to be authenticated-only in the SQL suite.

### 2.4 File size and MIME validation
* Client: `validateCaseAssetFile()` — allow-list of `image/jpeg|png|webp` (plus the `image/jpg` alias),
  5 MiB ceiling, non-empty file.
* Server: the bucket itself enforces `file_size_limit = 5242880` and
  `allowed_mime_types = {image/jpeg,image/png,image/webp}`, and `0041` additionally requires the key to
  end in `.png|.jpg|.webp`. A client that bypasses the UI still hits the bucket limits.
* No SVG (`image/svg+xml` can carry script), no HTML, no PDF, no archives.
* `createImageBitmap` is **not** used to trust dimensions; nothing about the file's declared type is
  reused to build the key — the extension comes from the validated MIME type.

### 2.5 Path traversal and unsafe names
The original file name never reaches a storage key. `sanitizeAssetFilename()` is used for display only
and strips control characters and path separators. `isSafeObjectKey()` rejects empty/`.`/`..` segments,
leading `/`, backslashes, control characters, `?` and `#`. Keys are generated from a SHA-256 digest.

### 2.6 Cross-case access
See §2.2. Reads: the bucket is public, so any object whose URL is known is readable — that is the
pre-existing model (§3 R-1) and unchanged here.

### 2.7 Players cannot upload or delete administrative assets
Asserted in SQL as a signed-in player: upload → `insufficient_privilege`; delete → 0 rows affected; list
→ 0 rows. Asserted again as `anon`. The `detective_asset_policies.sql` suite runs with RLS actually
enforced (`set role authenticated` / `set role anon`), so these are runtime refusals, not policy-text
checks.

### 2.8 Public URLs, signed URLs, access policy
The uploader stores the deterministic public URL (`getPublicUrl()`), which is what every Detective
screen already renders. No signed URL and no token is persisted; nothing expires and nothing leaks a
credential. References coming from elsewhere are re-validated before any delete: a reference that is not
a key or a public URL **of this bucket** produces `invalid_reference` and the object is not touched.

### 2.9 No secret in the client
Only `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY` (already public by design) are read. The
`service_role` key is never referenced. `.env` files were not created, read or modified.

## 3. Residual risks and accepted trade-offs

| # | Risk | Severity | Position |
|---|---|---|---|
| R-1 | The bucket is **public**: an unpublished draft scene image is readable by anyone who knows the exact URL | Low | Pre-existing design (`0035`, and every consumer renders a plain URL). Mitigations: keys are content-addressed 64-hex names (unguessable), non-admins cannot list the bucket, and draft paths are never delivered to players. Changing to a private bucket + signed URLs would touch every Detective screen and is a separate, larger change. |
| R-2 | Any `story.manage` holder can write any case's folder | Low | Consistent with `0012`'s content-wide staff model; the namespace prevents accidental cross-case writes and blocks traversal. |
| R-3 | A delete that races a simultaneous reference write could remove an image another row just adopted | Very low | Removal is only reachable from the editor after the reference is cleared; the reference count is taken immediately before `remove()`. A concurrent replace by the same admin would re-upload a new object under a new hash. |
| R-4 | Orphaned objects if the Admin closes the tab between upload and persist | Very low | A retry produces the same content-addressed key and is reported as a duplicate, so retrying is always safe; a leftover object is unreferenced and harmless (and there is no list-and-purge job yet). |
| R-5 | Client-side size/type checks could be bypassed by a custom client | None | The bucket enforces both limits server-side; the client check exists for UX. |
| R-6 | The 5 MiB limit rejects large phone photos with a clear message instead of compressing them | Info | Message is actionable in both languages; automatic compression is a possible follow-up, not a safety issue. |

## 4. Migration safety

* Additive and forward-only; `0035` and the Phase 0.9 grading fix `0036` are untouched.
* Only `storage.objects` policies change; no table, column, function, grant or data is created, dropped
  or rewritten. `migration_privileges.sql` (TRUNCATE posture, bucket public) still passes, which is
  the regression guard for exactly that. Phase 0.9.1-B's `0043` adds one table
  (`detective_asset_cleanups`, for the deferred cleanup queue), so that guard now expects **87** public
  tables (was 86); the new table has RLS enabled and is `story.manage`-only.
* Rollback: see the header of `0041` — drop the read policy, recreate the upload policy as `0035` had
  it. Rolling back re-opens arbitrary keys and hides listing; it never deletes stored objects.
* Applied nowhere: no `supabase db push`, no linked project, no production Storage change. The local
  scratch databases (`t`, `mig`, `assets`) are disposable.

## 5. Review conclusion

No new high or critical finding. The uploader is authorised by the same `story.manage` permission that
already governs the Detective Studio, its keys are namespaced and content-addressed, replacement and
removal are ordered so that a broken reference cannot outlive an object (or vice versa), and the two
behavioural gaps that existed on the server (no SELECT policy, unrestricted key shape) are fixed by an
additive migration with a documented rollback.

**Open items that are not code problems:** apply `0041` in staging, run one real upload as an
administrator and one refusal as a player against the hosted project, and decide separately whether the
bucket should stay public (R-1).


---
## Phase 0.9.1-B remediation status
See `PHASE_0_9_1_B_SECURITY_REMEDIATION.md` for the full per-finding status. Summary:
* F-1 (UPDATE namespace escape) — **FIXED** by `0042`.
* F-5 (referenced-asset deletion) — **FIXED** by the reference-protection trigger in `0043` plus the
  deferred cleanup queue; a Storage delete can no longer orphan a referenced object.
* F-4 (replace/remove interleaving) — **FIXED** by `replaceCaseAsset` compensation and the idempotent
  cleanup queue.
* F-6/F-7 (payload bytes) — **FIXED**: `0044` removes the client INSERT policy on `storage.objects` for
  case assets, and the `detective-asset-upload` Edge Function validates the bytes (signature, dimensions,
  active content, double extensions, declared-type mismatch, 5 MiB / 8192 px) before writing with the
  service role. The browser copy in `src/detective/imageSignature.ts` is advisory only. The handler's
  runtime behaviour is unverified until deployed (recorded in the release decision).
* F-2/F-3 (cross-case writes, listing scope) — **ACCEPTED WITH APPROVAL REQUIRED**: consistent with
  the content-wide `story.manage` model in `0012`.
* Public bucket / draft exposure — **ACCEPTED WITH APPROVAL REQUIRED**: recorded as a product decision.
