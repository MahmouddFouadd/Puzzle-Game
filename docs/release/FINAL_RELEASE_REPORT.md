# Final release report — 2026-11-29

| Item | Value |
| --- | --- |
| `main` | `fd16b666e10932abc52a9fd4562cd0333fa5376a` (plus this documentation PR) |
| Merged PRs | #25 integration (`ccc3276`), #27 cap-sync hotfix (`0f37fd8`), #28 release completion (`fd16b66`) |
| Production | https://puzzle-game-652.pages.dev — JS bundle `index-DY_Tpz5G.js`, `index.html` and all 28 self-hosted media files **byte-identical** to a local build of `fd16b66` |
| Cloudflare deploy | [run 46286952902](https://github.com/MahmouddFouadd/Puzzle-Game/actions/runs/46286952902) ✅ |
| SQL CI on `fd16b66` | [run 46286952937](https://github.com/MahmouddFouadd/Puzzle-Game/actions/runs/46286952937) ✅ |
| APK build on `fd16b66` | [run 46286952921](https://github.com/MahmouddFouadd/Puzzle-Game/actions/runs/46286952921) ✅ — artifact `friends-zone-debug-apks` (id 15320104874, sha256 `fbf3ab04…c2ce15`, expires 2027-02-27) |

## APKs (verified by download + inspection)
| APK | Package | Version | SHA-256 |
| --- | --- | --- | --- |
| Friends-Zone-User-debug.apk | `com.storypuzzle.app` | 1 / 1.0.0 | `4af48a2e6001865ab475f4b8db9304e76b3a86ddf729fdc29b37d05561aef733` |
| Friends-Zone-Admin-debug.apk | `com.storypuzzle.app.admin` | 1 / 1.0.0 | `d30af5d4d5c88ad66c670b418324043486fbfa0ddaa28eaafb9c78a5fb0ed5e0` |

Zip integrity OK; v1+v2 signed with the Android **debug** certificate; targetSdk 34 / minSdk 22; permissions INTERNET, RECORD_AUDIO, MODIFY_AUDIO_SETTINGS; web app and all 28 self-hosted Detective images bundled. **Not installed on a device** (none available).

## Dependency security
`npm audit`: 0 critical, 0 high, 6 moderate (`exceljs`→`uuid` in production deps, unreachable path; `@capacitor/cli`→glob/minimatch/rimraf dev-only). `--omit=dev`: 2 moderate. Capacitor CLI 6 uses patched **tar 7.5.24** through `tools/tar-cjs-default` (CommonJS default-export shim). No scanning disabled, no advisory suppressed.

## Fixes in this release completion
1. APK build: `cap sync` crash (tar 7 has no default export) fixed without reverting to vulnerable tar 6.
2. Issue #26: production-only hotfix had ungated the Detective session payload for **every** case; `0043` restores server-side reveal gating. Regression suite `detective_payload_gating` fails on the pre-fix production replica and passes for all 12 published cases after.
3. CSP: 28 externally hosted Detective images self-hosted (117 MB → 3.2 MB WebP); `0044` repoints 32 rows; CSP not loosened; 12/12 covers render live.

## Tests (final)
- vitest 24 files / 208 tests · `tsc --noEmit` · `vite build` · routes 30/30 · `cap sync android` · Gradle Admin+User debug builds (CI)
- SQL (clean PG16): Stage 1 134 · Stage 2 40 · privileges 9/9 · storage RLS 18/18 · 0 unexpected errors · 31 expected denials · 0 skips
- SQL on the production-data replica with 0035–0044: all general suites (31 denials) and all 6 Detective suites pass
- Live production browser regression: 7 routes × EN/AR × 360/412/768/1440 px = 56 loads, 0 problems; Detective catalog 12/12 covers; no console, CSP or network errors
- Not run: authenticated end-to-end flows against production (would write player data), Realtime between real devices, Android device install.

## Database
See PRODUCTION_MIGRATION_REPORT.md. 0035–0044 applied once each and verified; schema, grants, storage policies, 97 RPCs, row counts and FK integrity verified after the final migration.

## Remaining known issues
See KNOWN_ISSUES.md — open: K6 (`uuid` moderate, needs sign-off), K8 (pin `wrangler-action` by SHA), K9 (large JS chunk), K15 (4 unused story covers external), K16 (debug-signed APKs, no device test), plus staging/R1–R29 process items.
