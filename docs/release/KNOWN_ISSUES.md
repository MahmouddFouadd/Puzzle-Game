# Known issues and remaining work

| # | Issue | Severity | Impact | Why not fixed here | To resolve |
| --- | --- | --- | --- | --- | --- |
| K1 | ~~Migrations `0035`–`0042` not applied to production~~ | Resolved | Applied and verified 2026-11-29 — see PRODUCTION_MIGRATION_REPORT.md | — | — |
| K2 | ~~Client/DB mismatch for Package B~~ | Resolved | `0036` applied | — | — |
| K3 | ~~Integration not merged~~ | Resolved by merging PR #25 after K1 | — | — | — |
| K4 | No staging environment; smoke test R1–R29 unsigned | High (process) | Real Storage/Realtime/PostgREST behaviour unverified | Requires owner's Supabase/Cloudflare accounts | H1, H3, H7 |
| K5 | Android not compiled or device-tested in this session | Medium | APK changes (`version.properties` wiring) unverified by a build here | No JDK/SDK/device in container | `android-apk.yml` builds debug APKs on `main` push; release signing needs keystore secrets (H6) |
| K6 | `uuid` via `exceljs` (prod) moderate advisory | Moderate | Vulnerable `buf` path unused | Fix requires breaking `exceljs` change | Written acceptance (H4) |
| K7 | `@capacitor/cli` 6 needs `tar` 6, which has critical/high advisories (dev/build-only). The Phase 0.9 `tar ^7` override broke `cap sync` (`tar.default` undefined), so APK builds failed; the override was removed 2026-11-29 | Medium (build-time only) | `tar` only unpacks Capacitor's own bundled templates on the CI runner; not shipped in the web bundle (identical hash) or the APK runtime | Fixing it without the override requires the Capacitor 8 major migration (CLI + Android runtime) | Upgrade Capacitor to 8 and re-test Android |
| K8 | `wrangler-action@v3` mutable tag | Medium | Supply-chain exposure of Cloudflare token | Changing the release path needs approval | Pin by SHA (H5) |
| K9 | Main JS chunk > 500 kB | Low | Slower first load on mobile | Not a defect; code-splitting is a separate change | `React.lazy` admin routes |
| K10 | Upgrade-path test against a copy of the production schema not done | Medium | Pending migrations tested only on a clean database | No production dump | `pg_dump --schema-only` → disposable DB → apply `0035`–`0042` |
| K11 | Content completeness (stories, detective evidence, Bakasa word library) not validated against production data | Unknown | Incomplete content may exist | Content lives in production DB, not readable here | Run `validate_story` / Detective publish validator per case in admin |
| K12 | `fix/admin-dashboard-apk-routing` left unmerged | None | Superseded | Intentional | Owner may delete the branch later |
| K13 | **Room 307 – Version 2 exposes all evidence hotspots (with coordinates) and the full timeline in the player session payload before discovery** | Medium (gameplay integrity / information disclosure; no answer keys) | Players can locate every clue from the network response | Pre-existing in production, unrelated to `0035`–`0042` (identical before/after); needs a product decision on hybrid-case visibility | Tracked as a separate GitHub issue; fix `get_detective_session_payload` to return only discovered/unlocked evidence and gate the timeline, then update the case tests |
