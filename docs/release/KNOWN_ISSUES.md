# Known issues and remaining work

| # | Issue | Severity | Impact | Why not fixed here | To resolve |
| --- | --- | --- | --- | --- | --- |
| K1 | Migrations `0035`–`0042` not applied to production (incl. `apply_score` authorization `0038`, Detective scoring integrity `0036`, rejoin fix `0040`) | **High** | Any signed-in user can still alter team scores via `apply_score`; existing room members cannot rejoin (`column "id"`); Detective uploads impossible | No DB credentials in session; backup/PITR unconfirmed; runbook requires manual ordered apply | Owner applies per DEPLOYMENT_REPORT §5 |
| K2 | Live `main` already ships Detective client code written for Package B while Package B is unapplied | Medium | Some Detective answer types may behave per the old server grading until `0036` lands | Pre-existing; resolved by K1 | K1 |
| K3 | Integration not merged to `main` / not published | — | Production stays at `7f1e472` | Blocked by K1 (see DEPLOYMENT_REPORT §3) | Merge draft PR after K1 |
| K4 | No staging environment; smoke test R1–R29 unsigned | High (process) | Real Storage/Realtime/PostgREST behaviour unverified | Requires owner's Supabase/Cloudflare accounts | H1, H3, H7 |
| K5 | Android not compiled or device-tested in this session | Medium | APK changes (`version.properties` wiring) unverified by a build here | No JDK/SDK/device in container | `android-apk.yml` builds debug APKs on `main` push; release signing needs keystore secrets (H6) |
| K6 | `uuid` via `exceljs` (prod) moderate advisory | Moderate | Vulnerable `buf` path unused | Fix requires breaking `exceljs` change | Written acceptance (H4) |
| K7 | `@capacitor/cli` transitive moderate advisories (dev) | Low | Dev tooling only | Requires Capacitor 8 migration | Plan Capacitor upgrade |
| K8 | `wrangler-action@v3` mutable tag | Medium | Supply-chain exposure of Cloudflare token | Changing the release path needs approval | Pin by SHA (H5) |
| K9 | Main JS chunk > 500 kB | Low | Slower first load on mobile | Not a defect; code-splitting is a separate change | `React.lazy` admin routes |
| K10 | Upgrade-path test against a copy of the production schema not done | Medium | Pending migrations tested only on a clean database | No production dump | `pg_dump --schema-only` → disposable DB → apply `0035`–`0042` |
| K11 | Content completeness (stories, detective evidence, Bakasa word library) not validated against production data | Unknown | Incomplete content may exist | Content lives in production DB, not readable here | Run `validate_story` / Detective publish validator per case in admin |
| K12 | `fix/admin-dashboard-apk-routing` left unmerged | None | Superseded | Intentional | Owner may delete the branch later |
