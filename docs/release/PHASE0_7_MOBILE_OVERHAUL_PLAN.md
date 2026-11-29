# Mobile Overhaul — separate integration plan

**Rule:** no unverified UI or Android work may be mixed into the database repair release
(Package A / Package B). This document inventories what exists and defines the only path by which
mobile work may reach `main`.

---

## 1. Inventory — what actually exists right now

Verified in this workspace at `b53e174`:

| Source of "Mobile Overhaul" work | Finding |
| --- | --- |
| Uncommitted working-tree changes | **None.** `git status` is clean (only untracked `.verify-tools/`, `backup/`, and the new report/package files) |
| `git stash list` | **Empty** |
| Other worktrees | **None** — `git worktree list` shows only this chat's worktree plus the bare repo |
| Branch `overhaul/security-increment-1` | **Identical to `main`** (0 unique commits, tip `7f1e472`) — it is not a pending mobile branch |
| Branch `fix/admin-dashboard-apk-routing` | 2 unmerged commits (`e1d4b43`, `188cbf2`) touching `src/App.tsx`, `src/lib/appVariant.ts`, `src/lib/appVariant.test.ts` — **superseded**, see §2 |
| Android source on `main` | Complete; all Android commits (`dfd55c5`, `c4806c1`, `77f8d40`, `2ee6d3e`, `0ec0e6d`, `3536861`) are already ancestors of `main` |
| Branch `freebuff-base` | Scaffold commit `0b88e57` ("Initial cloud project"), 80 commits behind, deletes the whole tree — **not** work to integrate; preserved only |

**Conclusion: there is no pending, uncommitted Mobile Overhaul work to preserve or integrate.**
The previously referenced `freebuff/6d6e50c4b44bec44416cd770` branch (named in
`docs/project-overhaul/PROGRESS.md`) does not exist in this repository, locally or on `origin`.

---

## 2. The only unmerged UI commits, and why they stay out

`fix/admin-dashboard-apk-routing` changes the landing paths:

```
defaultLandingPath:        admin → '/admin'   (instead of '/admin/stories' upstream)
defaultAuthenticatedPath:  user  → '/join'    admin → '/admin'
```

`main` already carries the **admin** intent via `94366cb` ("Ports the admin landing change from PR #16
onto current main **without reverting the Friends Zone home**"), which deliberately keeps players on `/`.
A merge dry-run against `b53e174` conflicts:

```
CONFLICT (content): Merge conflict in src/lib/appVariant.ts
```

Disposition: **do not merge, do not delete.** If the owner still wants players landing on `/join`, that
is a product decision and must be raised as its own one-line change on a fresh branch, with its own
review — not as a resurrected 61-commits-behind branch.

---

## 3. Pending mobile/responsive items that are *documented* but not coded

From `docs/project-overhaul/PROGRESS.md` (§ Next actions) and `RELEASE_NOTES.md` (§ Not included):

| Item | Type | Why it is not in this release |
| --- | --- | --- |
| Bundle splitting for the 921 kB entry chunk (`lazy()` routes) + before/after measurement | Performance / web | Changes rendering; needs measurement, not a DB release |
| Playwright + ESLint, route and RLS E2E | Test infrastructure | New dependency + new CI surface |
| Android **release** APK signing (`key.properties`, keystore) | Android release | Keystore must never be committed; owner must supply it |
| Bakasa word-library expansion (needs `bakasa_words.difficulty` + import RPC + UI) | Content + schema | Its own migration; would collide with the `0035–0040` batch |
| Detective Studio readiness/preview/pack import-export UI | Admin UI | Unverified UI |
| Detective content repair (File Number 09 timeline, empty drafts, Room 307 v1) | Content | Product decision |

Also relevant to Android but already shipped on `main`: the large-font sideways-scroll fix (`dfd55c5`)
and the `MainActivity` text-zoom clamp (max 115%).

---

## 4. Separate integration plan

**Branch:** `mobile/overhaul-increment-<n>` (created from `main` **after** `b53e174` is integrated).
Never rebase it onto `phase-0.5/*`; never mix it into `supabase/migrations/`.

**Gate 1 — scope:** each increment lists its files up front. If it touches `supabase/migrations/`,
it stops and becomes its own package with its own preconditions (it is no longer "UI work").

**Gate 2 — local verification:**
```sh
npx vitest run && npx tsc --noEmit && npm run build
```
plus a manual responsive check at 360×640, 390×844, 768×1024 and desktop, in both `ar` and `en`
(the repo ships Cairo/Baloo fonts and RTL layouts — RTL must be part of the check).

**Gate 3 — preview only:** publish with the existing `Cloudflare Pages Preview` workflow
(`workflow_dispatch`, `confirm_preview`), never the production workflow.

**Gate 4 — Android:** debug APKs come from `android-apk.yml` on `workflow_dispatch` (or the push to
`main`). Release APKs require the owner's keystore and are **out of scope** until provided.

**Gate 5 — merge:** only after Gates 1–4 pass, fast-forward/merge into `main` as its own reviewed PR.
A mobile increment must never ship in the same commit range as a database migration.

---

## 5. What must not happen

* Do not include any `src/`, `index.html`, `tailwind.config.js`, `android/` or `public/` change in the
  Package A / Package B deployment.
* Do not resurrect `fix/admin-dashboard-apk-routing` as a shortcut.
* Do not bundle the content/word-library work into a UI increment to "save a release".
