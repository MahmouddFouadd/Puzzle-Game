# Known issues and remaining work

| # | Issue | Severity | Impact | Why not fixed here | To resolve |
| --- | --- | --- | --- | --- | --- |
| K1 | ~~Migrations `0035`–`0042` not applied to production~~ | Resolved | Applied and verified 2026-11-29 — see PRODUCTION_MIGRATION_REPORT.md | — | — |
| K2 | ~~Client/DB mismatch for Package B~~ | Resolved | `0036` applied | — | — |
| K3 | ~~Integration not merged~~ | Resolved by merging PR #25 after K1 | — | — | — |
| K4 | No staging environment; smoke test R1–R29 unsigned | High (process) | Real Storage/Realtime/PostgREST behaviour unverified | Requires owner's Supabase/Cloudflare accounts | H1, H3, H7 |
| K5 | Android not compiled or device-tested in this session | Medium | APK changes (`version.properties` wiring) unverified by a build here | No JDK/SDK/device in container | `android-apk.yml` builds debug APKs on `main` push; release signing needs keystore secrets (H6) |
| K6 | `uuid` via `exceljs` (prod) moderate advisory | Moderate | Vulnerable `buf` path unused | Fix requires breaking `exceljs` change | Written acceptance (H4) |
| K7 | ~~`@capacitor/cli` 6 / tar~~ | Resolved 2026-11-29 | Capacitor CLI 6 now uses patched **tar 7.5.24** through `tools/tar-cjs-default` (adds the CommonJS `default` export CLI 6 expects); `npm audit`: 0 critical / 0 high. Remaining moderate `@capacitor/cli` → glob/minimatch/rimraf advisories are dev-only | — | Capacitor 8 upgrade would remove the shim |
| K8 | `wrangler-action@v3` mutable tag | Medium | Supply-chain exposure of Cloudflare token | Changing the release path needs approval | Pin by SHA (H5) |
| K9 | Main JS chunk > 500 kB | Low | Slower first load on mobile | Not a defect; code-splitting is a separate change | `React.lazy` admin routes |
| K10 | Upgrade-path test against a copy of the production schema not done | Medium | Pending migrations tested only on a clean database | No production dump | `pg_dump --schema-only` → disposable DB → apply `0035`–`0042` |
| K11 | Content completeness (stories, detective evidence, Bakasa word library) not validated against production data | Unknown | Incomplete content may exist | Content lives in production DB, not readable here | Run `validate_story` / Detective publish validator per case in admin |
| K12 | `fix/admin-dashboard-apk-routing` left unmerged | None | Superseded | Intentional | Owner may delete the branch later |
| K13 | ~~Detective payload exposed undiscovered evidence/timeline (#26)~~ | Resolved 2026-11-29 | `0043` applied and verified; suite `detective_payload_gating` covers every published case | — | — |
| K14 | ~~6 case covers / 24 scenes blocked by CSP (`files.manuscdn.com`)~~ | Resolved 2026-11-29 | Self-hosted under `public/media/detective/` + `0044`; 12/12 covers render live; CSP unchanged | — | — |
| K15 | 4 story `cover_image_path` values still point at `files.manuscdn.com` | Low | Field is not rendered anywhere in the app today | Not user-visible; moving them needs upload to the private `story-originals` bucket with admin credentials | Re-upload via Admin › Stories if the field is ever displayed |
| K16 | APKs are **debug** builds (debug certificate, `debuggable=true`), not device-tested in this session | Medium (distribution) | Fine for internal testing, not for store release | Release signing needs the keystore secrets used by `android-release.yml`; no Android device available here | Run `android-release.yml` with signing secrets; install on a device and smoke-test |
