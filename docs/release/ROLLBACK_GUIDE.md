# Rollback guide

## Recovery references
| Reference | Value |
| --- | --- |
| Production commit (known good) | `7f1e472db2d70c8d48f0394593617f35592dfb95` (`main`, live bundle `index-BgyEwh0T.js`) |
| Pre-release branch heads | listed in BRANCH_INVENTORY.md; all branches preserved, nothing deleted or rewritten |
| Git bundle (all refs) | created and verified in the session scratchpad (`puzzle-game-all-2026-11-29.bundle`). Ephemeral — the GitHub refs above are the durable recovery point |

## Frontend (Cloudflare Pages)
- Fastest: Cloudflare dashboard → Pages → `puzzle-game` → Deployments → previous deployment → **Rollback**.
- Via Git (no force-push): `git revert -m 1 <merge-commit>` on a branch, PR into `main`; the workflow redeploys.
- Or dispatch `cloudflare-pages-production.yml` on a `main` that points at the known-good tree.

## Database
Migrations are forward-only. Do **not** drop tables or reset the database.
- Every pending migration (`0035`–`0042`) documents its own rollback SQL in its header; `0042`'s rollback is re-running `0041`'s policy block.
- Package B rollback procedure and "before" snapshots: `docs/release/PHASE0_7_PACKAGE_B.md`, runbook `PHASE0_8_DEPLOYMENT_RUNBOOK.md`.
- Never delete the `detective-case-assets` bucket row (may cascade to objects).
- For data loss, restore from PITR / backup (confirm availability **before** applying anything — H2).

## Android
APKs are versioned by `android/version.properties`; keep previous signed artifacts. Never reuse a `versionCode`.
