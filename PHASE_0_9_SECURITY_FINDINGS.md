# Phase 0.9 — Security Findings

**Branch:** `phase-0.9/engineering-remediation` @ `b53e174` (uncommitted)
**Scope:** dependency vulnerabilities, secret handling, redirect safety, Android signing, deployment surface.
**Nothing was deployed, migrated or published.**

---

## 1. React Router open redirect — GHSA-wrjc-x8rr-h8h6

### 1.1 The advisories

| Advisory | Severity | Range | Title |
| --- | --- | --- | --- |
| GHSA-wrjc-x8rr-h8h6 | moderate | `>=6.0.0 <7.18.0` | Open redirect via backslash in `<Link>` and `useNavigate` (bypass of CVE-2025-68470) |
| GHSA-337j-9hxr-rhxg | moderate | `>=6.4.0 <7.18.0` | Arbitrary constructor injection via `deserializeErrors()` in SSR hydration |

### 1.2 Installed version and patched version

* Installed at baseline: `react-router-dom@6.30.6` → `react-router@6.30.6`.
* `npm view react-router-dom@6 version` lists **6.30.6 as the newest 6.x**. The advisory range covers the entire 6.x line, so **no patch exists within 6.x**. `npm audit` reported `fixAvailable: {name: "react-router-dom", version: "7.18.7", isSemVerMajor: true}`.
* First patched release: **7.18.0**; installed: **7.18.7** (exact).

### 1.3 Vulnerable code path

`<Link to>` and `useNavigate()` resolve their target with the browser's URL parser after normalising `\` to `/`. A target such as `\evil.example` therefore becomes `//evil.example` — protocol-relative — and navigates off-origin. Reachable only when the target string is built from attacker-influenced data.

### 1.4 Actual reachability in this application (baseline)

Measured before the upgrade:

| Question | Finding |
| --- | --- |
| Any `navigate(` call with a user-supplied path? | **No.** 15 files call `useNavigate`; every target is a template literal with a **literal leading segment**: `/play/${r.id}`, `/detective/session/${id}`, `/detective/party/${party_id}`, `/detective/report/${sessionId}`, or a static string like `/detective`. |
| Any `?redirect=` / `returnTo` / `location.state` driven redirect? | **None.** `grep -rn "searchParams.get\|location.state\|returnTo\|redirect" src` → no hits. |
| Any `<Link to={…}>` from user data? | No — static nav tables, or ids appended to a static prefix. |
| Can a route parameter end up as a navigation target? | No: `useParams()` values are used for data lookups, never passed to `navigate` as the whole path. |

**Conclusion at baseline:** the advisory was **present but not exploitable** in this codebase, because a backslash inserted after `/play/` yields `/play/\evil.com`, which is not protocol-relative. The risk was latent — one future `navigate(location.searchParam)` would have made it live.

### 1.5 Authentication / admin / session impact

None observed. Route guards (`RequireAuth`, `RequirePlayer`), permission checks and session handling are independent of the redirect target; an off-origin redirect would have been a phishing vector, not an auth bypass. No token is placed in a URL anywhere in the client.

### 1.6 Fix applied

1. **Upgrade** to `react-router-dom@7.18.7` — the advisory is genuinely closed, not merely re-reported.
2. **Defence in depth:** `src/lib/safePath.ts` + `src/lib/safePath.test.ts`, applied at all 10 programmatic navigation sites across `CreateRoom`, `DetectiveCase`, `DetectiveParty`, `DetectiveReport`, `DetectiveSession`.

   `isSafeInternalPath()` accepts only origin-relative paths and rejects: absolute URLs, protocol-relative `//`, any backslash, control characters including NUL, `javascript:`/`data:`/`mailto:`, bare relative segments, leading/trailing whitespace, and `//` anywhere. `safeNav()` falls back to a caller-specified internal route and returns `false` instead of navigating.

3. **Regression tests (30 new):** 7 accepted paths (including an Arabic percent-encoded route), 19 rejected destinations (including `/\\evil.example`, `\\\\evil.example`, `/detective\\..\\..\\evil.example`, `JavaScript:` mixed case, trailing NUL), double-slash cases, non-string inputs, and `safeNav` behaviour proving `evil.example` never reaches the navigation API.

### 1.7 Breaking changes evaluated

`react-router-dom@7` is a compatibility re-export of `react-router`. The declarative API set this app uses is unchanged. v7 requires React ≥18 and Node ≥20 (this repo: React 18.3.1, Node 24 in the sandbox, Node 22 in CI). Nothing uses `json`/`defer`/`useNavigation`/data routers. Verified: 178 unit tests, `tsc`, and the production build all pass.

### 1.8 Residual risk

Medium-low. The library is patched; the guard is unit-tested; **neither was exercised in a browser**. Deep links, browser history (`replace: true`), RTL layout routes and the `*` fallback need one manual pass (smoke test R1–R3).

---

## 2. Build-time `tar` chain — 13 advisories

| Item | Detail |
| --- | --- |
| Chain | `@capacitor/cli@6.2.3 → tar@6.2.1` (also `rimraf → glob → minimatch`) |
| Worst advisories | critical GHSA-23hp-3jrh-7fpw (decompression/parse DoS), high GHSA-34x7-hfp2-rc4v (hardlink path traversal), high GHSA-8qq5-rm4j-mr97 (symlink poisoning), high GHSA-r292-9mhp-454m (stack overflow), plus 9 more |
| Exposure | **Build-time only.** The CLI is not bundled into `dist`; nothing in `src/` imports it. Exploitation requires extracting an attacker-controlled tarball — i.e. a compromised npm registry or a malicious native-platform template. |
| Fix | (a) `@capacitor/cli` moved from `dependencies` to `devDependencies` — it is a build tool and was incorrectly in the production graph; (b) `overrides: { "tar": "^7.5.21" }` → resolves **tar 7.5.24**. |
| Verification | `npm ls tar` → `tar@7.5.24`; a real `tar.extract({file, cwd})` — the exact call made by `@capacitor/cli/dist/util/template.js:9` — extracted a tarball successfully (`EXTRACT_OK hi`); full install/test/build green. |
| Residual | The override crosses a major version. Only `extract()` is exercised; `cap add <platform>` template unpacking is **not** exercised (this repo commits `android/` and never adds a platform). Capacitor core stays on v6, so Android compatibility is unaffected. |

---

## 3. Remaining npm audit findings

### 3.1 Production surface (`npm audit --omit=dev`) — 2 moderate

| Package | Advisory | Path | Real exposure |
| --- | --- | --- | --- |
| `uuid` | GHSA-w5hq-g745-h8pq — missing buffer bounds check in v3/v5/v6 **when a `buf` argument is provided** | `exceljs@4.4.0 → uuid@8.3.2` | **None practical.** exceljs calls `uuid.v4()` with no buffer; the affected branch is unreachable from this codebase. Reached only when an admin exports a report. |
| `exceljs` | inherits the above | direct dependency | as above |

**Mitigation:** none applied. The only offered fix is `exceljs@3.4.0` — a **downgrade** with breaking API changes to the admin report export.

**Acceptance required:** accept `uuid`/`exceljs` as-is (recommended — unreachable code path, admin-only feature), or schedule an exceljs replacement. Do not run `npm audit fix --force`.

### 3.2 Development toolchain (full `npm audit`) — 12 total

| Severity | Package | Notes |
| --- | --- | --- |
| critical | `vitest`, `tinypool` | Prototype-pollution → RCE via worker options, and arbitrary file read **when the Vitest UI server is listening**. CI runs `vitest run` headless; the UI server is never started. Dev machines only. |
| high | `vite` | Dev-server path traversal in optimised-deps `.map`; `launch-editor` NTLM hash disclosure on Windows. Dev server only; not shipped. |
| moderate | `vite-node`, `@vitest/mocker`, `esbuild` | Dev server / test runner. |
| moderate | `glob`, `minimatch`, `rimraf`, `@capacitor/cli` | Transitive under the CLI; tooling only. |

**Why not fixed here:** every remedy is a major upgrade of the test runner and bundler — the tools that gate every other check. Doing that in the same change as the router major and a migration fix would make a failure impossible to attribute. **Recommendation:** a separate change that upgrades `vitest` 2 → 3 and `vite` 5 → 7 and re-runs the full suite.

**Acceptance required:** maintainers accept dev-only exposure for now (recommended), or approve a dedicated toolchain-upgrade task.

---

## 4. Secret handling

| Check | Method | Result |
| --- | --- | --- |
| Signing material ever committed | `git log --all --diff-filter=A --name-only` filtered for `*.jks`, `*.keystore`, `*.p12`, `*.pfx`, `key.properties`, `google-services.json` | **NONE** |
| Env files tracked | `git ls-files \| grep .env` | only `.env.example` (placeholders) |
| Live tokens in tracked files | `git grep -lIE 'eyJ…\|sbp_…\|sk-…\|BEGIN … PRIVATE KEY'` | **no hits** |
| `service_role` references | `git grep -lI service_role` | `supabase/migrations/0011_content_studio.sql` (grant), `supabase/tests/stub_supabase_schemas.sql` (test stub). No client code |
| Client bundle | `grep -r service_role dist` (Phase 0.8) | none |
| `.gitignore` rules | `git check-ignore` over 19 paths | 18 ignored, `.env.example` visible by design |

**No rotation is required** — nothing was found. If a keystore is ever committed, treat it as burned: create a new key, upload the new APK, and keep the old one only to sign upgrades for existing installs.

---

## 5. Android signing posture

* Release signing reads `ANDROID_KEYSTORE_PATH`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD` from the environment; **no path is configured when they are absent**, so a release build is unsigned rather than silently signed with a debug key.
* The release workflow validates the keystore with `keytool` before building and uploads only an artifact (30-day retention); it never publishes to a store.
* `.gitignore` now covers `*.jks`, `*.keystore`, `*.p12`, `*.pfx`, `key.properties`, `android/key.properties`, `android/app/*.jks|*.keystore|*.p12|*.pfx`.
* **Not verified:** whether the four secrets exist in the GitHub repository (`ANDROID_*`). They cannot be read from here, and no APK was built, signed or published.

---

## 6. Deployment surface

| Question | Answer |
| --- | --- |
| Production trigger | `push` to `refs/heads/main`, plus `workflow_dispatch` requiring `confirm_production == "PUBLISH PRODUCTION"`. Job guard also requires `github.ref == 'refs/heads/main'`. **Unmodified in Phase 0.9.** |
| Can a fork or tag deploy? | No — no `pull_request` trigger; tags are not in `branches`; the ref guard blocks a tag dispatch. |
| Concurrent deploys | `concurrency: cloudflare-pages-production-${{ github.ref }}`, `cancel-in-progress: false` → serialized. |
| Staging path | **new**: `.github/workflows/cloudflare-pages-staging.yml`, `workflow_dispatch` only, skipped on `refs/heads/main`, deploys `--branch=staging`, reads only `STAGING_*` secrets, `environment: staging`. It cannot publish production. YAML parsed cleanly. |
| Mutable action tags on the production path | Still `actions/checkout@v4`, `setup-node@v4`, `cloudflare/wrangler-action@v3`. `wrangler-action@v3` receives `CLOUDFLARE_API_TOKEN`. **Flagged, not changed** — pinning alters the release path and needs approval. |
| Rollback | Documented and practical (`docs/release/PHASE0_8_DEPLOYMENT_RUNBOOK.md` §5); never rehearsed. |
| Secrets required (names only) | `VITE_SUPABASE_URL`, `VITE_SUPABASE_ANON_KEY`, `CLOUDFLARE_API_TOKEN`; staging adds `STAGING_VITE_SUPABASE_URL`, `STAGING_VITE_SUPABASE_ANON_KEY`. |

---

## 7. Security-classified summary

| Item | Status |
| --- | --- |
| React Router open redirect | **FIXED AND VERIFIED** |
| `tar` critical/high chain | **FIXED AND VERIFIED** |
| `uuid`/`exceljs` moderate (production) | **REQUIRES APPROVAL** (accept) |
| `vitest`/`vite`/`esbuild` dev-only | **REQUIRES APPROVAL** (separate upgrade) |
| Secret material in repo/history | **NONE FOUND** |
| Keystore ignore rules | **FIXED AND VERIFIED** |
| Redirect guard + tests | **FIXED AND VERIFIED** |
| Pages rollback documented | **FIXED** (unrehearsed) |
| Production workflow actions pinning | **REQUIRES APPROVAL** |
| Staging isolation workflow | **PREPARED, NOT DEPLOYED** |
| PITR / backup capability | **REQUIRES USER ACTION** |
