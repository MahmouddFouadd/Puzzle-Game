# Staging Environment — Setup Guide

**Status: PREPARED, NOT CREATED.** No staging Supabase project, Pages branch, or secret exists today. Nothing in this document has been executed. Every step below is a manual action for a human with the relevant account access.

**Never** copy a production credential into staging. **Never** use a production `service_role` key in any client. **Never** run `supabase db push`.

---

## 0. Non-negotiables

| Rule | Why |
| --- | --- |
| Staging is a **separate Supabase project** | Sharing a project means RLS, Auth, Storage and Realtime experiments hit real users' data. |
| Staging gets its **own** anon key and URL | A staging build carrying production credentials would read and write production. |
| No `service_role` key in the client, ever | It bypasses RLS. It lives only in Edge Function secrets. |
| Migrations applied **manually, in order** | `supabase db push` replays all 40 files (repo versions `0001…0040` do not match the timestamp versions recorded in production/staging history) and aborts mid-way. |
| `main` is not used to trial schema | A push to `main` is a production deploy. |

---

## 1. Resources to create

| Resource | Suggested name | Notes |
| --- | --- | --- |
| Supabase project | `puzzle-game-staging` | Region close to the operator. Free tier is acceptable for smoke tests; **PITR is a paid feature** — note which tier you pick. |
| Database | (inside the project) | Empty project: no migrations applied yet. |
| Storage buckets | `story-originals`, `story-pieces`, `detective-case-assets` | `detective-case-assets` is created by migration `0035` **public**; the first two are private and referenced by `src/content/api.ts` and `src/storage/imageUrl.ts`. |
| Cloudflare Pages branch | `staging` on project `puzzle-game` | Served as `staging.puzzle-game.pages.dev`. Preview deploy only — do **not** promote to production. |
| Edge Function | `content-studio-generate` | Optional for smoke tests; needs `OPENAI_API_KEY` as a **project secret** if used. |
| Android build | `staging` flavor/config or a debug build pointed at staging | See §8. |

Record in your password manager (never in the repo): project ref, anon key, database URL, service-role key.

---

## 2. Safe setup sequence

1. **Create the Supabase project.** Wait for provisioning.
2. **Capture the connection details** — Project Settings → API (URL, `anon` key) and → Database (direct connection string, used only from your machine).
3. **Create buckets** (Storage → New bucket):
   * `story-originals` — private, 10 MB limit, `image/jpeg,png,webp`.
   * `story-pieces` — private, 5 MB, `image/png`.
   * `detective-case-assets` — **leave it to migration `0035`**; creating it by hand risks a wrong `public` flag. `0035` uses `on conflict (id) do update`, so a pre-existing bucket is corrected, but the policies are what matter.
4. **Apply migrations** (§5). Do not start the app before this finishes.
5. **Configure Auth** (§4).
6. **Create test users** (§7).
7. **Add the three staging secrets** (§6).
8. **Deploy the staging branch** (§6) and run `PHASE_0_9_STAGING_SMOKE_TEST.md`.
9. **Validate isolation** (§9) before inviting anyone else.

---

## 3. Environment variables

### Build-time (browser bundle — public by definition)

| Name | Source | Where it goes |
| --- | --- | --- |
| `VITE_SUPABASE_URL` | staging project URL | local `.env.staging`, and the GitHub secret **`STAGING_VITE_SUPABASE_URL`** for the workflow |
| `VITE_SUPABASE_ANON_KEY` | staging anon key | local `.env.staging`, GitHub secret **`STAGING_VITE_SUPABASE_ANON_KEY`** |

The staging workflow maps `STAGING_*` onto `VITE_*` at build time, so the two names never collide with production's.

### Server-only (never in the client)

| Name | Where |
| --- | --- |
| `SUPABASE_SERVICE_ROLE_KEY` | Edge Function secrets only |
| `OPENAI_API_KEY` | Edge Function secrets only, if the content studio is exercised |

### CI

| Name | Purpose |
| --- | --- |
| `CLOUDFLARE_API_TOKEN` | already used by production; the staging workflow reuses it (Pages edit scope on `puzzle-game`) |

Add **no** production Supabase value to the staging environment. A whole-disk search of the repo must never find a staging anon key with production privileges, or vice versa.

---

## 4. Auth configuration

In the staging project → Authentication → URL Configuration:

| Field | Value |
| --- | --- |
| Site URL | `https://staging.puzzle-game.pages.dev` |
| Additional redirect URLs | `https://staging.puzzle-game.pages.dev/**`, `http://localhost:5173/**` (local dev only) |

* Email sign-ups: keep confirmations **on** for staging to exercise the real flow.
* Providers: enable only what the app uses. Google/OAuth (if configured in production) needs its **own** staging client with the staging redirect URI.
* Password policy: mirror production, so a failure is a product bug, not a policy difference.

---

## 5. Migration procedure (manual, ordered)

Apply from a machine with `psql`, against the **staging** connection string only:

```bash
export STAGING_DB_URL='postgresql://...'   # never commit this
for f in supabase/migrations/*.sql; do
  echo "== $f"
  psql "$STAGING_DB_URL" -v ON_ERROR_STOP=1 -f "$f" || break
done
```

Order matters: `0036` before `0037`; `0035` needs `storage` + `has_permission`; `0040` is independent.

**Expect and handle:**

* `0037` is intentionally **not** idempotent (`ADD CONSTRAINT`). Re-running it fails; that is correct behaviour, not a bug.
* `0035`, `0036`, `0038`, `0039`, `0040` re-apply cleanly.
* `NOTIFY pgrst, 'reload schema';` after the last file so PostgREST picks up the new functions.

**Do not** put these files into `supabase/migrations` with new versions to satisfy the CLI. The repo numbering is the artefact of record.

**Record** the SHA-256 of each applied file in the release folder, plus the staging project ref and the apply timestamp.

### Rollback (staging)

| Migration | Rollback |
| --- | --- |
| `0040` | re-apply the `0032` `join_room` body |
| `0039` | re-grant TRUNCATE (staging only — never on production) |
| `0038` | restore the captured `apply_score` body; do **not** re-grant `EXECUTE` |
| `0037` | `alter table public.detective_submissions drop constraint detective_submissions_session_question_user_key;` |
| `0036` | restore the captured `submit_detective_answer` / `detective_lock_session` bodies |
| `0035` | restore the captured bucket flags and policies; **never** drop the bucket (cascades to objects) |

A full reset is cheap in staging: delete the project and start over. That makes staging the right place to rehearse a rollback you would not dare rehearse in production.

---

## 6. Cloudflare Pages staging deploy

Workflow: `.github/workflows/cloudflare-pages-staging.yml`

* Trigger: **manual only** (`workflow_dispatch`) with the input `confirm_staging` = `PUBLISH STAGING`.
* Guard: the job is **skipped on `refs/heads/main`** — a staging deploy can never be a production deploy.
* Command: `pages deploy dist --project-name=puzzle-game --branch=staging`.
* Environment: `staging` (add required reviewers in the repository settings if you want a second pair of eyes).
* Secrets: `STAGING_VITE_SUPABASE_URL`, `STAGING_VITE_SUPABASE_ANON_KEY`, `CLOUDFLARE_API_TOKEN`.

First run: add the three repository secrets, dispatch the workflow from a non-`main` branch, then confirm `https://staging.puzzle-game.pages.dev` loads and its bundle contains the **staging** project URL (`grep -o 'https://[a-z0-9]*\.supabase\.co' dist/assets/*.js`).

---

## 7. Test users

Create in staging → Authentication → Users (or let them sign up, which also tests the real path):

| Role | Purpose |
| --- | --- |
| `super@staging.test` | SUPER_ADMIN — everything |
| `admin@staging.test` | ADMIN — no `user.manage`; verifies RBAC boundaries |
| `editor@staging.test` | CONTENT_EDITOR — `story.manage` only |
| `player1@staging.test`, `player2@staging.test` | plain players, same room/team |
| `outsider@staging.test` | never joins the room — proves isolation |

Assign roles through the app (`admin_set_user_role`) or the SQL editor. Use `@staging.test` addresses so a staging user can never be mistaken for a real one.

---

## 8. Android staging build

The APK bundles `dist/` at build time (`capacitor.config.ts` has `webDir: 'dist'` and **no** `server.url`), so a staging APK is a frozen staging snapshot.

```bash
VITE_SUPABASE_URL=<staging url> VITE_SUPABASE_ANON_KEY=<staging anon key> npm run build
npx cap sync android
cd android && ./gradlew :app:assembleDebug      # debug only; no signing secret needed
```

* The debug APK keeps `applicationId com.storypuzzle.app` (+ `.admin`), which **collides with a production install** on the same device. Uninstall the production app first, or add a `staging` flavor with an `.staging` suffix — a product decision, not a workaround to invent during a release.
* Never point a staging build at the production project, and never ship a staging APK to users.

---

## 9. Proving staging cannot reach production

Run all four before trusting the environment:

1. **Bundle check** — `grep -o 'https://[a-z0-9]*\.supabase\.co' dist/assets/*.js` returns only the staging ref. No match for the production ref.
2. **Data check** — sign in as `player1@staging.test`; the story/room list is empty or contains only staging fixtures. Any real content visible means the URL is wrong.
3. **Write check** — create a room in staging, then confirm the room does **not** appear in production (and vice versa).
4. **Credential check** — `git log -p -- .env*` never exists (no env file is tracked); the GitHub secret names for staging are prefixed `STAGING_`; the production workflow is untouched and still the only job that deploys `--branch=main`.

If any check fails, stop and delete the staging project rather than debug it with real data nearby.

---

## 10. RLS and Realtime validation

**RLS** — on staging, with a plain player JWT:

```sql
-- must return 0 rows for a player who is not a member
select * from rooms where id = '<some other room>';
-- detective answer keys must never be reachable
select answer_key from detective_questions limit 1;   -- expect: permission denied or 0 rows
```

Then re-run the two local guarantees against real Supabase: `run_migration_checks.sh` cannot run remotely, so check by hand that `anon`/`authenticated` hold **no** TRUNCATE (Query: `select grantee, count(*) from information_schema.role_table_grants where privilege_type='TRUNCATE' and table_schema='public' group by 1`) and that RLS is enabled on every public table.

**Realtime** — staging → Database → Replication: `realtime.messages` must be enabled with the RLS policies from `0028`/`0030`. Test: two browsers join the same Detective session; a discovery by one appears for the other without refresh. A member of a *different* session must receive nothing (topic policy).

---

## 11. What "staging ready" means

* [ ] Project created, migrations applied in order, SHA-256 recorded
* [ ] Buckets present; `detective-case-assets` public; no public read on the private buckets
* [ ] Auth Site URL + redirect URLs correct; test users created with all five roles
* [ ] Three secrets stored; staging workflow dispatched successfully once
* [ ] Bundle references only the staging project
* [ ] `PHASE_0_9_STAGING_SMOKE_TEST.md` executed and signed
* [ ] Production untouched and still the only `--branch=main` deploy
