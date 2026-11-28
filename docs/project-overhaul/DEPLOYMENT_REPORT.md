# DEPLOYMENT REPORT

**Result: no production deployment was performed.** This is deliberate: the brief's own pre-conditions were
not met. Each blocker is listed with what is required to clear it.

## 1. Blockers

| # | Blocker | Evidence | What clears it |
| --- | --- | --- | --- |
| 1 | **No verified backup/recovery path** | The Supabase integration exposes catalog reads only; PITR status and a logical backup cannot be verified or taken from here. | Owner confirms PITR/backup in the dashboard and records the recovery point; or a `pg_dump` is taken from an environment with DB credentials. |
| 2 | **No write credentials** | Only `SUPABASE_RUN_READ_ONLY_QUERY` (role `supabase_read_only_user`) is connected. | A deploy key/service credential supplied through the project's secret store — never pasted in chat. |
| 3 | **Migrations unverified** | `0035`–`0039` have never been parsed/executed by a PostgreSQL server (no binaries, no root). | Replay `0001`→`0039` on a disposable database + run the authorization and concurrency suites. |
| 4 | **No Cloudflare configuration** | No `wrangler.toml`, no Pages project config, no deploy workflow in `.github/workflows/` (only Android APK builds). | Add Pages/Workers configuration and an API token via the secret store. |
| 5 | **Android signing** | `android/` has no `key.properties`/keystore (correct: secrets must not be committed). | Owner builds release APKs locally/CI with their keystore; debug APK workflow already exists. |
| 6 | **Frontend not UI-verified** | No browser session for the new Detective answer widgets. | Playwright smoke or a manual pass on a preview deployment. |

## 2. What would be deployed, in order

1. `0035_detective_public_case_assets.sql`
2. `0036_detective_scoring_integrity.sql`
3. `0037_detective_submissions_unique.sql`
4. `0038_apply_score_authorization.sql`
5. `0039_revoke_truncate_public.sql`
6. Frontend (`vite build` → static host) — after a preview verification.

`0034` must **not** be applied (it regresses the 2026-11-28 hotfixes).

## 3. Pre-deploy checklist (all must be true)

- [ ] Backup/PITR confirmed; restore point recorded
- [ ] `0035`–`0039` replayed successfully on a scratch database
- [ ] Authorization tests: non-captain, cross-team, out-of-range, captain success, staff success
- [ ] Concurrency tests: discovery, answers (same/different keys), hint limit, double finish
- [ ] `has_function_privilege('authenticated','public.apply_score(…)','EXECUTE')` = `false`
- [ ] `select position('requires_stage_key' in pg_get_functiondef(oid)) > 0` for `detective_inspect`
- [ ] Duplicate-triple count = 0
- [ ] Rollback file with the six pre-change function bodies saved

## 4. Post-deploy verification (only after the above)

`apply_score` refusal as a normal player → detective discovery tap → answer same key twice →
answer new key → hint cooldown → finish → report. Then Story Puzzle: create room, two teams, one card cycle,
score ledger line check. Then Bakasa: room create/join/one round. Then inspect logs for `23505`, `42501`,
`invalid_points`.

## 5. Rollback

Every new migration is function/constraint/policy only: restore the captured bodies, `drop constraint
detective_submissions_session_question_user_key`, re-grant `apply_score` if it must be restored, re-run the
TRUNCATE grants if needed. No table data is touched, so no data restore is required for a rollback.

## 6. Status summary

| Item | Status |
| --- | --- |
| Branch | `freebuff/6d6e50c4b44bec44416cd770` |
| Production URL | unchanged (no deployment) |
| Applied migrations | **none** |
| Cloudflare | not configured in repo |
| Android release | not built (no SDK/keystore); debug APK workflow present |
