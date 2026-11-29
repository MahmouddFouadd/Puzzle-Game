# Phase 0.8 — Production Release Readiness Audit

**Repository:** `MahmouddFouadd/Puzzle-Game`
**Audited commit:** `b53e17470c6643b9563d15bd2485edca2e4806a9` (local `main`, tree `64cd8bfa…`)
**Remote `origin/main`:** `7f1e472db2d70c8d48f0394593617f35592dfb95` (unchanged — matches the Phase 0.7 baseline)
**Date:** 2026-11-29
**Mode:** audit only. Nothing pushed, deployed, migrated, signed, published or deleted.

---

## 0. Decision

> ## **CONDITIONAL GO**
> Every code-level, schema-level and CI-level prerequisite the audit could execute is **READY**.
> The release is **not** deployable today, because six closable conditions (§8) are still open.
> **This decision does not authorize deployment, a push, or a migration.**

Classification legend: **READY** · **BLOCKED** · **REQUIRES APPROVAL** · **NOT VERIFIED**

---

## 1. Baseline verification (executed in this phase)

| Check | Result | Class |
| --- | --- | --- |
| `git fetch` all remote branches | no changes; refs identical to Phase 0.7 | READY |
| Local `main` | `b53e174` | READY |
| `origin/main` | `7f1e472` — **matches the Phase 0.7 baseline, no drift** | READY |
| `origin/phase-0.5/sql-harness-repair` | `b53e174` | READY |
| `origin/main` is an ancestor of local `main` | yes (fast-forward integration is genuine) | READY |
| Local `main` ahead of `origin/main` by 4 | expected — push withheld in 0.7 | REQUIRES APPROVAL |
| Phase 0.7 backup `sha256sum -c` | `all-refs.bundle: OK`, `verify-tools.tar.gz: OK`, `workspace-source.tar.gz: OK` | READY |
| `git bundle verify` | "The bundle records a complete history" | READY |
| Phase 0.6 + 0.7 reports and `docs/release/*` | present, unmodified | READY |
| Working tree | no tracked modifications; only untracked `.verify-tools/`, `backup/`, reports, `docs/release/` | READY |
| Stashes / other worktrees | none | READY |
| Risk of losing unrelated work | **none** — nothing uncommitted is pending | READY |

No stop condition was triggered: remote state is exactly the Phase 0.7 baseline.

### 1.1 Re-executed verification (this phase, not quoted from 0.7)

| Suite | Result |
| --- | --- |
| SQL Stage 1 (`run_all.sh`) | exit 0 · 8/8 suites · **134 assertions** (129 ok + 5 PASS) · 31 expected denials |
| SQL Stage 2 (`run_detective.sh`) | exit 0 · 4/4 suites · **30 assertions** (14 ok + 16 PASS) |
| All 7 CI audit gates | `AUDIT_STATUS=0` |
| PostgREST JWT matrix | **38/38** passed |
| Vitest | 21 files / **148 tests** / 0 failed |
| `tsc --noEmit` | exit 0 |
| `npm run build` | exit 0 |
| GitHub Actions on `b53e174` | run `46249842027` — **success**, 14/14 steps; only run on that SHA (repo total: 76 runs, none newer on this commit) |

---

## 2. Cloudflare production deployment audit

Workflow: `.github/workflows/cloudflare-pages-production.yml`

| Question | Finding | Class |
| --- | --- | --- |
| Trigger conditions | `push` to `branches: [main]`; `workflow_dispatch` with a `confirm_production` choice defaulting to `NO`, required value `PUBLISH PRODUCTION` | READY |
| Job guard | `if: github.ref == 'refs/heads/main' && (push \|\| inputs.confirm_production == 'PUBLISH PRODUCTION')` | READY |
| Build command / output | `npm ci` → `npm test` → `npm run build` (which is `tsc --noEmit && vite build`); deploy dir `dist` | READY |
| Project / target | `--project-name=puzzle-game --branch=main`; hard-coded `accountId fb1570173b498e57f13159815f35340d` (an identifier, not a secret) | READY |
| Required secrets (names only) | `VITE_SUPABASE_URL`, `VITE_SUPABASE_ANON_KEY`, `CLOUDFLARE_API_TOKEN` — workflow **fails closed** if any is empty | READY (names) / **NOT VERIFIED** (presence) |
| Deploy from forks? | No path: no `pull_request` trigger; fork pushes do not run this repo's workflow; `workflow_dispatch` requires write access | READY |
| Deploy from tags? | No — `branches: [main]` excludes tags; the `refs/heads/main` guard also blocks a tag dispatch | READY |
| Other workflows that can deploy production? | None. `cloudflare-pages-preview.yml` is manual-only, restricted to `refs/heads/feature/content-studio`, publishes to a **non-production** branch (`feature-content-studio-preview`). `android-apk.yml`/`android-release.yml` do not touch Pages | READY |
| Migrations / DB writes triggered indirectly? | **No.** The workflow only reads two build-time env values. No `supabase` CLI, no SQL, no service-role key anywhere in the job | READY |
| Concurrency protection | `group: cloudflare-pages-production-${{ github.ref }}`, `cancel-in-progress: false` → serialized, a running deploy is never cancelled mid-flight | READY |
| Partial release from a failed deploy | A failed `npm ci`/test/build never reaches `wrangler`. `pages deploy` is a single upload that Cloudflare activates atomically, so a failed upload leaves the previous deployment serving. **However** see §5: a successful site deploy on top of an unmigrated database *is* a partial release in the product sense | READY (site) / **BLOCKED** (product, §5) |
| Rollback documented and practical? | **No documented procedure exists** in the repo for reverting a Pages deployment (grep for rollback/Pages found only unrelated notes). Cloudflare retains prior deployments and can promote one from the dashboard, which is practical but unverified here and undocumented for this project | **BLOCKED** |
| Pages ↔ GitHub git integration | Unknown today. The 2026-11-25 architecture audit recorded `source: null` (direct upload, not Git-connected). If Git integration were enabled later, pushes would deploy **outside** Actions, bypassing `npm test` | **NOT VERIFIED** |
| Action pinning | `sql-tests.yml` pins `actions/checkout` and `actions/upload-artifact` by SHA; the deploy workflow uses mutable tags (`actions/checkout@v4`, `setup-node@v4`, `cloudflare/wrangler-action@v3`). A mutable tag on the step that receives `CLOUDFLARE_API_TOKEN` is a supply-chain exposure | **REQUIRES APPROVAL** |
| Security headers / SPA fallback | `public/_headers` (CSP with `connect-src` limited to self + Supabase HTTPS/WSS, `frame-ancestors 'none'`, `nosniff`) and `public/_redirects` (`/* /index.html 200`) are present and were confirmed copied into `dist/` by the build | READY |

---

## 3. APK release audit

| Question | Finding | Class |
| --- | --- | --- |
| Debug vs release variants | `android-apk.yml` builds **debug** APKs on every push to `main` + manual; `android-release.yml` builds **signed release** APKs on `workflow_dispatch` only, guarded by `refs/heads/main` + `confirm_release == 'BUILD RELEASE APKS'` | READY |
| Application IDs | base `com.storypuzzle.app`; flavors `admin` → `.admin`, `user` → base (kept for upgrade continuity). Side-by-side install supported | READY |
| versionCode / versionName | **`1` / `1.0.0` for both flavors, hard-coded.** No upgrade path: a future build cannot supersede an installed one without a manual bump, and any store submission would be rejected | **BLOCKED** (for release channel) |
| Signing configuration | release signing read from `ANDROID_KEYSTORE_PATH`/`_PASSWORD`/`KEY_ALIAS`/`KEY_PASSWORD` env vars; if unset, `release` is unsigned. Workflow validates the keystore with `keytool` before building | READY (mechanism) |
| Secret handling | no keystore, `key.properties`, `google-services.json` or `.env` in the tree or in `git ls-files`; only `.env.example` with placeholders. Release secrets are GitHub Actions secrets | READY |
| Gitignore gap | `android/.gitignore` has `*.jks`/`*.keystore` **commented out**, and the root `.gitignore` does not cover them, so a developer could commit a keystore by accident | **REQUIRES APPROVAL** (harden) |
| Required secrets (names only) | `VITE_SUPABASE_URL`, `VITE_SUPABASE_ANON_KEY`, `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD` | **NOT VERIFIED** (presence) |
| Artifact names / retention | debug: `friends-zone-debug-apks` (`Friends-Zone-Admin-debug.apk`, `Friends-Zone-User-debug.apk`), default retention; release: `story-puzzle-release-apks` (`Story-Puzzle-*-release.apk`), 30 days. Naming is inconsistent between the two workflows (Friends-Zone vs Story-Puzzle) | READY (cosmetic issue) |
| Does a push to main publish? | **No.** It builds debug APKs and uploads them as workflow artifacts. Nothing is pushed to Play Store, a CDN, or any distribution channel | READY |
| Installable today? | Debug: yes by construction (debug keystore), but **not verified** — no Android SDK/device in this environment. Release: **cannot build** without the keystore secrets | **NOT VERIFIED** |
| Compatible with the current web deployment? | The APK has **no `server.url`**; `webDir: 'dist'` is bundled at build time. So an APK is a frozen snapshot of the web app and shares the RPC contract. It is compatible as long as the database contract stays backward compatible — which it does for Package A/B (signatures and answer shapes are additive) | READY (reasoned) |
| Can Android and web drift? | **Yes, by design.** An installed APK keeps its bundled bundle until reinstalled; the web is served fresh. Old APKs will call the **new** database. Package A/B are backward compatible for the shapes the current APK sends, so drift is tolerated — but a future breaking RPC change would strand installed APKs | **REQUIRES APPROVAL** (policy) |
| Android manifest posture | `usesCleartextTraffic="false"`, `allowBackup="false"`, `supportsRtl="true"`, only `INTERNET`/`RECORD_AUDIO`/`MODIFY_AUDIO_SETTINGS`, single exported launcher activity, FileProvider `exported=false` | READY |

---

## 4. Supabase migration readiness

Exact set (39 files, no `0034` — renumbering documented in `0036`'s header), SHA-256 recorded:

| File | SHA-256 (first 16) |
| --- | --- |
| `0035_detective_public_case_assets.sql` | `6f2a332d5032d953` |
| `0036_detective_scoring_integrity.sql` | `467a3fee903aebed` |
| `0037_detective_submissions_unique.sql` | `f973eaab6a7e266b` |
| `0038_apply_score_authorization.sql` | `7b6b9d07ea9e361c` |
| `0039_revoke_truncate_public.sql` | `35be95da1448faf6` |
| `0040_room_member_rejoin_fix.sql` | `83772dddba925d14` |

| Question | Finding | Class |
| --- | --- | --- |
| Files and order | A = `0040`. B = `0035 → 0036 → 0037 → 0038 → 0039` (number order; `0036` before `0037` mandatory) | READY |
| Dependencies | `0037` depends on `0036` for the `23505` → `{duplicate:true}` mapping; `0035` needs `storage.buckets/objects` + `has_permission`; `0040` depends only on the `0006` schema and is independent of B | READY |
| Idempotency (measured) | `0035`, `0036`, `0038`, `0039`, `0040` re-apply with exit 0. `0037` **fails** on re-run (`constraint already exists`) — intentional, one-shot | READY |
| Safe on the current production schema? | **Package A: yes, proven.** Reproduced the exact production state (`0001→0033`), observed the live failure, applied `0040`, verified the fix and that signature/owner/`SECURITY DEFINER`/ACL are unchanged. **Package B: verified only on the local chain** — `0035` mutates real Supabase Storage objects, which cannot exist in local PostgreSQL | A READY / B **NOT VERIFIED** |
| Backup / PITR prerequisites | Package docs require function-body captures, table exports, bucket/policy/ACL dumps, and confirm Supabase PITR. **Plan tier and PITR availability have not been confirmed** | **NOT VERIFIED** |
| Irreversible operations | **None destructive.** No `DROP TABLE/COLUMN`, no `DELETE`, no `TRUNCATE` (verified by statement scan). `0037` adds a constraint (droppable). `0035` overwrites bucket config (recoverable from its capture) | READY |
| Rollback limitations | `0040` → re-apply `0032` (instant). `0037` → `DROP CONSTRAINT`. `0036` → restore captured bodies. `0038` → restore body but **must not** re-grant `EXECUTE`. `0035` → restore policies but **must not** drop the bucket (cascade risk) | READY (documented) |
| **`supabase db push` safety** | **UNSAFE — must not be used.** Repo versions are `0001…0040`; production history versions are timestamps (`20261125213905`, …). No version matches, so the CLI would treat **all 40 files as unapplied** and replay them. `0001_foundation.sql` alone contains **27 `create table` statements and only 1 `if not exists`** — it would abort mid-way and could leave partial state. Phase 0.2 recorded the same conclusion | **BLOCKED** (procedural) |
| Staging validation | **No staging Supabase project exists.** All validation is local PostgreSQL 16 with `auth`/`storage`/`realtime` stubs. Storage policies, Realtime, and real PostgREST role grants have never run against Supabase itself | **BLOCKED** |

---

## 5. Cross-system release ordering — the decisive finding

The web client on `b53e174` submits Detective answers in **new shapes**:

```
src/pages/DetectiveSession.tsx:52-54
  MULTIPLE_SELECT / EVIDENCE_IDENTIFICATION → { option_ids } / { evidence_ids }
  EVENT_ORDERING                            → { order }
  EVIDENCE_COMPARISON                       → { a, b }
  CONFIDENCE                                → { value }
```

Production's **current** `submit_detective_answer` (captured from the `0001→0033` reproduction) grades only:

```sql
if v_q.answer_key ? 'option_id' then ... option_id ...
elsif question_type = 'EVIDENCE_RELATIONSHIP' then ...
elsif question_type = 'TRUE_FALSE' then ...
else  v_text := coalesce(p_answer->>'text', p_answer->>'answer', '')   -- everything else
```

A `{option_ids}` / `{evidence_ids}` / `{order}` / `{a,b}` / `{value}` payload has no `text` and no `answer`, so **every** such answer is graded **incorrect** and the penalty is applied. `0036` is precisely the migration that adds server-side grading for those five types.

**Consequences:**

1. Deploying the web from `b53e174` **before** applying `0036` would make five Detective question types unanswerable. A successful Pages upload would be a broken release.
2. The reverse order is safe: the current APK/web sends only `{option_id}`, `{text}`, `TRUE_FALSE` and `EVIDENCE_RELATIONSHIP` shapes, all of which `0036` preserves. **Database-first is backward compatible; web-first is not.**
3. Because `push: main` ⇒ deploy, "merge" and "deploy" are the same action. The runbook must therefore make the DB migration a **precondition of the push**, not a follow-up.

Class: **BLOCKED** until the runbook (§7 of the checklist) is adopted.

---

## 6. Dependency and security posture

`npm audit --omit=dev` (executed read-only): **9 vulnerabilities — 1 critical, 1 high, 7 moderate.**

| Severity | Package | Path | Exposure |
| --- | --- | --- | --- |
| critical | `tar` | via `@capacitor/cli` | Build-time tooling (archive extraction). Not shipped to the browser |
| high | `@capacitor/cli` | via `rimraf`, `tar` | Build-time |
| moderate | `react-router` / `react-router-dom` | direct dependencies | **Runtime** — open redirect via backslash in `<Link>`/`useNavigate`; requires an attacker-controlled path |
| moderate | `exceljs` → `uuid` | direct dependency | Runtime for admin report export (buffer bounds check) |
| moderate | `glob`, `minimatch`, `rimraf` | `@capacitor/cli` | Build-time |

Fixes are only available via **breaking** major upgrades (`@capacitor/cli@8`, `react-router-dom@7`, `exceljs@3.4`), so this is a **REQUIRES APPROVAL** risk-acceptance decision, not a mechanical patch.

Other posture checks: no service-role key, no `sk-` key, and no JWT literal in `src/`, `scripts/`, `.github/`; `service_role` appears only inside the Edge Function (`Deno.env`) and in migration grants. `dist/` contains no `service_role` reference.

---

## 7. Findings register

| ID | Finding | Class | Owner action |
| --- | --- | --- | --- |
| F1 | Web-first deployment breaks 5 Detective answer types (needs `0036` first) | **BLOCKED** | Adopt DB-before-web runbook |
| F2 | No documented Cloudflare Pages rollback procedure | **BLOCKED** | Approve runbook §5 rollback |
| F3 | `supabase db push` would replay all 40 migrations | **BLOCKED** | Apply via psql/SQL editor + record history deliberately |
| F4 | No staging environment; Storage/Realtime never tested against Supabase | **BLOCKED** (or accept) | Provide staging project or written risk acceptance |
| F5 | PITR/backup tier unconfirmed | **NOT VERIFIED** | Confirm in Supabase dashboard |
| F6 | `versionCode`/`versionName` fixed at 1 / 1.0.0 | **BLOCKED** (APK channel) | Define versioning policy |
| F7 | Release-APK keystore secrets not verifiable from here | **NOT VERIFIED** | Confirm secrets exist |
| F8 | `*.jks`/`*.keystore` not gitignored at repo root | **REQUIRES APPROVAL** | Harden `.gitignore` |
| F9 | 1 critical + 1 high + 7 moderate npm advisories; fixes are breaking | **REQUIRES APPROVAL** | Risk-accept or schedule upgrades |
| F10 | Deploy workflow uses mutable action tags (`wrangler-action@v3` holds the CF token) | **REQUIRES APPROVAL** | Pin by SHA |
| F11 | Pages ↔ GitHub git integration state unknown | **NOT VERIFIED** | Check Cloudflare dashboard |
| F12 | Push to `main` = production deploy (no code-deploy separation) | **REQUIRES APPROVAL** | Decide: keep, or gate with environment protection |
| F13 | SQL harness re-grants `ALL` (incl. TRUNCATE), masking `0039` inside suite runs | REQUIRES APPROVAL (low) | Optional harness fix |
| F14 | APK artifact naming inconsistent (Friends-Zone vs Story-Puzzle) | READY (cosmetic) | — |
| F15 | `detective.manage` vs `story.manage` policy question (`0035`) | REQUIRES APPROVAL | Product decision |

---

## 8. Conditions to close before a release is authorized

| # | Condition | Blocking severity |
| --- | --- | --- |
| C1 | Adopt the DB-before-web order: Package A → Package B (`0036` before `0037`) → **then** push/deploy | Release-breaking |
| C2 | Document and rehearse the Pages rollback (promote previous deployment) and the DB rollback per package | Release-breaking |
| C3 | Confirm PITR/backup availability and capture all rollback artifacts from Package docs | Release-breaking |
| C4 | Decide the staging gap: provide a staging Supabase project, or record written acceptance that Storage/Realtime/PostgREST are released untested | High |
| C5 | Risk-accept or schedule fixes for the npm advisories (at minimum `react-router`) | Medium |
| C6 | Decide `versionCode` policy and confirm release-keystore secrets exist before any APK release | Medium (APK only) |
| C7 | Pin deploy-workflow actions by SHA and confirm the Pages project is not Git-connected | Low |

C1–C3 are mandatory. C4–C7 can be explicitly accepted in writing.

---

## 9. Scope discipline

* No push, no deploy, no Cloudflare interaction, no Supabase connection.
* No migration executed; no schema, policy, function, storage or data modified.
* No APK built, signed, uploaded or published.
* No branch created, deleted or rewritten.
* No workflow trigger modified.
* No secret, token, password, key or env value was read, printed or stored. Only **names** of secrets appear.

**Smallest safe next action:** approve **C1–C3** and adopt `docs/release/PHASE0_8_DEPLOYMENT_RUNBOOK.md`, then request Package A approval. Nothing else is required from engineering to unblock the release.
