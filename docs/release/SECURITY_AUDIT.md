# Security audit

## Fixed in this release
| # | Finding | Severity | Fix |
| --- | --- | --- | --- |
| S1 | Dev toolchain: `vitest`/`tinypool` prototype-pollution → RCE gadgets, `@vitest/mocker` path traversal (critical); `vite` dev-server path traversal / `fs.deny` bypass, `esbuild` dev-server CORS (high) | Critical/High (dev-only, not shipped) | `vite` 5 → 6.4.6, `vitest` 2 → 4.1.12 (`7676340`) |
| S2 | `0041` upload policy's `..` guard never matched (`'\\.\\.'` under standard_conforming_strings) | Low (no traversal reachable) | `0042` uses `strpos(name,'..') = 0`; regression test |

## Verified (no change needed)
- **Secrets:** no `.env`, keystore, `.jks`, `.pem`, private key, service-role JWT, `sb_secret_`, GitHub or AWS token in tracked files or in any commit on any branch (`git log --all -G` scan). Only `.env.example` is tracked. `.gitignore` covers env files, signing material, build output, backups, archives.
- **Public key in production bundle:** the Supabase URL + anon key are embedded, as designed for a browser client. No service-role key in the bundle.
- **Upload validation (Detective uploader):** MIME allowlist (png/jpeg/webp), 5 MB limit (client + bucket), extension derived from MIME, content-addressed `<sha256>.<ext>` keys, file name never reaches the key, cross-case refusal; enforced server-side by `0041`/`0042` RLS. 18 RLS assertions as admin/player/anon.
- **Open-redirect:** `safeNav` rejects off-origin, protocol-relative and `javascript:` destinations (30 tests); react-router upgraded to 7.x for GHSA-wrjc-x8rr-h8h6.
- **Authorization:** admin routes wrapped in `RequireAuth` with per-route permissions; unauthenticated `/admin` redirects to `/login` (verified in browser at 4 viewports × 2 languages). Real enforcement is RLS + `has_permission()`.
- **`apply_score` hole** (any signed-in user could move any team's score): fixed by `0038` — **not yet live** (see DATABASE_AUDIT).
- **TRUNCATE grants:** `0039` revokes; 172 → 0 verified by `run_migration_checks.sh`.
- **GitHub Actions:** all workflows use `permissions: contents: read`; production deploy guarded to `refs/heads/main`.

## Open
| # | Item | Severity | Needed |
| --- | --- | --- | --- |
| O1 | `apply_score` authorization and Detective scoring integrity fixes are in the repo but **not in production** | High | Apply Package B (owner, with DB access) |
| O2 | `uuid` (via `exceljs`) moderate advisory, prod dependency; vulnerable path (`buf` argument) not used | Moderate | Written acceptance (H4) or replace `exceljs` |
| O3 | `@capacitor/cli` → `glob`/`minimatch`/`rimraf` moderate (dev-only) | Moderate | Capacitor 8 migration (breaking, Android) |
| O4 | `cloudflare/wrangler-action@v3` mutable tag holds the Cloudflare token | Medium | Owner approval to pin by SHA (H5) |
| O5 | Rate limiting other than the room PIN limiter (5 tries / 10 min) was not reviewed in depth this session | Unknown | Review Supabase Auth rate limits in the dashboard |

No exposed credential was found, so no rotation is required.
