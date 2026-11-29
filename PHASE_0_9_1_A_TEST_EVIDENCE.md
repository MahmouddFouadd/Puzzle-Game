# Phase 0.9.1-A — Test Evidence

**Commit under audit:** `4db18e4e0166de5927ab96ad9a40d624f6f2ada2` (branch `phase-0.9.1/detective-asset-uploader`, working tree clean)
**Audit result:** 51/51 SQL assertions met, 15/15 adversarial client tests pass, product suites green.
**Verdict:** PASS WITH ACCEPTED RISKS (see `PHASE_0_9_1_A_ADVERSARIAL_AUDIT.md`)

This file records what was executed, with the commands and the observed output, and — just as importantly — what could **not** be executed here.

---

## 1. Environment

| component | value |
| --- | --- |
| PostgreSQL | 16.16 at `127.0.0.1:5433` (`PATH=.verify-tools/pg/bin`, `PGUSER=postgres`, `PGPASSWORD` unset/trust) |
| Node / npm | v24.22.1 / 11.19.1 |
| Vitest | 2.1.9 |
| Scratch databases | `audit091` (policy matrix), `audit_assets` (product asset suite), `audit_mig` (migration checks) |
| Migration set | all 41 files in `supabase/migrations`, applied in order onto `supabase/tests/stub_supabase_schemas.sql` |
| Storage double | `storage.objects(id, bucket_id, name)` only — **no** `metadata`, **no** unique `(bucket_id, name)` |
| Roles | `anon`, `authenticated` created by the stub; role switching via `set role` + `set_config('app.uid', …)` |

Fixtures created by the harness: `audit-admin@test.local` (ADMIN), `audit-player@test.local` (PLAYER), `audit-editor@test.local` (CONTENT_EDITOR), `audit-super@test.local` (SUPER_ADMIN); cases `1111…1111` and `2222…2222` so "another case's folder" is a real folder.

---

## 2. SQL policy matrix — 51 executed assertions

Command:

```sh
export PATH="$PWD/.verify-tools/pg/bin:$PATH" PGHOST=127.0.0.1 PGPORT=5433 PGUSER=postgres
sh audit/phase-0.9.1-a/run_audit.sh audit091
```

Tail of the run:

```
psql:…/adversarial_storage.sql:180: NOTICE:  AUDIT: all 51 executed expectations matched
################ 10. AUDIT PASSED ################
AUDIT_EXIT=0
```

The harness exits non-zero if any recorded expectation is unmet (`raise exception 'AUDIT FAILED: % expectations not met'`). Full matrix as printed:

| # | principal | operation | target | observed | finding |
| --- | --- | --- | --- | --- | --- |
| 1 | anon | insert | `cases/<A>/cover/<sha>.png` | DENIED | |
| 2 | anon | insert | `stray.png` | DENIED | |
| 3 | anon | insert | `story-originals/content/x.png` | DENIED | |
| 4 | anon | select (list) | bucket | 0 | |
| 5 | anon | delete all | bucket | 0 rows | |
| 6 | anon | rename | any | NO_ROWS | |
| 7 | admin | insert | `cases/<A>/cover/<h1>.png` | ALLOWED | |
| 8 | admin | insert | `cases/<B>/cover/<h2>.png` | ALLOWED | |
| 9 | admin | insert | `story-originals/content/<h>.png` | ALLOWED | X-1 (pre-existing `story_files_staff`) |
| 10 | admin | select (list) | bucket | 2 | |
| 11 | player | insert | `cases/<A>/cover/<p>.png` | DENIED | |
| 12 | player | insert | `cases/<B>/cover/<p>.png` | DENIED | |
| 13 | player | select (list) | bucket | 0 | |
| 14 | player | delete all | bucket | 0 rows | |
| 15 | player | rename admin object | `cases/<A>/cover/<h1>.png` | NO_ROWS | |
| 16 | editor | insert | `cases/A/cover/<sha>.png` | ALLOWED | |
| 17 | editor | insert | `cases/A/scene/<sha>.jpg` | ALLOWED | |
| 18 | editor | insert | `cases/A/evidence/<sha>.webp` | ALLOWED | |
| 19 | editor | insert | `cases/A/suspect/<sha>.png` | ALLOWED | |
| 20 | editor | insert | `cases/<B>/cover/<sha>.png` (another case) | ALLOWED | F-2 |
| 21 | editor | insert | `stray.png` | DENIED | |
| 22 | editor | insert | `…/cover/x.svg` | DENIED | |
| 23 | editor | insert | `…/cover/x.html` | DENIED | |
| 24 | editor | insert | `…/cover/x.htm` | DENIED | |
| 25 | editor | insert | `…/cover/x` (no ext) | DENIED | |
| 26 | editor | insert | `…/cover/../../x.png` | DENIED | |
| 27 | editor | insert | `…/cover/%2e%2e%2fx.png` | DENIED | |
| 28 | editor | insert | `…/cover/.png` | DENIED | |
| 29 | editor | insert | `…/cover/x.PNG` | ALLOWED | O-1 |
| 30 | editor | insert | `cases/not-a-uuid/cover/x.png` | DENIED | |
| 31 | editor | insert | `cases/A/avatar/x.png` | DENIED | |
| 32 | editor | insert | `CASES/A/cover/x.png` | DENIED | |
| 33 | editor | insert | `…/cover/x y.png` | DENIED | |
| 34 | editor | insert | `…/cover/x.png\n` | DENIED | |
| 35 | editor | insert | `…/cover/x.png?x=1` | DENIED | |
| 36 | editor | insert | `…/cover//x.png` | DENIED | |
| 37 | editor | insert | `…/cover/x.png/` | DENIED | |
| 38 | editor | insert | `…/cover/x.png.exe` | DENIED | |
| 39 | editor | insert | `story-originals/x.png` | DENIED | |
| 40 | editor | insert | `…/cover/UPPERHEX.png` | ALLOWED | O-2 |
| 41 | editor | insert | `…/cover/x.php.png` | ALLOWED | O-3 |
| 42 | editor | select (list) | bucket | 10 | F-3 |
| 43 | editor | rename | `cases/<A>/cover/<h1>.png` → `stray.png` | ALLOWED | **F-1** |
| 44 | editor | rename | `stray.png` → `stray.svg` | ALLOWED | **F-1** |
| 45 | editor | delete | `cases/<B>/cover/<h2>.png` | 1 rows | F-3 |
| 46 | editor | delete | `stray.svg` | 1 rows | |
| 47 | editor | select (list) after deletes | bucket | 8 | |
| 48 | admin | select (list) | bucket | 8 | |
| 49 | admin | delete all in bucket | bucket | 8 rows | |
| 50 | super | insert | `cases/<A>/cover/<s>.png` | ALLOWED | |
| 51 | super | delete all in bucket | bucket | 1 rows | |

Effective permission summary derived from the above (three real classes):

| principal | SELECT | INSERT | UPDATE | DELETE |
| --- | --- | --- | --- | --- |
| anon | 0 rows | denied | no rows | 0 rows |
| authenticated, no `story.manage` | 0 rows | denied | no rows | 0 rows |
| `story.manage` (editor / admin / super admin) | all rows in bucket | namespace only | **any row, any target name** | any row |

### 2.1 Policy inventory (printed by the harness)

```
detective_case_assets_admin_read   | SELECT | authenticated | bucket AND story.manage
detective_case_assets_admin_upload | INSERT | authenticated | bucket AND story.manage AND 4 segments AND 'cases'
                                     AND uuid(seg2) AND seg3 in (cover,scene,evidence,suspect)
                                     AND seg4 ~ ^[a-z0-9][a-z0-9._-]*\.(png|jpg|webp)$ AND seg4 !~ '\.\.'
detective_case_assets_admin_update | UPDATE | authenticated | bucket AND story.manage / same
detective_case_assets_admin_delete | DELETE | authenticated | bucket AND story.manage
story_files_staff                  | ALL    | authenticated | bucket in (story-originals, story-pieces) AND story.manage   [pre-existing 0003]
```

```
detective-case-assets | public=t | 5242880 | image/jpeg,image/png,image/webp
story-originals       | public=f |           |
story-pieces          | public=f |           |
```

### 2.2 F-5 proof (dangling reference created by a policy-compliant delete)

Executed in `audit091` after the matrix:

```
objects before delete: 1
delete as content editor (policy: bucket + story.manage): succeeded
objects after delete:  0
cover_image_path still set:
https://x.supabase.co/storage/v1/object/public/detective-case-assets/cases/11111111-1111-4111-8111-111111111111/cover/9999….png
```

No trigger, FK or policy prevents deleting an object a row still references.

---

## 3. Client / uploader adversarial tests — 15/15

Command:

```sh
npx vitest run audit/phase-0.9.1-a/race.audit.test.ts
```

Observed:

```
✓ audit/phase-0.9.1-a/race.audit.test.ts (15 tests) 19ms
Test Files  1 passed (1)
     Tests  15 passed (15)
```

Tests run the **real** `src/detective/assets.ts`; only `../lib/supabase` is mocked. The storage double enforces the hosted unique-key behaviour (re-uploading an existing key returns a 409-shaped error), and `VITE_SUPABASE_URL` is stubbed so URL→key parsing behaves as in production.

| group | assertion | result |
| --- | --- | --- |
| A1 | same bytes uploaded concurrently twice → identical path, 2 upload attempts, 1 object, exactly one `duplicate:true` | pass |
| A2 | different bytes, same filename → different keys, 2 objects | pass |
| B1 | remove while 1 scene + 1 evidence still reference → `{removed:false,inUse:true}`, **0** storage calls | pass |
| B2 | remove with 0 references → `{removed:true,inUse:false}`, object gone | pass |
| C | upload ok, persist throws → `persist_failed`, compensating delete, storage empty | pass |
| D | persist ok, storage delete throws → new reference kept, `previousRemoved:false`, old object retained | pass |
| E1 | remove persists after replace → row `null`, replacement orphaned, old object gone, **row never points at a deleted object** | pass |
| E2 | replace persists last → valid row, old key gone | pass |
| E3 | two concurrent replaces → one row, old key gone, row's object present | pass |
| F1 | HTML / SVG / PHP payloads declared `image/png` pass the client gate (metadata-only) | pass (documents F-6) |
| F2 | declared `image/svg+xml`, `text/html`, `application/xhtml+xml`, `application/octet-stream`, `image/gif`, `''` all rejected | pass |
| F3 | HTML bytes named `x.html` declared `image/png` stored under a `.png` key | pass (documents F-6) |
| G1 | delete another case's key → `cross_case_path`; external URL → `invalid_reference`; 0 storage calls | pass |
| G2 | clearing `/brand-assets/cover.png` → `{removed:false,inUse:false}`, no storage call | pass |
| H | operator error copy distinguishes `cross_case_path`, `reference_in_use` (AR), `upload_failed`, network failure | pass |

### 3.1 Harness defects found and corrected during the audit

Recorded because an audit harness that silently measures the wrong thing is worse than none:

1. `audit_visible()` was declared `STABLE` and called inside the same `INSERT … VALUES` list as other helpers, so it observed the snapshot from **before** the statement and reported stale row counts (2 instead of 10). Made `VOLATILE`; counts then matched reality.
2. `VITE_SUPABASE_URL` was not stubbed in the race tests, so `assetObjectPath()` returned `null` for URL-form references and cleanup silently did nothing (two interleaving tests passed for the wrong reason). Added `vi.stubEnv`/`vi.unstubAllEnvs`.
3. Two expectations were wrong, not the code: `x.PNG` and `UPPERHEX.png` are allowed because the file-segment regex uses `~*` (documented as O-1/O-2), and inserting into `story-originals` is allowed by the pre-existing `story_files_staff` policy (X-1).

---

## 4. Product suites re-run on the audited commit

| command | result |
| --- | --- |
| `npx vitest run src` | 23 files / 203 tests pass |
| `npx vitest run` (whole repo, includes `supabase/functions/content-studio-generate/request-limits.test.ts`) | 24 files / 208 tests pass |
| `sh supabase/tests/run_asset_checks.sh audit_assets` | exit 0 — **17** `ok` assertions, **0** `not ok` |
| `sh supabase/tests/run_migration_checks.sh audit_mig` | exit 0 — 9/9, ends `##### migration privilege checks passed` |

Static checks performed for the audit (not a full CI rerun): `git show --stat 4db18e4` (15 files, 1659 insertions, no `0036`), `ls supabase/migrations` (0041 last, 0036 untouched), `grep -rniE "service_role|serviceRole|SERVICE_KEY" src` (only a test asserting absence), `grep` for every writer of the four reference columns.

---

## 5. Not verified here — BLOCKED, with the exact hosted checklist

The following cannot be executed in this workspace (no hosted Supabase project, no credentials, no browser session, no HTTP layer for the local `storage` stub). They are **not** claimed as passing.

1. **Real upload against a hosted project.** No project/anon key/session available.
2. **Public-URL exposure of a draft asset** (§4 of the audit) — established from `storage.buckets.public = t`, not from a fetch.
3. **`nosniff` / served content type** on the public object path (F-6). Needed to decide whether the content-spoofing residue is exploitable.
4. **Bucket-level `file_size_limit` and `allowed_mime_types` enforcement** (F-10). These live in the Storage service; a direct SQL insert bypasses them by design.
5. **Duplicate-upload 409 against real Storage** (F-10). The stub has no unique `(bucket_id, name)`; mocked only.
6. **Storage *list* API** response for a player/anon (`POST /object/list/…`), as opposed to `SELECT count(*) = 0` on the table.
7. **Signed-in Studio walkthrough** (AR/EN, RTL, replace/remove/progress) and **screenshots** — no browser session or credentials.
8. **Android APK build** — no JDK/SDK here.

Hosted checklist (run once on staging, with two accounts — one `story.manage`, one plain player):

- [ ] As staff: upload a cover, a scene image, an evidence close-up; confirm the object key is `cases/<case>/<kind>/<sha256>.<ext>` and the public URL renders in the editor.
- [ ] Re-upload the identical file; confirm the UI reports success without a second object (409 path).
- [ ] `curl -I` the public URL: expect `content-type: image/png` (or the declared type) and `x-content-type-options: nosniff`. Record both headers (F-6).
- [ ] Upload a 6 MiB PNG; expect a storage-side size rejection, and confirm the client pre-check message (F-10).
- [ ] Upload a file declared `image/svg+xml`; expect rejection from the bucket whitelist (F-10).
- [ ] As the plain player: `POST /storage/v1/object/list/detective-case-assets` with the player JWT; expect an empty/denied result.
- [ ] As the player: attempt `POST /storage/v1/object/detective-case-assets/cases/<case>/cover/<name>.png`; expect 403 (new `Insert` → RLS denial).
- [ ] As staff: rename an object in the dashboard to `stray.png`; confirm it succeeds today (F-1 evidence on the real service), then confirm the same after the F-1 fix.
- [ ] Delete a referenced object from the dashboard; confirm the case now shows a broken image (F-5 evidence).
- [ ] Two tabs on one scene: start Replace in tab A, hit Remove in tab B; observe the field ends empty and an unreferenced object remains (F-4).

---

## 6. Reproduction summary

```sh
cd /workspace/chats/50be8ecb6bc3e7594d3c381b
export PATH="$PWD/.verify-tools/pg/bin:$PATH" PGHOST=127.0.0.1 PGPORT=5433 PGUSER=postgres

sh audit/phase-0.9.1-a/run_audit.sh audit091                    # 51/51, exit 0
npx vitest run audit/phase-0.9.1-a/race.audit.test.ts           # 15/15
npx vitest run                                                  # 24 files / 208 tests
sh supabase/tests/run_asset_checks.sh audit_assets              # 17 ok / 0 not ok
sh supabase/tests/run_migration_checks.sh audit_mig             # 9/9
```

`audit/phase-0.9.1-a/` (harness), `PHASE_0_9_1_A_ADVERSARIAL_AUDIT.md` and this file are **untracked audit artifacts**; nothing was committed and no branch was modified.
