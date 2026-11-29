# Phase 0.9.1-A — Independent Adversarial Security Audit

**Audited commit:** `4db18e4e0166de5927ab96ad9a40d624f6f2ada2`
**Branch:** `phase-0.9.1/detective-asset-uploader` (working tree clean at audit start and end)
**Base:** `55d5c4eed379f4da71e44578f2ca40e372d3f701` (`shared/development`)
**Audit type:** read-only, independent, adversarial. No production/staging/shared branch was touched, nothing was committed or pushed.

**Verdict:** **PASS WITH ACCEPTED RISKS**

Two invariants the feature documentation claims do **not** hold for every principal: the storage namespace can be escaped by an `UPDATE` rename (F-1, staff-only), and "no broken references" is enforced by the client, not the database (F-5). Neither crosses a privilege boundary: anonymous and player principals are denied every operation, and both findings require `story.manage`, which already grants write access to all case folders. They must be corrected or explicitly accepted before any multi-tenant or per-case-ownership model is built on this bucket.

---

## 1. Method (what was executed, not inferred)

Nothing in this report is inferred from a policy name. Every claim below was produced by executing SQL as the real PostgreSQL roles, or by executing the real `src/detective/assets.ts` against an adversarial storage double.

| Artifact | Purpose | Result |
| --- | --- | --- |
| `audit/phase-0.9.1-a/adversarial_storage.sql` | 51 executed assertions over `anon` / player / content editor / admin / super admin, including the full path matrix and rename/delete probes | **51/51 met**, exit 0 |
| `audit/phase-0.9.1-a/run_audit.sh` | Disposable DB (`audit091`), applies all 41 migrations from `supabase/migrations` in order, Supabase-like grants, runs the matrix | exit 0 |
| `audit/phase-0.9.1-a/race.audit.test.ts` | 15 adversarial tests over the real uploader: concurrency, compensation, shared references, spoofed payloads, cross-case deletion | **15/15 pass** |
| Product suites re-run on the audit commit | `npx vitest run` (24 files / 208 tests), `run_asset_checks.sh` (17 assertions), `run_migration_checks.sh` (9 checks) | all pass |

The audit harness files are deliberately **uncommitted**. They exist only in this workspace; deleting `audit/phase-0.9.1-a/` removes them without touching the branch.

Reproduce:

```sh
export PATH="$PWD/.verify-tools/pg/bin:$PATH" PGHOST=127.0.0.1 PGPORT=5433 PGUSER=postgres
sh audit/phase-0.9.1-a/run_audit.sh audit091        # SQL matrix, exits non-zero on any unmet expectation
npx vitest run audit/phase-0.9.1-a/race.audit.test.ts
```

---

## 2. Effective permissions, proven per principal

Policy inventory as applied (`pg_policies`, `storage.objects`):

| policy | cmd | roles | predicate |
| --- | --- | --- | --- |
| `detective_case_assets_admin_read` (0041, new) | SELECT | authenticated | bucket + `has_permission('story.manage')` |
| `detective_case_assets_admin_upload` (0035, **tightened**) | INSERT | authenticated | bucket + `story.manage` + 4 segments + `cases` + UUID + kind ∈ {cover,scene,evidence,suspect} + `^(png\|jpg\|webp)$` + no `..` |
| `detective_case_assets_admin_update` (0035, unchanged) | UPDATE | authenticated | bucket + `story.manage` (both `using` and `with check`) |
| `detective_case_assets_admin_delete` (0035, unchanged) | DELETE | authenticated | bucket + `story.manage` |

Executed result matrix (row counts are real rows; `NO_ROWS` = RLS silently filtered the statement, `DENIED` = `42501`):

| principal | SELECT (list) | INSERT | UPDATE (rename) | DELETE |
| --- | --- | --- | --- | --- |
| **Anonymous** (`set role anon`) | `0` rows | DENIED (case path, stray key, other bucket) | `NO_ROWS` | `0 rows` |
| **Player** (authenticated, no `story.manage`) | `0` rows | DENIED — own-case-looking folder **and** another case's folder | `NO_ROWS` | `0 rows` |
| **Content editor** (`CONTENT_EDITOR`) | all rows in bucket | allowed **only** inside `cases/<uuid>/<kind>/<name>.(png\|jpg\|webp)`; any case folder (F-2) | **any row in the bucket, to any name callers choose** (F-1) | any row in the bucket (F-3) |
| **Admin** (`ADMIN`) | same as editor | same as editor | same as editor | same as editor |
| **Super admin** (`SUPER_ADMIN`, `*`) | same as editor | same as editor | same as editor | same as editor |

`SUPER_ADMIN` is not stronger here: `has_permission('story.manage')` is already true for `story.manage`, so `*` adds nothing on this bucket. There are exactly three distinct effective classes: anonymous, authenticated-without-`story.manage`, authenticated-with-`story.manage`.

Both `INSERT` and `DELETE` grants exist for `anon` in the local harness, so `0 rows`/`DENIED` above is RLS refusing, not a missing privilege.

**No grant in this bucket targets `anon` or `public`.** The one `ALL` policy on storage is pre-existing `story_files_staff` (`story-originals`, `story-pieces`, `authenticated`, `story.manage`) — see X-1; it does not touch `detective-case-assets` beyond confirming those buckets are private (`public = f`).

---

## 3. Migration 0041 versus the original 0035

0041 is `create policy`/`drop policy` only; it does not touch tables, data or the bucket row.

- `0036` and the Phase 0.9 grading fix are **not** in the commit (`git diff 55d5c4e 4db18e4 --name-only` matches no `0036`), and 0041 is the last migration (`0041` follows `0040`).
- `detective_case_assets_admin_upload`: 0035 had `bucket_id AND has_permission('story.manage')`; 0041 recreates it with the namespace, UUID, kind, extension and `..` predicates. **Strictly stronger** for INSERT.
- `admin_update`, `admin_delete`: byte-for-byte the same predicate as 0035. **Not strengthened** — this is F-1.
- `admin_read`: new and additive — it does not widen anything, because an INSERT-only table with no SELECT policy means staff could not list their own uploads. Before 0041 the bucket had no SELECT policy at all, so `SELECT` returned 0 rows for everyone including admins.
- Bucket stays public with `file_size_limit = 5242880` and `allowed_mime_types = {image/jpeg,image/png,image/webp}` (0035, unchanged).
- The migration header documents rollback; the rollback drops both new policies and re-creates the 0035 INSERT text, which is accurate.

---

## 4. Public bucket and draft-asset exposure

`storage.buckets` for this project: `detective-case-assets | public = t | 5242880 | image/jpeg,image/png,image/webp`; `story-originals | public = f`; `story-pieces | public = f`. The detective bucket is the only public one, as designed.

**Consequence (structurally certain, not executable here):** any object uploaded from a DRAFT case is served to anyone who knows the URL at `/storage/v1/object/public/detective-case-assets/cases/<case>/<kind>/<sha256>.<ext>`, with no auth and no expiry. The URL is unguessable in practice (SHA-256 of content), but once it leaks — screenshot, chat, browser history, a referer header, an exported CSV — it is readable forever, including after the case is deleted from the database.

**What is *not* exposed to players:** enumeration. `SELECT` is `story.manage`-only, so a player or anonymous user gets 0 rows from both `storage.objects` and the Storage list endpoint. The anon-executable catalog function is status-scoped: `get_detective_case_catalog()` filters `where c.status = 'PUBLISHED'` (0033), so draft cover/scene paths are never handed to a player. Draft images are therefore discoverable only by URL leakage, not by browsing.

**Is that acceptable?** For a single-tenant content team, yes — with the decision recorded explicitly. It is *not* acceptable if draft cases are ever confidential from the public, if case assets carry PII (a photo of a real suspect, a scanned document), or if a leak must be revocable. The cheap alternative is a private bucket plus signed URLs; it costs a rewrite of `imageUrl()` consumers and cache behaviour, so it is a deliberate product decision, not an oversight. See F-8.

---

## 5. Path forgery and traversal

Executed insert attempts as a content editor (26-path matrix; 18 expected-deny cases all denied):

| attempt | result |
| --- | --- |
| `cases/<uuid>/cover/<64hex>.png` / `.../scene/<64hex>.jpg` / `.../evidence/<64hex>.webp` / `.../suspect/<64hex>.png` | ALLOWED (4) |
| `stray.png`, `story-originals/x.png` (no namespace) | DENIED |
| `cases/<uuid>/cover/../../x.png` | DENIED (5 segments) |
| `cases/<uuid>/cover/%2e%2e%2fx.png` (encoded traversal) | DENIED (`%` not in charset) |
| `cases/<uuid>/cover/.png` (dot-file) | DENIED (`^[a-z0-9]`) |
| `cases/<uuid>/cover/x.svg`, `x.html`, `x.htm`, `x`, `x.png.exe` | DENIED |
| `cases/<uuid>/cover//x.png`, `.../x.png/` | DENIED (segment count) |
| `cases/not-a-uuid/cover/x.png`, `cases/<uuid>/avatar/x.png`, `CASES/<uuid>/...` | DENIED |
| `.../x y.png`, `.../x.png\n`, `.../x.png?x=1` | DENIED |
| `cases/<other-case-uuid>/cover/<sha>.png` | **ALLOWED** (F-2) |

Traversal is closed at three layers: the client never builds a key from a filename (`caseAssetPath` derives `<sha256>.<ext>` only), 0041 rejects anything that is not exactly four segments under `cases/`, and the extension whitelist means a mis-named object cannot be rendered as script.

**Rename is the hole.** The `UPDATE` policy is `using (bucket + perm)` / `with check (bucket + perm)`. Executed as a content editor:

```
rename cases/<A>/cover/<h1>.png -> stray.png     ALLOWED
rename stray.png              -> stray.svg       ALLOWED
```

So a staff client (or the Storage dashboard) can move an object out of the namespace and to an `.svg`/`.html` name — the INSERT whitelist is not a bucket-wide invariant. The application never issues a rename (`assets.ts` has no `move`/`update` call, and nothing in `src/` writes `storage.objects`), so this is reachable only through a raw client with a staff JWT. Severity **Medium** as defence-in-depth; **not** a privilege escalation, because the same principal can already write any key that passes the INSERT policy and delete any object.

---

## 6. SHA-256 naming and MIME validation

`caseAssetPath(caseId, kind, sha256hex, ext)` → `cases/<case-uuid>/<kind>/<sha256>.<ext>`, with `ext` derived from the declared MIME, never from `File.name`. `sha256Hex` uses `crypto.subtle.digest('SHA-256', bytes)` over the full `arrayBuffer()`.

What the naming buys, verified by execution:

- **Idempotent retry** — the same bytes always map to one key; a retry after a lost response produces the same path, and the "already exists"/409 branch is treated as success. Test A: both concurrent uploads targeted the identical key, storage ended with one object, exactly one call was flagged `duplicate`.
- **Collision resistance** — different bytes with the same filename produce different keys (test A, second case: 2 objects). A SHA-256 collision is not a practical concern for an image bucket.
- **No filename injection** — the filename never reaches the key, so `"../`, NUL, RTL overrides and Unicode normalisation attacks are simply absent from the design.

What it does **not** buy, stated plainly:

- `validateCaseAssetFile` inspects `File.type` and `File.size` — metadata the client controls. Executed proof: an HTML payload (`<html><script>…`), an SVG (`<svg onload=…>`) and PHP source, each declared `image/png`, all pass the client gate and are stored under a `.png` key. Blocking them relies on the bucket's `allowed_mime_types`, and Supabase's Storage API checks the **declared** content type, not magic bytes. See F-6.
- Size is enforced by the Storage service from `file_size_limit` (5 MiB) plus a client pre-check; 0041 contains no size predicate. A direct SQL insert (as in the local harness) bypasses both. See F-10.

---

## 7. Retry, concurrency, replacement, rollback, deletion

Executed (15/15 pass, `race.audit.test.ts`):

| scenario | observed behaviour | verdict |
| --- | --- | --- |
| same bytes uploaded concurrently twice | identical key, one object, one `duplicate: true` | correct |
| retry after success (409 "already exists") | treated as success, no second object, same URL | correct |
| upload succeeds, DB persist fails | object deleted (compensating), `code: 'persist_failed'`, storage empty | correct — no orphan |
| upload succeeds, persist fails, compensating delete also fails | throws, object retained; nothing references it | acceptable (orphan, not a broken ref) |
| replace: DB persist succeeds, storage delete of the old object fails | new reference kept; `previousRemoved: false`; old object retained | correct — orphan, not a broken ref |
| two replaces on one field | both upload, last persist wins, old key deleted, one orphan possible | acceptable for admin-conflict |
| remove while replacing (remove persists last) | row cleared after the replacement was saved → new object orphaned | **F-4** |
| remove with other rows still referencing | `{removed:false, inUse:true}`, object retained | correct |
| remove with last reference gone | `{removed:true}`, object deleted | correct |
| `DELETE` a key of another case / an external URL | `cross_case_path` / `invalid_reference`, no storage call | correct |
| clearing a manual `/brand-assets/...` path | no storage call | correct |

There is no transaction spanning Storage and Postgres — impossible across services. The design compensates in the right direction: it never persists a reference before the object exists, and a failed cleanup degrades to an orphan rather than a 404 for players.

The one broken-reference vector inside the app is **remove-then-delete** (clear the row, then count, then delete). Between the count and the delete, another client could persist the same URL into a new row; the window is small and requires two administrators acting on one field. F-5 is the larger version of the same class.

---

## 8. Shared references are not deleted while in use

`removeCaseAsset` clears the reference first, then calls `countAssetReferences` across the four columns that can hold a case asset (`detective_cases.cover_image_path`, `detective_scenes.image_path`, `detective_evidence.zoom_image_path`, `detective_suspects.portrait_path`), matching both the object key and the absolute public URL, then deletes only at zero.

Executed: with one remaining reference in `detective_scenes` and one in `detective_evidence`, `removeCaseAsset` returned `{removed:false, inUse:true}` and issued **zero** storage calls; with zero references it deleted. Content-addressing makes this common rather than rare — the same file reused as a cover and a scene image maps to **different** keys because `kind` is part of the path, but the same clue image reused by two hotspot rows maps to one key and is exactly what the count protects.

Two limits worth recording:

1. Counting is **client-side**. Any other writer (Storage dashboard, a custom script, a future Edge Function) can delete a referenced object; the database does not stop it (F-5).
2. Counting is **not case-scoped by the database** — it is one query per table filtered by reference, so a reference from another case does prevent deletion, which is the safe direction.

---

## 9. Every call site that can modify a case image reference

`grep -rn "cover_image_path\|image_path\|zoom_image_path\|portrait_path" src supabase/functions scripts supabase/migrations`, filtered to writes:

| call site | operation | guarded by |
| --- | --- | --- |
| `src/pages/admin/DetectiveCaseEditor.tsx:43` `persistCover` | `update detective_cases set cover_image_path` | RLS update policy (`story.manage`) + `RequireAuth permission="story.manage"`; reference comes only from `upload/replace` |
| `src/pages/admin/DetectiveCaseEditor.tsx:49` `persistSceneImage` | `update detective_scenes set image_path = reference ?? ''` | same |
| `src/pages/admin/DetectiveCaseEditor.tsx:58` new-scene insert | `insert detective_scenes (image_path)` — now requires an uploaded image, the free-text path input is gone | same |
| `src/detective/HotspotEditor.tsx:169` | `update detective_evidence set zoom_image_path` | same |
| `supabase/migrations/0033` | fills `cover_image_path` for **published** cases only when `nullif(trim(cover_image_path),'') is null` | cannot overwrite an uploaded cover; derives from that case's own published first scene |
| `scripts/detective-pack-to-sql.mjs` | emits `insert ... cover_image_path/image_path` and `update detective_suspects ... portrait_path` from a content pack | offline developer tool, requires direct DB credentials, outside the runtime threat model (F-9) |
| `src/detective/assets.ts` | `deleteCaseAssetObject` removes objects, never repoints a row | `isCaseAssetObjectPath` + `cross_case_path` |

No server-side function, Edge Function or trigger rewrites these columns. `getAdminCase` only adds `cover_image_path` to its `select`.

---

## 10. The UI does not decide authorization

- Every mutating call uses the browser Supabase client with the signed-in user's JWT. No service-role key exists in `src/` (`grep -i service_role src` matches only a test assertion that asserts its absence).
- `RequireAuth` redirects unauthenticated users to `/login` and renders "not allowed" without the permission; `src/auth/permissions.ts` documents itself as *"UI-only gating. The database (RLS + has_permission) is the real enforcement."*
- Both Detective routes are wrapped: `detective/:id` and `detective` require `story.manage` (`src/App.tsx`).
- The proof that this is not the boundary is section 2: the same operations executed directly as `anon` and as a player are denied by RLS, independent of any React code. Conversely, a staff JWT bypassing the UI entirely still hits the same policies — including the UPDATE hole in F-1.

---

## 11. Storage listing metadata

- **Anonymous / player:** `SELECT` returns `0` rows (executed). No filenames, no keys, no sizes, no `owner`, no `created_at`. The Storage list API requires a `SELECT` policy, so it exposes nothing either.
- **Staff:** `SELECT` is bucket-wide, not case-scoped — a content editor lists every object in the bucket, including cases they do not edit (F-3). Keys contain a case UUID, a kind and a content hash: no original filename, no MIME, no size, no uploader identity beyond `owner` (unset by the app).
- **Bucket metadata:** the local harness grants `SELECT` on `storage.buckets` to `authenticated`; real Supabase does not expose the `storage` schema to clients, so bucket names are not client-readable. This is a stub artifact, not a finding, and is recorded so the harness output is not misread.

---

## 12. Findings

Severity: Critical / High / Medium / Low / Info. "Repro" is the exact executed probe.

### F-1 — Medium — UPDATE policy does not constrain the object name (namespace/extension bypass)

**Evidence (executed as `CONTENT_EDITOR`):**
```
rename cases/<A>/cover/<h1>.png -> stray.png   ALLOWED
rename stray.png              -> stray.svg     ALLOWED
```
**Affected:** `supabase/migrations/0035_detective_public_case_assets.sql` policy `detective_case_assets_admin_update` (left unchanged by 0041); `supabase/migrations/0041_detective_case_asset_uploader.sql`.
**Impact:** the invariant "objects can only exist under `cases/<case>/<kind>/<file>.(png|jpg|webp)`" is guaranteed for INSERT only. A staff principal using the Storage dashboard or a raw client can place an object outside the namespace or with an `.svg`/`.html` name (the bucket `allowed_mime_types` still blocks declaring `image/svg+xml`, but the name is what gets embedded in a URL). No privilege boundary is crossed: the same principal can already insert any in-namespace key and delete any object.
**Correction:** add the same namespace predicate to `UPDATE`'s `using` and `with check` (or `drop policy` and `revoke update on storage.objects` for this bucket, since the app never renames). Mirror the predicate into a small `detective_case_asset_key_ok(name)` function so 0041 and the fix cannot drift.

### F-2 — Low (accepted design) — any `story.manage` holder may write into any case's folder

**Evidence:** editor insert `cases/<other-case-uuid>/cover/<sha>.png` → ALLOWED. Player attempt → DENIED.
**Affected:** `0041` INSERT predicate (validates the shape of the case ID, not ownership of the case).
**Impact:** "case-level access" is an application concept, not a storage boundary. Acceptable for a single content team; blocks any future per-case authoring role.
**Correction:** decide explicitly. If per-case ownership is wanted, the policy needs `exists (select 1 from detective_cases c where c.id = <segment 2> and can_edit_case(c.id))`.

### F-3 — Low (accepted design) — staff SELECT/DELETE are bucket-wide, not case-scoped

**Evidence:** editor lists 10 objects spanning two cases; editor deletes `cases/<other-case>/cover/<h2>.png` → `1 rows`.
**Impact:** same class as F-2; a content editor can remove another case's media. Mitigated only by the client's reference count, and by the fact that a deleted object is an orphan-producing error, not data loss in Postgres.
**Correction:** same decision as F-2.

### F-4 — Low — concurrent remove can clear a field after a replacement was saved (orphan, not breakage)

**Evidence (deterministic interleaving, `race.audit.test.ts` E1):** replace uploads and persists the new URL; a concurrent remove then persists `null`; final row `null`, replacement object present and unreferenced, old object deleted.
**Affected:** `src/pages/admin/DetectiveCaseEditor.tsx` `persistCover`/`persistSceneImage`, `src/detective/HotspotEditor.tsx:169`, `src/detective/assets.ts` `replaceCaseAsset`/`removeCaseAsset` (unconditional `update … set <col> = …`).
**Impact:** integrity only — lost selection plus a paid-for orphan. Requires two administrators (or two tabs) on the same field simultaneously. No interleaving tested produced a row pointing at a deleted object.
**Correction:** optimistic concurrency — `update … set col = <new> where id = <id> and col is not distinct from <expected>`, and treat `0` affected rows as a conflict the UI reports; and/or disable Remove while an upload is in flight.

### F-5 — Medium — "no broken references" is enforced only by the client

**Evidence (executed in `audit091`):** an object referenced by `detective_cases.cover_image_path` was deleted by a `story.manage` principal through the ordinary DELETE policy — no reference check exists at the database — leaving the row pointing at a missing object:
```
objects before delete: 1
delete as content editor: succeeded (policy: bucket + story.manage)
objects after delete:  0
cover_image_path still set: https://…/cases/…/cover/9999….png
```
**Affected:** `0035`/`0041` DELETE policy; `src/detective/assets.ts` `countAssetReferences` (the only guard, and it runs in the browser).
**Impact:** a Storage-dashboard deletion, a future script, a custom client, or the count→delete race in §7 can create a dangling reference that the app renders as a broken image with no detection and no repair path.
**Correction (pick one, in order of preference):** (a) route deletions through a `security definer` RPC that performs the reference count and the delete atomically, and revoke direct `DELETE` from clients; (b) keep direct delete but add a scheduled integrity query that reports rows whose reference has no object (and objects with no reference) plus a Studio "repair" action; (c) at minimum, document that deletion must go through the app.

### F-6 — Low (not verifiable locally) — payload content is never validated, only the declared type

**Evidence:** HTML, SVG and PHP payloads declared `image/png` pass `validateCaseAssetFile` and are stored under a `.png` key (test F). The bucket whitelist rejects a *declared* `image/svg+xml`/`text/html`, but not bytes.
**Impact:** whether the stored object can execute depends entirely on how the hosted Storage origin serves it (stored content type + `X-Content-Type-Options: nosniff` + `Content-Disposition`), which this workspace cannot observe. A modern browser will not execute HTML body bytes served as `image/png` with `nosniff`; without it, this is stored XSS on the project's storage origin (a different origin from the app, which limits cookie theft but not reputation/phishing).
**Correction:** verify on the hosted preview that a public object returns the declared `image/*` type with `nosniff` before accepting the risk. Optionally validate magic bytes client-side for operator safety (not as a security control, since the client is untrusted).

### F-7 — Info — extension regex is case-insensitive and permits polyglot names

**Evidence:** `x.PNG` and `x.php.png` are ALLOWED; the file segment uses `~*` (`^[a-z0-9][a-z0-9._-]*\.(png|jpg|webp)$`).
**Impact:** none in practice — the app always writes lowercase hex keys from a fixed MIME map, and the served content type comes from the upload, not the name. It is a hardening gap: an analyst reading the policy would assume lowercase-only.
**Correction:** change `~*` to `~` for the file segment (keep `~*` for the UUID, which is harmless), if the stricter reading is intended.

### F-8 — Info (decision required) — public bucket makes draft assets URL-readable forever

**Evidence:** `storage.buckets.public = t`; no auth policy sits in front of `/object/public/`. Player listing is 0 rows, so this is leakage-only, not enumeration.
**Impact:** see §4. Acceptable for non-confidential case art; not acceptable if drafts must be confidential or leaks must be revocable.
**Correction:** record the decision in the security review; if confidentiality is required, move to a private bucket + signed URLs and update `imageUrl()` consumers.

### F-9 — Info — two writers outside the uploader

**Evidence:** `scripts/detective-pack-to-sql.mjs` emits `cover_image_path`/`image_path`/`portrait_path` from a content pack; `0033` fills empty covers on published cases.
**Impact:** the pack script requires direct DB credentials (developer tooling, not a runtime path). `0033` cannot clobber an uploaded cover — it is gated on `nullif(trim(cover_image_path),'') is null` and `status='PUBLISHED'`, and derives the path from that case's own published scene. No action needed; recorded so the "single writer" claim is not overstated.

### F-10 — Info (verification gap) — three hosted-only behaviours cannot be executed here

1. The local `storage.objects` stub has only `id, bucket_id, name` and **no unique `(bucket_id, name)` index**. Hosted Storage has one; therefore the 409-on-duplicate path is proven only against a mock (`race.audit.test.ts` A), not in SQL.
2. `file_size_limit` and `allowed_mime_types` are enforced by the Storage **service** before insert; a direct SQL insert bypasses them (which is why the SQL harness could insert at will). Real clients cannot issue direct SQL, so the config does apply — but it cannot be demonstrated locally.
3. No HTTP layer exists locally, so "public URL serves a draft asset with no auth" is established from configuration, not from a fetch.

**Correction:** run the hosted checklist in `PHASE_0_9_1_A_TEST_EVIDENCE.md` §5 on the staging project before publishing to production.

### Observation labels used in the evidence matrix
`O-1` (`x.PNG` allowed), `O-2` (`UPPERHEX.png` allowed) and `O-3` (`x.php.png` allowed) are the
case-insensitivity/polyglot observations folded into F-7; `X-1` is the pre-existing policy below.

### X-1 — Info (pre-existing, out of scope) — `story_files_staff` is an `ALL` policy
`using/with check (bucket_id in ('story-originals','story-pieces') and has_permission('story.manage'))`. It is why an admin could insert into `story-originals` in the harness. Both buckets are private; unrelated to 0041, but it means "staff can write exactly one bucket" is not true project-wide.

---

## 13. Adversarial checklist vs. result

| Required attack | Result |
| --- | --- |
| Player writing to another case folder | DENIED (RLS) |
| Content editor writing outside allowed paths | DENIED for stray/traversal/bad kind/bad extension; **ALLOWED across case folders** (F-2, by design) |
| Anonymous listing and deletion | 0 rows / 0 rows |
| Forged MIME types and file extensions | Declared svg/html/gif/octet-stream rejected client-side; `.svg`/`.html`/`.htm`/no-ext/double-ext names rejected by 0041; **content spoofing under a `.png` name accepted** (F-6) |
| SVG and HTML payloads | Names blocked; payloads accepted as bytes (F-6) |
| Traversal and malformed paths | 18/18 denied |
| Concurrent replacement and deletion | Orphan possible (F-4); no broken reference in any tested interleaving |
| Upload success then DB persistence failure | Object deleted, no orphan, `persist_failed` |
| DB update success then storage deletion failure | New reference kept, old object orphaned, `previousRemoved:false` |
| Same file reused by multiple records | Object retained while referenced (`inUse:true`, 0 storage calls) |
| Same file uploaded concurrently twice | One object, one duplicate, same key |
| Object paths forged to reach another case's files | Not possible via key construction; staff can write any case folder (F-2) and rename out of the namespace (F-1) |

---

## 14. Verdict and conditions

**PASS WITH ACCEPTED RISKS.**

Acceptance rationale: no anonymous or player principal can read, list, write, rename or delete anything in this bucket; the INSERT namespace survives every traversal/malformed/extension probe; the uploader's own failure ordering never leaves a row pointing at a missing object; and both structural findings (F-1, F-5) require `story.manage`, a permission that already implies full write access to this bucket's contents.

Conditions attached to this verdict:

1. **Correct the security review's claim.** `PHASE_0_9_1_SECURITY_REVIEW.md` should not state that the namespace is enforced unconditionally; it is enforced for INSERT only (F-1).
2. **Fix F-1 before any per-case authoring model** (one predicate in the UPDATE `with check`), and schedule F-5 (guarded delete RPC or integrity report + repair).
3. **Record the public-bucket decision** (F-8) and complete the hosted checklist in `PHASE_0_9_1_A_TEST_EVIDENCE.md` §5 — in particular the `nosniff`/content-type check (F-6) and one real duplicate-upload retry (F-10).
4. Do not treat this audit as evidence that a hosted Storage upload works end to end. It is evidence about policy semantics, uploader logic and local execution only.
