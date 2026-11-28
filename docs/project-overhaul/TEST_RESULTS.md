# TEST RESULTS

All entries are commands actually executed in this session, with their real exit status.
Anything not executed is listed in §4 as **not run**.

## 1. Executed

| # | Check | Command | Result |
| --- | --- | --- | --- |
| 1 | TypeScript | `npx tsc --noEmit` | **exit 0**, no diagnostics |
| 2 | Unit/integration | `npx vitest run` | **21 files / 148 tests passed**, exit 0 |
| 3 | Production build | `npx vite build` | **exit 0**; main chunk 921.28 kB (gzip 277.27), `exceljs` 938.40 kB lazy |
| 4 | Route smoke | `vite preview --port 4173` + `npm run check:routes` | **exit 0**; `GET /` = 200 and every checked route (admin rooms/puzzle-lab/users/reports/settings, player routes) returned 200 |

Notable suites inside (2): `detective/validation` (5), `detective/casePack` (9), `detective/hybrid` (5),
`detective/hotspotGeometry` (6), `puzzle/engine` (coverage/area), `stories/settings` (8), `auth/permissions`
(5), `content` importer, `voice/iceServers`, `bakasa/api`.

## 2. Regression status of this session's changes

The changed frontend file (`src/pages/DetectiveSession.tsx`) is covered by checks 1–4 (it compiles, the suite
is green, the bundle builds, routes resolve). The five new answer widgets were **not** clicked through in a
browser — no Playwright harness exists and no browser session was used. Treat their runtime behaviour as
**code-reviewed, not UI-tested**.

## 3. Not applicable / not available

| Check | Reason |
| --- | --- |
| ESLint | no dependency and no config in the repo |
| Playwright E2E | not installed |
| RTL / LTR / mobile viewport tests | require the E2E harness above |
| SQL migration tests (`supabase/tests/*`) | no PostgreSQL server; no root to install one |
| Scoring concurrency (dblink) | same |
| RLS authorization tests | same |
| Android APK build | no JDK/Android SDK and no signing keystore in this environment |
| Production smoke tests | no deployment performed (see `DEPLOYMENT_REPORT.md`) |

## 4. Acceptance criteria from the brief

| Criterion | Status |
| --- | --- |
| No unauthorized score changes | **fix written, not deployed, not proven** |
| No duplicate scoring | **fix written, not deployed, not proven** |
| No cross-team data leaks | RLS verified read-only (PASS at policy level) |
| No answer-key leaks | staff-only tables verified; catalogue RPC filters `PUBLISHED` |
| No broken published cases | File Number 09 has 0 timeline events (published) → **FAIL** |
| No incomplete published stories | **NOT VERIFIED** |
| No invalid Bakasa word records | **NOT VERIFIED** (no validation query run against 611 rows) |
| No broken player workflows | routes 200; no interactive E2E |
| No critical console errors | **NOT VERIFIED** (no browser run) |
| No unresolved critical security findings | `apply_score` and the `0034` regression are unresolved **in production** |
