# Phase 0.9.1 — Test Evidence

Everything below was executed on this branch in this workspace. Nothing is claimed that was not run;
unavailable checks are listed as **BLOCKED** in §6.

Environment: Node v24.22.1, npm 11.19.1, PostgreSQL 16.16 on `127.0.0.1:5433` (local scratch
databases only — no hosted Supabase project, no `supabase db push`), Vite 5 / Vitest 2.

## 1. Summary

| Check | Command | Result |
|---|---|---|
| Unit/component tests (all) | `npx vitest run` | **PASS** — 24 files, 208 tests |
| New tests only | `npx vitest run src/detective/assets.test.ts src/detective/CaseImageField.test.tsx` | **PASS** — 30 tests (25 + 5) |
| TypeScript | `npx tsc --noEmit` | **PASS** — exit 0, no diagnostics |
| Production build | `npx vite build` | **PASS** — exit 0, `built in 8.59s` |
| Route manifest check | `npx vite preview --port 4173` + `npm run check:routes` | **PASS** — every route in `manus-routes.json` returned 200 |
| General SQL suites | `sh supabase/tests/run_all.sh t` | **PASS** — exit 0, 134 assertions, 31 expected denials |
| Detective SQL suites | `sh supabase/tests/run_detective.sh t` | **PASS** — exit 0, 39 assertions |
| Migration privilege posture | `sh supabase/tests/run_migration_checks.sh mig` | **PASS** — exit 0, 9/9 (86 tables, no client TRUNCATE, bucket public) |
| **New** Storage policy suite | `sh supabase/tests/run_asset_checks.sh assets` | **PASS** — exit 0, 17 assertions with RLS enforced |
| Workflow file still parses | structural check of `.github/workflows/sql-tests.yml` | **PASS** — no tabs/trailing spaces; 11 steps |

The 30 new tests bring the suite from 178 to 208 passing tests; no existing test was modified, skipped
or weakened.

## 2. New JavaScript tests — `src/detective/assets.test.ts` (25)

| Requirement | Test |
|---|---|
| Valid image upload | `uploads once, reports stages in order and returns the public URL` |
| Invalid file type | `rejects SVG, other types…`, `does not upload an invalid file at all` |
| Oversized file | `rejects SVG, other types, empty files and anything over the bucket limit` (5 MiB accepted, 6 MiB refused) |
| Unauthorised upload | SQL suite §5/§6 (player + anonymous refusals) |
| Cross-case access denial | `accepts only this case's own namespace`, `refuses a key that belongs to another case` |
| Image replacement | `saves the new reference, then removes the previous object` |
| Image deletion | `clears the row first and then deletes the object` |
| Failed upload and retry | `surfaces a real storage failure as upload_failed`, `uploads a compensating delete when the database write fails` |
| Duplicate retry behaviour | `treats "already exists" as a successful duplicate retry`, `builds a case-scoped, content-addressed key…` (same bytes → same key) |
| Broken / missing reference | `leaves an image from another case, or a manual URL, alone`, `clears a manual or missing reference without touching storage`, `refuses a key that belongs to another case` |
| Path traversal / unsafe names | `never trusts a hostile file name`, `extracts the key from a public URL of this bucket only` |
| Shared object safety | `keeps an object that another row still points at`, `reports a query failure instead of assuming the object is unreferenced`, `never deletes when the row could not be cleared` |
| Bucket contract alignment | `matches the limits and kinds that migrations 0035/0041 enforce` (5 242 880 B, four kinds) |
| Arabic/English errors | `is bilingual for known codes`, `recognises network failures and falls back for anything else` |

## 3. New component tests — `src/detective/CaseImageField.test.tsx` (5)

* `shows a bilingual empty state with an upload action` — English and Arabic copy, no remove button, no
  progress bar at rest.
* `renders the preview and offers replace and remove once an image is set` — `<img src>` plus
  Replace/Remove and the "Uploaded" badge.
* `marks a required field and restricts the file picker to the bucket MIME types` — `label *`,
  `accept="image/png,image/jpeg,image/webp"`, `type="file"`.
* `disables every control while the field is locked` — both buttons carry `disabled`.
* `never renders a credential or a builder-only key` — no `service_role`, `sbp_`, `anon_key` in output.

## 4. New SQL suite — `supabase/tests/detective_asset_policies.sql` (17 assertions)

Run on its own scratch database after every migration, with Supabase's default `storage.objects` grants
and real role switching (`set role authenticated` / `set role anon`), so RLS is enforced rather than
inspected:

```
ok bucket: public, 5 MiB, jpeg/png/webp only
ok four case-asset policies exist and every one is authenticated-only (never anon/PUBLIC)
ok upload policy requires story.manage and a cases/<case-uuid>/<kind>/<file> key
ok read policy requires story.manage
ok delete policy is unchanged from 0035 (story.manage, any key in the bucket)
ok admin upload in the case namespace is allowed
ok a key outside the case namespace is denied
ok a traversal key is denied
ok a non-image extension is denied
ok an unknown asset kind is denied
ok the 0041 SELECT policy lets the studio list its own case assets
ok a signed-in player cannot upload case assets
ok a player can neither delete nor list case assets
ok anonymous upload is denied
ok anonymous delete and list are denied
ok the uploaded case asset survived every non-admin session
ok administrator replace and delete still work
##### detective asset policy checks passed
```

The suite is wired into CI as its own step (`sh supabase/tests/run_asset_checks.sh ci_assets`) in
`.github/workflows/sql-tests.yml`, together with log auditing: the run must print the `passed` marker,
contribute at least 15 `ok` assertions, print no `FAIL`, contain no skipped check, and report
`asset_policies_exit=0`.

## 5. Manual steps that still need a hosted environment

1. `supabase migration up` / reviewed apply of `0041` on staging (never `db push`).
2. Sign in as a `story.manage` administrator → `/admin/detective/<case>` → upload a cover, a scene image
   and a clue close-up; confirm the preview, the success message and that the uploaded URL renders on
   `/detective` (catalog), the case page and the session.
3. Sign in as a player → confirm the Studio route is refused and that a direct Storage upload with the
   player's JWT returns 403 (`new row violates row-level security policy`).
4. Replace a scene image on a published case and confirm the hotspots are still in the same place
   (they are stored as image percentages).

## 6. BLOCKED (not run, not claimed)

| Check | Why |
|---|---|
| Real upload to hosted Supabase Storage | No Supabase project / credentials in this workspace; the local suite proves the policy and object-key contract, not live network behaviour. |
| Browser UI walkthrough (signed in, drag/select a file) | No signed-in session, no hosted project behind the dev server. |
| Screenshots from the real app | Follows from the above; none were fabricated. |
| Applying `0041` to staging or production | Requires a provisioned environment and release approval; `supabase db push` is forbidden. |
| Android APK build | No JDK/Android SDK in this workspace; out of scope. |
| Visual confirmation that existing Detective Mode screens render the uploaded images | Needs the manual walkthrough in §5; the rendering helper (`imageUrl`) is unchanged and returns absolute URLs as-is. |
| CI run of the modified `sql-tests.yml` | Can only be observed after the branch is pushed (`push:` trigger). The job is audited by the workflow itself; see the handoff note in the final report. |
