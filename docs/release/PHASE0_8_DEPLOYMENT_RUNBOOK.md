# Deployment Runbook — Web + Database + APK

**Introduced:** Phase 0.8 (2026-11-29). Supersedes no prior document — the repo previously had none for Cloudflare Pages rollback; `docs/PRODUCTION_DEPLOYMENT_CHECKLIST.md` remains a historical NO-GO record.
**Applies to:** Cloudflare Pages project `puzzle-game`, Supabase production, Android APKs.
**Audit basis:** `PHASE_0_8_PRODUCTION_READINESS_REPORT.md` (conditions C1–C7).

> **Read first:** pushing to `main` **is** the production deploy (`.github/workflows/cloudflare-pages-production.yml`, `on: push: branches: [main]`). There is no separate "deploy" button. Merging unreviewed code during a release window ships it.

---

## 0. Hard rules

1. **Database before web.** The client at this revision sends answer shapes that the pre-`0036` grader marks wrong. Never deploy the web without Package B applied.
2. **Never run `supabase db push`.** Repo migration versions (`0001…0040`) do not match production history versions (`2026…`), so the CLI treats all 40 files as unapplied and replays them. `0001` has 27 non-idempotent `create table` statements. Apply SQL manually via psql or the SQL editor.
3. **One operator.** No parallel merges to `main` during the window.
4. **Capture before you change.** Every rollback artifact is captured *before* its migration runs.
5. **No secrets in this document, in commits, or in logs.** Refer to secrets by name only.

---

## 1. Preflight

```bash
git fetch --all --prune
git rev-parse HEAD                       # must equal the approved SHA
git status --porcelain                   # must be empty
sha256sum -c backup/<release>/SHA256SUMS
git bundle verify backup/<release>/all-refs.bundle
```

Take a **fresh** backup after the last code change:

```bash
mkdir -p backup/<release> && cd backup/<release>
git bundle create all-refs.bundle --all
tar -czf workspace-source.tar.gz -C ../.. --exclude=node_modules --exclude=dist --exclude=.verify-tools .
sha256sum all-refs.bundle workspace-source.tar.gz > SHA256SUMS
```

Local dry run (all must pass):

```bash
sh supabase/tests/run_all.sh        # exit 0
sh supabase/tests/run_detective.sh  # exit 0
bash .verify-tools/audit.sh         # AUDIT_STATUS=0
npx vitest run                      # 148/148
npx tsc --noEmit
npm run build                       # dist/ with _headers + _redirects
```

In Supabase: confirm **PITR/Backup** is enabled and note the recovery point. Without it, stop.

---

## 2. Capture rollback artifacts

```sql
-- function bodies
\df+ public.join_room
\df+ public.apply_score
\df+ public.submit_detective_answer
\df+ public.detective_lock_session
-- submissions constraint (absent before 0037)
\d public.detective_submissions
-- TRUNCATE grants before 0039
select c.relname, r.rolname
from pg_class c
join pg_namespace n on n.oid = c.relnamespace
join information_schema.role_table_grants g on g.table_name = c.relname
join pg_roles r on r.rolname = g.grantee
where n.nspname = 'public' and g.privilege_type = 'TRUNCATE'
order by 1,2;
```

In the dashboard/Storage API: export the `detective-cases` bucket's `public` flag and its `storage.objects` policies, plus the current list of objects.

Store the output outside the repo, in the release folder, unencrypted-secret-free.

---

## 3. Package A — `0040_room_member_rejoin_fix.sql`

```bash
psql "$SUPABASE_DB_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/0040_room_member_rejoin_fix.sql
```

Verify:

```sql
select pg_get_function_identity_arguments(p.oid) as args, pg_get_userbyid(p.proowner) as owner, p.prosecdef
from pg_proc p join pg_namespace n on n.oid = p.pronamespace
where n.nspname='public' and p.proname='join_room';
```

* signature, owner and `SECURITY DEFINER` must be **unchanged** from `0032`;
* re-join by an existing member must succeed and leave `joined_at` untouched;
* PostgREST: `NOTIFY pgrst, 'reload schema';`

**Rollback:** re-apply the captured `0032` body. Instant, no data impact.

---

## 4. Package B — `0035 → 0036 → 0037 → 0038 → 0039`

Apply **in this order, one at a time, verifying between each**. `0036` must precede `0037` (the `23505` → `{duplicate:true}` mapping lives in `0036`).

```bash
for f in 0035_detective_public_case_assets 0036_detective_scoring_integrity \
         0037_detective_submissions_unique 0038_apply_score_authorization \
         0039_revoke_truncate_public; do
  echo "== $f"
  psql "$SUPABASE_DB_URL" -v ON_ERROR_STOP=1 -f "supabase/migrations/$f.sql"
done
```

| After | Verify |
| --- | --- |
| `0035` | bucket `detective-cases` is `public`; a published asset is readable by anon; a hidden one is not |
| `0036` | sign in as a player and submit one `MULTIPLE_SELECT` and one `EVENT_ORDERING` answer — both must grade **correct** |
| `0037` | duplicate insert returns `{duplicate:true}`; constraint exists on `(session_id, question_id, submitted_by)` |
| `0038` | `select has_function_privilege('authenticated','public.apply_score(uuid,text,integer)','EXECUTE')` → **false**; a player scoring action still works through the SECURITY DEFINER path |
| `0039` | the TRUNCATE grant query from §2 now returns no `anon`/`authenticated` rows for non-Detective tables |

Then `NOTIFY pgrst, 'reload schema';`

**Idempotency warning:** `0035`, `0036`, `0038`, `0039` re-apply cleanly; **`0037` does not** (constraint already exists). If `0037` fails on a *first* run, stop and inspect — do not add `IF NOT EXISTS`.

### Database rollback

| Migration | Rollback | Caveat |
| --- | --- | --- |
| `0039` | re-grant TRUNCATE | restores the hole; only if it broke something |
| `0038` | restore captured body | **do not** re-grant `EXECUTE` |
| `0037` | `alter table public.detective_submissions drop constraint <name>;` | safe |
| `0036` | restore captured `submit_detective_answer` / `detective_lock_session` bodies | web must be rolled back first |
| `0035` | restore captured storage flags/policies | **never** drop the bucket (cascades to objects) |

---

## 5. Web deploy

Only after §3–§4 are verified.

```bash
git push origin main          # this triggers the production workflow
```

The workflow runs `npm ci` → `npm test` → `npm run build` → `pages deploy dist --project-name=puzzle-game --branch=main`. Failures before the deploy step leave the live site untouched. `concurrency` serialises runs and never cancels an in-progress deploy.

**Before pushing, write down the currently live deployment ID** (Cloudflare dashboard → Pages → `puzzle-game` → Deployments). It is the rollback target.

### Post-deploy verification

```bash
curl -sI https://<production-host>/ | head -20              # 200, text/html, CSP
curl -sI https://<production-host>/detective/probe | head -5 # 200 (SPA fallback, not 404)
```

Then in a browser: no CSP violations in console; admin login works; a non-admin cannot reach `/admin`.

### Web rollback (previously undocumented)

1. Cloudflare dashboard → **Workers & Pages → `puzzle-game` → Deployments**.
2. Locate the deployment ID recorded before the push (§5).
3. Open its `⋯` menu → **Rollback** (older dashboards: *Promote to production*).
4. Confirm the production URL serves the previous build (`curl` the host; check the asset hashes changed).
5. Serving switches in under a minute. Database changes are **not** rolled back by this step — use §4's rollback table if the database must also be reverted.

Fallback if the dashboard is unavailable: re-deploy the previous commit's `dist/` from its backup with `wrangler pages deploy dist --project-name=puzzle-game --branch=main` using an operator token supplied at the time (never committed).

---

## 6. Android

### Debug (automatic, safe)

`android-apk.yml` runs on every push to `main` and uploads `friends-zone-debug-apks` with `Friends-Zone-Admin-debug.apk` and `Friends-Zone-User-debug.apk`. It **publishes nothing**. Download the artifact and install on a device for S17–S19.

### Release (separate approval)

Only via `workflow_dispatch` on `main` with `confirm_release = "BUILD RELEASE APKS"`. Requires `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD` (names only). The job validates the keystore with `keytool` before building and uploads `story-puzzle-release-apks` (30-day retention). It never uploads to a store.

**Before dispatching, bump `versionCode`** in `android/app/build.gradle` (currently `1`). Without a bump the new APK cannot supersede an installed one. This is a code change and therefore a new SHA — plan it *before* the release window, not during it.

**APK rollback:** withdraw the artifact link. Installed APKs keep working; the web is unaffected. The APK bundles its own `dist/`, so it will not pick up a web rollback — test S19 after any web change.

---

## 7. Abort criteria

Stop and roll back if any of these occur:

* any migration exits non-zero;
* `join_room` re-join fails, or `joined_at` changes;
* a hybrid question type is graded wrong;
* PostgREST returns 5xx for a supported RPC;
* CSP violations or blank page after deploy;
* admin pages reachable by a non-admin.

---

## 8. Post-release record

Append to the release folder: the deployed SHA, the workflow run ID, the previous deployment ID used for rollback, every migration executed with its SHA-256, the operator name, and any manual test (S1–S20) that was skipped with the reason.
