# Branch inventory — 2026-11-29

Captured after `git fetch --all --prune --tags`. Ahead/behind are relative to `origin/main` @ `7f1e472`.
Tags: **none**. GitHub releases: **none**. Remote: `origin` → `github.com/MahmouddFouadd/Puzzle-Game` (only remote).

| Branch | HEAD | Last commit (UTC) | Ahead | Behind | Unique work | Status |
| --- | --- | --- | --- | --- | --- | --- |
| `main` | `7f1e472` | 2026-11-28 22:28 | 0 | 0 | Production baseline (deployed, verified byte-identical — see DEPLOYMENT_REPORT) | Baseline |
| `overhaul/security-increment-1` | `7f1e472` | 2026-11-28 22:28 | 0 | 0 | None — same commit as `main` | Already incorporated |
| `ccr-62950cb5-i5oqn9` | `e8c72e6` | 2026-11-27 17:23 | 0 | 7 | None — PRs #4–#24 merged | Already incorporated |
| `feature/content-studio` | `0542080` | 2026-11-24 22:31 | 0 | 66 | None — PRs #1, #2 merged | Already incorporated |
| `feature/detective-mode` | `e554fd6` | 2026-11-25 21:40 | 0 | 60 | None — PR #3 merged | Already incorporated |
| `fix/admin-dashboard-apk-routing` | `188cbf2` | 2026-11-27 11:33 | 2 | 61 | Admin APK lands on `/admin` dashboard (3 files). PR #16 closed unmerged | **Superseded** by `94366cb` (PR #17) in `main`: `defaultLandingPath('admin') === '/admin'` and the index route renders `Dashboard`. Not merged — merging would revert `main`'s player landing (`/`) back to `/join` |
| `phase-0.5/sql-harness-repair` | `b53e174` | 2026-11-29 09:56 | 4 | 0 | SQL harness repair, `0040` room_members rejoin fix (`column "id"` bug), strict SQL CI | Integrated (fast-forward) |
| `shared/development` | `55d5c4e` | 2026-11-29 12:16 | 6 | 0 | Phases 0.6–0.9: react-router 7, `safeNav`, `.gitignore`, `version.properties`, `0036` grading fix, privilege tests, staging workflow, reports | Integrated (fast-forward) |
| `phase-0.9.1/detective-asset-uploader` | `4db18e4` | 2026-11-29 12:47 | 7 | 0 | Detective Studio asset uploader, `0041`, asset-policy SQL suite | Integrated (fast-forward) — newest tip |
| `ccr-1f8985e2-ivloi8` (this session) | see BRANCH_MERGE_REPORT | 2026-11-29 | 9+ | 0 | Integration branch | Integration branch |

Ancestry (verified with `git merge-base --is-ancestor`):
`main` ⊂ `phase-0.5/sql-harness-repair` ⊂ `shared/development` ⊂ `phase-0.9.1/detective-asset-uploader` — a single linear chain, no divergence, no conflicts.

`docs/development/ACCOUNT_1_HANDOFF.md` mentions a `phase-0.9/engineering-remediation` branch. **It does not exist on the remote**; its content is contained in `shared/development` (`8a85467`).

Pull requests: 24 total, all closed; 23 merged, #16 closed unmerged (superseded, above). No open PRs before this release.
