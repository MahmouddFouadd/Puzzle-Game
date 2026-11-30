# Detective Mode — Production Release Report

## Release

| Item | Value |
| --- | --- |
| Repository | `MahmouddFouadd/Puzzle-Game` (branch `main`) |
| Repair commit | `1c59665` — "Repair Detective Mode content, images and interrogation for every case" |
| Merge with upstream `main` | `5e8e3a5` (fast merge, no conflicts; upstream had the `imageUrl` refactor from PR #31) |
| Push | accepted, `ef23767..5e8e3a5  HEAD -> main` |
| Files in the repair commit | 60 (5 migrations, 1 gate suite, `run_all.sh`, 53 image files) |
| CI | the workflows for `5e8e3a5` were triggered on push ("SQL tests (PostgreSQL 16)", "Build Android APKs (debug)", and the Pages deployment). The Pages build it produced is live; the SQL/APK job results were **not** read back in this session |
| Database | content applied directly to production `zrbvgtqspekxrnnzegwh` before the push |

## Live verification (HTTP, 2026-11-30)

| URL | Result |
| --- | --- |
| `https://puzzle-game-652.pages.dev/detective` | 200 |
| `https://puzzle-game-652.pages.dev/media/detective/the-missing-observatory-lens-mx0byx21/cover.jpg` | 200, `image/jpeg`, 162 097 bytes |
| `https://puzzle-game.pages.dev/media/detective/the-missing-observatory-lens-mx0byx21/cover.jpg` | 200 |
| `https://puzzle-game-652.pages.dev/media/detective/the-locked-room-mwyz1ypv/cover-locked-library.jpg` | 200, `image/jpeg`, 128 029 bytes |
| `https://puzzle-game-652.pages.dev/media/detective/the-missing-observatory-lens-mx0byx21/suspects/hala-mansour.jpg` | 200, `image/jpeg`, 62 396 bytes |
| All published suspect portraits | **37 of 37 returned 200 + image/jpeg** (0 failures) |

Path resolution confirmed in source: `src/detective/imageUrl.ts` maps a relative
database path to `/<path>` on the same origin, which is why the committed
`public/media/detective/…` files are served directly by the site.

## Status

**COMPLETE AND PUBLISHED** for the twelve published investigations: their content
is live, gate-clean and the new images are reachable over HTTP on both Pages
domains. **COMPLETE BUT NOT PUBLISHED** for the locked room and the observatory
draft. Database content changes take effect without a redeploy because the app
reads them at runtime.

## Not verified in this session

* No investigation was played through in the browser (no start-to-finish run, no
  verdict submission, no interrogation screen interaction).
* The SQL-tests and APK workflow conclusions for `5e8e3a5` were not read back;
  only the resulting live site and its assets were checked with HTTP.
* `src/` unit tests and `npm run build` were not run locally after the merge.
