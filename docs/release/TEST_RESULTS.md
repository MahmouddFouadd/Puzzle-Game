# Test results — integration branch, 2026-11-29

All runs in this session on the final tree (Node 22.23.5, npm 10.9.9 `npm ci`, PostgreSQL 16.15).

| Gate | Command | Result |
| --- | --- | --- |
| Install | `npm ci` (clean `node_modules`) | OK |
| TypeScript | `npm run typecheck` | exit 0, no errors |
| Unit / component | `npm test` (vitest 4.1.12) | **24 files / 208 tests passed** |
| Production build | `npm run build` | success (warning: one chunk > 500 kB — performance note, not an error) |
| Route manifest | `npm run check:routes` against `vite preview` | **30/30 routes 200** |
| SQL Stage 1 | `run_all.sh` | exit 0 — 134 assertions, 31 expected denials, 0 unexpected errors |
| SQL Stage 2 | `run_detective.sh` (incl. two-connection dblink concurrency) | exit 0 — 39 assertions |
| Migration privileges | `run_migration_checks.sh` | exit 0 — 9/9 |
| Storage RLS | `run_asset_checks.sh` | exit 0 — 18/18 (was 17; +1 regression test for `0042`) |
| CI log audit | `sql-tests.yml` audit rules re-applied locally | 0 unexpected errors, 0 skips, 0 FAIL |
| Dependency audit | `npm audit` | 6 moderate (was 12: 2 critical, 1 high, 9 moderate); `--omit=dev`: 2 moderate |
| Secret scan | tracked files + all history | 0 findings |

Note: running the dblink suite over a Unix socket fails (`inet_server_port()` is NULL); CI uses TCP and so did the final run. Environment artifact, not a defect.

## Browser UI check (Playwright Chromium, built app)
Routes `/`, `/join`, `/login`, `/bakasa`, `/detective`, `/admin` × viewports 360×780 and 412×915 (Samsung Galaxy class), 768×1024, 1440×900 × English and Arabic = **48 page loads, 0 problems**:
no horizontal overflow, no uncaught page errors, no broken images, `dir="rtl"` in Arabic, `/admin` redirects to `/login` when signed out.
The app was built against an unreachable dummy backend for this check, so it covers layout, i18n, routing and guards — **not** data-backed screens.

## Previously-run upstream CI (GitHub Actions)
- SQL tests on `4db18e4`: success — https://github.com/MahmouddFouadd/Puzzle-Game/actions/runs/46264065915
- Production deploy of `7f1e472`: success — https://github.com/MahmouddFouadd/Puzzle-Game/actions/runs/46196854019
- Android debug APKs of `7f1e472`: success — https://github.com/MahmouddFouadd/Puzzle-Game/actions/runs/46196854017

## Not executed (and why)
| Area | Reason |
| --- | --- |
| Authenticated flows (login, roles, admin CRUD, gameplay, Realtime, uploads) against a real Supabase | No staging project and no credentials in this session; testing on production would write production data |
| Staging smoke test R1–R29 | Staging does not exist (H1) |
| Upgrade-path migration test on a production schema copy | No production dump available |
| Android build / device test | No JDK 17 / Android SDK in this container; no physical or emulated device |
