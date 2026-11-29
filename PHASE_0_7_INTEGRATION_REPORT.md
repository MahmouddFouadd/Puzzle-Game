# Phase 0.7 — Canonical Branch Integration & Release Preparation

**Repository:** `MahmouddFouadd/Puzzle-Game`
**Date:** 2026-11-29
**Mode:** integration into a **local** `main` + full re-verification + release packaging.
**Not performed:** production migration, deployment, push, force-push, branch deletion, history rewrite.

---

## 0. Headline

| Item | Value |
| --- | --- |
| **Integrated `main` SHA (local)** | **`b53e17470c6643b9563d15bd2485edca2e4806a9`** |
| Integrated `main` tree | `64cd8bfa274aca6cf53e7a978ada01429b383a91` |
| **Remote `origin/main` (unchanged)** | **`7f1e472db2d70c8d48f0394593617f35592dfb95`** |
| Integration method | `git merge --ff-only` — **fast-forward, no merge commit, no rewrite** |
| Files changed by the integration | 6 (`+704 / −3`) |
| Verification re-run on the integrated SHA | **all green** |
| Production migrations applied | **none** |
| Deployments performed | **none** |

**⚠ One deliberate deviation, explained in §3:** the fast-forward was completed **locally** and the push to
`origin/main` was **withheld**, because `.github/workflows/cloudflare-pages-production.yml` triggers on
`push: branches: [main]` and would have deployed the web app to **Cloudflare Pages production**
immediately. Your instruction was to stop before deployment, so the push is the single approval gate below.

---

## 1. Backup — created and verified

Directory: `backup/phase0.7-20261129T111113Z/`

| Artifact | Size | Verification |
| --- | --- | --- |
| `all-refs.bundle` | 39 MB | `git bundle verify` → **"The bundle records a complete history"**; `list-heads` shows every local branch, remote branch and snapshot ref |
| `workspace-source.tar.gz` | 31 MB | 615 entries; extracted to `/tmp` and byte-compared against the live `0040` migration and the Phase 0.6 report — identical |
| `verify-tools.tar.gz` | 139 MB | all verification tooling, scripts and logs (PostgREST binary, SQL/HTTP logs) |
| `GIT_STATE.txt` | — | HEAD, branch, worktree list, stashes, every ref with subject |
| `refs-before.txt` / `status-before.txt` | — | full ref list and the complete untracked-file list before any change |
| `GIT_STATE_AFTER_INTEGRATION.txt` | — | post-integration refs, tree, ancestry |
| `SHA256SUMS` | — | checksums of all three archives |

``` 
680ccee5166dfc936b1fc31d3b74be18ef11c7cf48f9f616e5b9c67b3a2dda2d  all-refs.bundle
ac934be2cf81ff767c5c81d2d71141a0eac16cea6d1964cec773ac6aa7514ace  verify-tools.tar.gz
14fc823d62d27a6b216534265857c9f6363aaa9c9d57ccf1623ef115dfa9377d  workspace-source.tar.gz
```

Excluded from the archives as **rebuildable** (not user work): `node_modules/`, `dist/`,
`.verify-tools/mamba/` (package cache), `.verify-tools/pg/` and `.verify-tools/pgdata/` (toolchain and
scratch cluster). Everything else — all source, docs, workflows, migrations, and every untracked file —
is inside the source archive.

---

## 2. Git state and ancestry verification

### 2.1 State before integration

```
HEAD                                   b53e174  (branch phase-0.6/integration-verify)
origin/main                            7f1e472
origin/phase-0.5/sql-harness-repair    b53e174
working tree                           clean (only untracked .verify-tools/, report, backup/)
stashes                                none
worktrees                              this one + the bare repo only
```

### 2.2 Remote re-fetched immediately before integrating

```sh
git fetch origin '+refs/heads/*:refs/remotes/origin/*' --prune
```

| Check | Result |
| --- | --- |
| `origin/main` still `7f1e472` (expected ancestor) | **yes** |
| `origin/phase-0.5/sql-harness-repair` still `b53e174` | **yes** |
| `git merge-base --is-ancestor origin/main origin/phase-0.5/...` | **yes** |
| Divergence `origin/main...origin/phase-0.5/...` | **0 behind / 4 ahead** — no divergence, no stop condition |
| GitHub API `GET /branches/main` | `7f1e472db2…` (independent server-side confirmation) |
| GitHub API `GET /branches/phase-0.5/sql-harness-repair` | `b53e17470c…` |

### 2.3 Integration performed

```sh
git switch -c main origin/main        # main @ 7f1e472
git merge --ff-only b53e17470c6643b9563d15bd2485edca2e4806a9
# Fast-forward
#  6 files changed, 704 insertions(+), 3 deletions(-)
#  create mode 100644 .github/workflows/sql-tests.yml
#  create mode 100644 supabase/migrations/0040_room_member_rejoin_fix.sql
```

Post-conditions verified:

| Check | Result |
| --- | --- |
| `main` HEAD | `b53e174` |
| `main^{tree}` == `origin/phase-0.5/...^{tree}` | **identical** (`64cd8bfa…`) |
| Old `main` (`7f1e472`) is an ancestor | **yes** |
| Merge commit created | **no** — pure fast-forward |
| History rewritten | **no** |
| `origin/main` | still `7f1e472` (not pushed) |

```
* b53e174 ci(sql): let the dblink suites authenticate inside the service container
* beebcd4 fix(sql): repair room member rejoin and enforce strict CI
* 6beffe9 ci(sql): gate both official SQL stages on PostgreSQL 16
* 04de710 test(sql): repair the official harness and cover same-key concurrency
* 7f1e472 feat(security): harden Detective scoring, apply_score, and case assets
```

---

## 3. Why the push is withheld (the one open gate)

```yaml
# .github/workflows/cloudflare-pages-production.yml
on:
  push:
    branches: [main]
...
  - name: Deploy to Cloudflare Pages production
    uses: cloudflare/wrangler-action@v3
    with:
      command: pages deploy dist --project-name=puzzle-game --branch=main
```

`android-apk.yml` likewise triggers on `push: branches: [main]`.

Therefore **any** push to `main` is a production deployment of the web app. Phase 0.6 forbade deploys and
Phase 0.7 says "stop before Production migration execution or deployment", so the push was not performed.

**Exact command that completes the integration, once approved:**

```sh
git push origin main      # b53e174 → origin/main; fast-forward, no force
```

There is no safe way to push `main` without deploying while those triggers exist, and editing workflow
triggers to dodge a deploy would be an unrequested change to release infrastructure — so that decision is
left to you.

---

## 4. Verification re-run against the integrated SHA

Everything below was executed **after** the fast-forward, on working tree `b53e174`
(`git rev-parse HEAD` echoed at the start of each run).

### 4.1 SQL — Stage 1

```
STAGE1_EXIT=0
8/8 general suites ran: lifecycle_and_security, rules_overrides, rules_frozen_when_published,
                        rooms_lifecycle, game_engine, content_import_security,
                        player_hosted_rooms, voice_chat_policies
assertions 129 ok + 5 PASS = 134          (gate ≥ 130)
expected denials 31                       (gate ≥ 25)
unexpected ERROR lines 0 · FAIL lines 0 · skip notices 0
```

### 4.2 SQL — Stage 2 (same database)

```
STAGE2_EXIT=0
4/4 Detective suites: detective_case_packs, detective_hybrid, detective_room_307, detective_concurrency
assertions 14 ok + 16 PASS = 30           (gate ≥ 28)
concurrency evidence 10/10 expected lines present
```

### 4.3 All 7 CI audit gates

```
expected denial errors: 31
stage1_assertions=134 stage2_assertions=30
AUDIT_STATUS=0
```

(Gates replicated exactly from the workflow's "Audit the logs" step: non-empty logs, no unexpected
`ERROR`, ≥25 denials, no `FAIL`, no skips, all 12 suites present, 10 concurrency evidence lines, ≥130/≥28
assertions.)

### 4.4 PostgREST JWT scenarios

Real PostgREST 12.2.3, HS256 JWTs, real RLS, rebuilt database from the integrated migrations.

```
SUMMARY total=38 passed=38 failed=0
```

Covering: anon/no-`sub`/blank-name rejection; room creation (open, admin-controlled, PIN); new member
join; reconnect (single row, name refreshed, `joined_at` preserved, profile refreshed); second-user
isolation; foreign PATCH 0 rows; `room_secrets` hidden; pending join + pending rejoin; PIN bad/good/
reconnect; 5-failure rate limit → `too_many_attempts`; `not_found`; `closed`; `rejected`.
`authenticated` TRUNCATE tables after 0039: **0 of 86**.

### 4.5 Frontend

```
vitest run    : 21 files, 148 tests, 0 failed
tsc --noEmit  : exit 0
npm run build : exit 0   (chunk-size warning only: index 921 kB / exceljs 938 kB)
```

### 4.6 GitHub Actions — exact integrated SHA

| Field | Value |
| --- | --- |
| Workflow | `SQL tests (PostgreSQL 16)` |
| Head SHA | **`b53e17470c6643b9563d15bd2485edca2e4806a9`** (== integrated `main`) |
| Run | `46249842027`, attempt 1, run #2 |
| Conclusion | **success** |
| Steps | **14/14 success** (Stage 1, dblink preflight, Stage 2, log audit, redaction, artifact upload) |
| Window | 09:56:30Z → 09:57:01Z |

Because the integration is a fast-forward, the integrated SHA **is** the already-verified CI SHA — no new
run is needed to know the result for this tree. A new run will appear only when the push lands (it will
also fire the Android debug-APK workflow and the Cloudflare production deploy).

---

## 5. Migration deployment packages

Prepared as separate, independently approvable packages. **Nothing applied.**

* **Package A — [`docs/release/PHASE0_7_PACKAGE_A.md`](docs/release/PHASE0_7_PACKAGE_A.md)**
  `0040_room_member_rejoin_fix.sql` — one function, fixes the live reconnect failure.
  Preconditions (6), exact order, before/after assertions (7), body capture + membership export,
  rollback via re-applying `0032`, expected impact (no schema/data/client change).
* **Package B — [`docs/release/PHASE0_7_PACKAGE_B.md`](docs/release/PHASE0_7_PACKAGE_B.md)**
  `0035 → 0036 → 0037 → 0038 → 0039` — order fixed; **`0036` and `0037` must ship in the same batch**.
  Preconditions (10), per-migration before/after assertions, function/table/storage/ACL backups, reverse
  rollback with explicit "do not re-grant `EXECUTE` on `apply_score`" and "do not drop the bucket" warnings,
  and a per-migration impact table.
* **Mobile Overhaul plan — [`docs/release/PHASE0_7_MOBILE_OVERHAUL_PLAN.md`](docs/release/PHASE0_7_MOBILE_OVERHAUL_PLAN.md)**

### Package summary

| | Package A | Package B |
| --- | --- | --- |
| Files | `0040` | `0035, 0036, 0037, 0038, 0039` |
| Risk | Low | Medium |
| Idempotent | Yes | `0035/0036/0038/0039` yes; **`0037` no** (apply once) |
| Backups | function body + membership CSV | 6 function bodies + 2 table exports + bucket/policy/ACL dumps |
| Rollback | re-apply `0032` (seconds) | reverse order, restore captured bodies, drop constraint |
| Downtime | none | none; brief `ACCESS EXCLUSIVE` on a ~49-row table for `0037` |

Order: **Package A first** (independent, fixes a P1), then Package B.

---

## 6. Mobile Overhaul — separated, nothing mixed in

* **No uncommitted Mobile Overhaul changes exist** in this workspace: clean working tree, empty stash
  list, single worktree. There is nothing to lose and nothing to carry over.
* `overhaul/security-increment-1` is **identical to `main`** — 0 unique commits. Preserved, not merged.
* `fix/admin-dashboard-apk-routing` (2 commits) is **superseded** by `94366cb` and **conflicts** in
  `src/lib/appVariant.ts`. Preserved, not merged, not deleted.
* `freebuff-base` is a scaffold commit (`0b88e57`) that deletes the tree. Preserved, untouched.
* All Android/UI code on `main` is unchanged by this integration: the 6 files are 1 workflow, 1 migration
  and 4 test files. **Zero `src/`, `android/`, `public/` or config changes.**
* The separate plan defines branch naming, the five gates (scope → local verify → preview-only deploy →
  Android artifacts → own PR) and the hard rule that a mobile increment never shares a release with a
  migration.

---

## 7. Remaining blockers

| # | Blocker | Owner action |
| --- | --- | --- |
| B1 | `origin/main` still `7f1e472` — push withheld because it triggers a production deploy | Approve the push (§8 A1) or decouple deploy from push |
| B2 | Production `join_room` is broken (P1) until Package A is applied | Approve A2 |
| B3 | `0035–0039` undeployed; `0036`/`0037` coupled | Approve A3 |
| B4 | `detective.manage` vs `story.manage` policy decision (0035) | Answer the open question |
| B5 | Android **release** signing keystore absent (by design) | Provide keystore out-of-band when release builds are wanted |
| B6 | SQL harness re-grants `ALL` (incl. TRUNCATE), masking 0039 inside the suite run | Optional harness fix, not a product bug |
| B7 | `fix/admin-dashboard-apk-routing` disposition undecided | Keep (recommended) or close later |

---

## 8. Exact approvals required

| ID | Approval | Effect if granted | Effect if withheld |
| --- | --- | --- | --- |
| **A1** | Push `main` → `b53e174` (`git push origin main`) | Repo `main` matches the verified tree; **deploys Cloudflare Pages production** and builds Android debug APKs | Remote `main` stays `7f1e472`; local `main` already verified |
| **A2** | Apply **Package A** (`0040`) to production | Returning members can join again | P1 defect stays live |
| **A3** | Apply **Package B** (`0035–0039`) after A | Scoring integrity, submissions uniqueness, `apply_score` authorization, TRUNCATE revocation, case-asset uploads | Findings F2–F6 of Phase 0.6 remain open |
| **A4** | Decide `fix/admin-dashboard-apk-routing` | — | Branch kept as-is (no risk) |
| **A5** | Answer the `detective.manage` policy question | Unblocks B4 | 0035 stays as written (`story.manage`) |

A1 and A2/A3 are independent: the database repair does **not** require the code push, and the push does
**not** apply any migration.

---

## 9. What was not done

* No push, no force-push, no history rewrite, no branch deleted or renamed.
* No production migration applied; no production database queried.
* No deployment; the Cloudflare production workflow was not triggered.
* No staging of the new report/package files — they remain **untracked**, so the integrated `main` tree
  is exactly `b53e174`'s tree (`64cd8bfa…`). Commit them separately if you want them on `main`.
* No cleanup of `freebuff-base`, `phase-0.6/integration-verify`, `.verify-tools/` or `backup/`.

## 10. Reproduction

```sh
# integration (already done locally)
git switch -c main origin/main && git merge --ff-only b53e174

# verification
sh supabase/tests/run_all.sh ci_test
sh supabase/tests/run_detective.sh ci_test
bash .verify-tools/audit.sh
node .verify-tools/http_tests.mjs
npx vitest run && npx tsc --noEmit && npm run build

# backup verification
git bundle verify backup/phase0.7-20261129T111113Z/all-refs.bundle
(cd backup/phase0.7-20261129T111113Z && sha256sum -c SHA256SUMS)
```
