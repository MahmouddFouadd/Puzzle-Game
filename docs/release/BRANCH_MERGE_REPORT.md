# Branch merge report

Integration branch: `ccr-1f8985e2-ivloi8`, created from `origin/main` @ `7f1e472`.

## Strategy
Every branch with unique work is on one linear chain, so integration was a single **fast-forward**
(`git merge --ff-only origin/phase-0.9.1/detective-asset-uploader`) — no conflict resolution, no
history rewriting, every original commit SHA preserved. Then two remediation commits and the
release reports were added on top.

## Matrix

| Branch | HEAD | Unique work | Integration status | Resulting commit |
| --- | --- | --- | --- | --- |
| `main` | `7f1e472` | baseline | base | `7f1e472` |
| `overhaul/security-increment-1` | `7f1e472` | none | already in `main` | `7f1e472` |
| `ccr-62950cb5-i5oqn9` | `e8c72e6` | none | already in `main` (PR #24) | `f0b1f58` |
| `feature/content-studio` | `0542080` | none | already in `main` (PR #2) | merged 2026-11-24 |
| `feature/detective-mode` | `e554fd6` | none | already in `main` (PR #3) | merged 2026-11-25 |
| `fix/admin-dashboard-apk-routing` | `188cbf2` | admin APK → dashboard | **superseded**, preserved, not merged | equivalent behaviour in `94366cb` |
| `phase-0.5/sql-harness-repair` | `b53e174` | 4 commits | fast-forwarded | `b53e174` |
| `shared/development` | `55d5c4e` | 6 commits | fast-forwarded | `55d5c4e` |
| `phase-0.9.1/detective-asset-uploader` | `4db18e4` | 7 commits | fast-forwarded | `4db18e4` |

## Commits added in this release (on top of `4db18e4`)
1. `7676340` chore(deps): vite 6.4.6 / vitest 4.1.12 — clears dev-only critical + high advisories.
2. `e54b640` fix(sql): `0042` makes the case-asset `..` guard effective, + regression test.
3. docs(release): these reports.

No branch was deleted, reset or force-pushed. All source branches remain at the HEADs recorded in BRANCH_INVENTORY.md.

## Not merged into `main`
See DEPLOYMENT_REPORT.md §3: `main` is the production auto-deploy trigger, and this code depends on
database migrations that are not applied in production. The integration is delivered as a draft PR.
