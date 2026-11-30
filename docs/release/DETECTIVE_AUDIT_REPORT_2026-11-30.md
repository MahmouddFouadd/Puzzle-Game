# Detective Mode & Evidence Visual Audit — Verification and Repair

**Date:** 2026-11-30
**Repository:** `MahmouddFouadd/Puzzle-Game`
**Branch:** `audit/detective-mode-e2e` (from `main` @ `149c79d`, which includes the merged `0059_detective_evidence_visual_audit_repair.sql`)
**Commit:** `92eef2c` (pushed)
**Scope:** Detective Mode end-to-end review, Evidence Visual Audit UI repair, publish-gate hardening, tests
**Production:** https://puzzle-game-652.pages.dev/admin/detective/audit (Supabase ref `zrbvgtqspekxrnnzegwh`) — **not verified from this environment; see §F**

---

## A. Executive summary

The Detective data model, RPCs, RLS and player pipeline are sound: the five audit objects exist with RLS, direct writes are revoked, both RPCs are `SECURITY DEFINER` with a fixed `search_path` and their own permission check, and every local SQL suite covering packs, hybrid play, Room 307 runtime, grading, payload gating and the audit RPC passes.

Two defects were serious enough to fix:

1. **Audit integrity (High):** staging a replacement scene image kept the previous review decisions, and `detective_audit_commit` records those decisions against the *new* image. One save could therefore assert “CORRECT” for art nobody had looked at. The workspace now clears every status when an image is staged and refuses to commit a replacement until every evidence item has a fresh decision.
2. **Publish gate (High):** `validate_detective_case` only checked that `x` and `y` were in `0..100`. A hotspot running past the right/bottom edge, or a 1×1 sliver, could be published into a playable case. Migration `0060` rejects both, with a SQL test that fails on the old function and passes on the new one.

Remaining content defects are data/visual, not code: the Room 307 `cctv` region is 65.5 × 42 (area 2751 > 2500) and is the single invalid region behind “12 evidence / 11 valid regions”; three published scenes have small overlapping hotspot pairs that can steal a tap. These are left for human visual correction — no coordinates were invented and no evidence was approved.

**Nothing was changed in Production, no migration was applied to Production, and no evidence was auto-approved.**

---

## B. Findings

### B1. Replacement image inherited old review decisions — **High** — fixed
- **Files:** `src/detective/EvidenceAuditEditor.tsx`, `src/detective/audit.ts`
- **Reproduction:** open a scene where every item is `CORRECT` → *Replace image* → pick a new file → the sidebar still shows all items green → commit. The RPC writes `image_path_at_review = new image` for the reviewed rows, so the overview counts them as reviewed against art that was never inspected.
- **Root cause:** `pickImage` only set `pending`; drafts and their statuses were untouched. `commitProblems` ignored the pending image entirely (its parameters were prefixed `_pendingImage`, `_currentImage`).
- **Fix:** new `resetReviewsForImage()` clears every status but keeps notes and coordinates; staging calls it and resets undo history. `commitProblems()` now takes the pending image and blocks the commit while any item is `UNREVIEWED`, with a bilingual message naming the remaining count. The dialog shows the block before saving.
- **Tests:** `audit.test.ts` → “clears every status and keeps the reviewer notes…”, “refuses an image replacement until every evidence item has a fresh decision”.
- **Residual risk (documented, not changed):** the RPC still trusts a client that sends a complete batch. A server-side completeness rule would need the whole 195-line function replaced; it is a recommended follow-up, not required to stop the accidental path.

### B2. Publish gate accepted unplayable geometry — **High** — fixed
- **Object:** `public.validate_detective_case(uuid)` (created in `0014`), used by `publish_detective_case`
- **Reproduction:** insert evidence at `x = 95, width = 10` (or `width = 1, height = 1`) on the latest version and call `validate_detective_case`; the errors array stayed empty, so the case could publish.
- **Root cause:** only `x`/`y` range was checked; `x + width`, `y + height` and a minimum tappable size were never validated. Table constraints allow `width` up to 100 and `> 0`, so both states are reachable.
- **Fix:** migration `0060_detective_publish_geometry_gate.sql` adds `hotspot_out_of_bounds` (`x+width > 100` or `y+height > 100`) and `hotspot_too_small` (`width < 2` or `height < 2`), keeping every existing rule, grants and the fixed `search_path`; a self-check asserts the function is still `SECURITY DEFINER` with `search_path=public`.
- **Deliberately not gated:** the audit’s “larger than 25 % / wider than 80 %” heuristic. It is a human-review signal, not proof of a defect, and hard-blocking it would also block legitimate wide objects. Recorded as a product decision.
- **Tests:** `supabase/tests/detective_visual_audit.sql` new “publish geometry gate” block — **red on the pre-0060 function** (`FAIL the publish gate accepted a hotspot past the right edge`) and **green after applying 0060**. All seven locally seeded cases still validate with `errors: []`.

### B3. Room 307 `cctv` region is out of policy — **Medium** — data, needs a human
- **Data:** `room-307`, scene position 3, evidence key `cctv` (“Corridor cameras”), local id `ae909243-715f-5fe9-af1f-03afffcbc623`, coordinates `x 0, y 0, w 65.5, h 42` → area 2751 > 2500.
- **Effect:** exactly the reported “12 evidence / 11 valid regions”. It is in bounds and not zero-sized, so `0060` does not (and should not) reject it.
- **Not fixed on purpose:** the correct box depends on what the artwork actually shows. No coordinates were guessed.
- **Action:** human visual correction in the audit workspace (procedure in §G).

### B4. Overview table conflated missing images with load errors — **Medium** — fixed
- **Files:** `src/detective/AuditCaseTable.tsx`
- **Defect:** the “Load errors” cell rendered `failed + missing_images`, so a case with two unset paths looked like two broken files. Correct/Corrected had no totals at all, although the RPC returns them.
- **Fix:** separate **Missing images** and **Load errors** columns (the latter only measured `probeImages` failures), new Correct/Corrected summary cards in both languages.
- **Tests:** `auditUi.test.tsx` asserts the header and both card labels (AR + EN).

### B5. No next/previous evidence navigation, no evidence search — **Medium** — fixed
- **File:** `src/detective/EvidenceAuditEditor.tsx`
- **Fix:** scene-local search over key, both titles and both descriptions (`filterEvidence`), Prev/Next buttons that step through the *filtered* list and disable at the ends (`neighbourId`). Reviewers no longer scroll a 12-item sidebar to compare adjacent clues.
- **Tests:** `audit.test.ts` → search and stepping cases.

### B6. Mouse wheel over the image hijacked page scroll — **Medium** — fixed
- **File:** `src/detective/EvidenceAuditEditor.tsx`
- **Defect:** any wheel event called `preventDefault()` — even at 100 % zoom, where it only zoomed a fitted image — so the page could not scroll past a full-width scene.
- **Fix:** zoom only with Ctrl/⌘ or when already zoomed (`scale > 1`); otherwise the event is left to the page.

### B7. Hotspots were not keyboard-selectable — **Medium** — fixed
- **File:** `src/detective/EvidenceAuditEditor.tsx`
- The overlays had `role="button"` and `tabIndex={0}` but no key handler. Enter/Space now selects the region, matching the accessible role.

### B8. Add/delete evidence was possible on a PUBLISHED case from the audit screen — **Medium** — fixed
- **Files:** `src/detective/EvidenceAuditEditor.tsx`, `src/pages/admin/DetectiveAuditCase.tsx`
- **Defect:** the audit workspace is a review tool, yet it could add or delete evidence rows on a live case, bypassing the case editor and the publish validator, with no audit row.
- **Fix:** the case page passes `published`; add/delete controls are hidden and replaced with a bilingual hint pointing to the case editor. Review/commit stays available (it is audited).
- **Not changed:** `detective_evidence_staff_all` (0012) still grants full write to `story.manage`, and `HotspotEditor` still writes evidence without an audit row. That is the documented RBAC design; changing it is a product decision, reported not silently altered.

### B9. Image probe could double-count a path — **Low** — fixed
- **File:** `src/detective/auditApi.ts`
- A timeout marks a path failed, then a late `onerror` could push it again. Failures are now de-duplicated before returning.

### B10. Stale error banner survived a successful reload — **Low** — fixed
- **File:** `src/pages/admin/DetectiveAuditCase.tsx`
- `load()` did not clear `error`, so a failed first load kept its banner after a successful retry. It is cleared at the start of each load.

### B11. Dead, incorrect `hasUnreviewed` — **Low** — fixed
- **File:** `src/detective/audit.ts`
- Unused helper compared reviews against an empty image path, so it reported every review as unreviewed. Removed rather than left as a trap.

### B12. Overlapping hotspot pairs in published content — **Low** — data, needs a human
| Case | Scene | Pair | Overlap |
|---|---|---|---|
| the-blue-ring-heist | 2 | `restorer_gloves` / `altered_manifest` | 7 × 3 |
| the-clock-that-stopped | 2 | `service_order` / `clock_service_key` | 5 × 5 |
| the-blue-moonflower-seed | 2 | `humidity_log` / `signed_transfer_slip` | 1 × 34 |

Tapping the shared area can select the wrong clue. Selectable in the audit UI, which already lists overlap issues; left for visual tuning.

### B13. Data integrity queries — no defects found locally
Against the full seeded local database: 0 evidence rows outside the latest version, 0 scenes without evidence, 0 blank scene paths, 0 duplicate `(scene, key)` pairs, 0 zero-size/out-of-bounds regions, 0 published cases with blank images, 0 cases failing the new publish gate.

---

## C. Case audit matrix

Production values cannot be read from this environment (no Supabase credentials, no admin session). The live figures in the brief (16 cases / 49 scenes / 147 evidence / 0 reviewed / 146 valid / 147 needs review) are **reported, not independently re-read**.

### C1. Locally verified (full seed chain, `detective_audit_overview()`)

| Case slug | Status | Scenes | Evidence | Valid | Invalid | Missing | Reviewed | Needs review |
|---|---|---|---|---|---|---|---|---|
| grading-contract-fixture | PUBLISHED | 1 | 3 | 3 | 0 | 0 | 0 | 3 |
| hybrid-mini-fixture | PUBLISHED | 1 | 3 | 3 | 0 | 0 | 0 | 3 |
| the-blue-ring-heist | PUBLISHED | 3 | 9 | 9 | 0 | 0 | 0 | 9 |
| the-clock-that-stopped | PUBLISHED | 3 | 9 | 9 | 0 | 0 | 0 | 9 |
| room-307 | PUBLISHED | 4 | 12 | 11 | **1** | 0 | 0 | 12 |
| the-missing-180 | PUBLISHED | 3 | 9 | 9 | 0 | 0 | 0 | 9 |
| the-blue-moonflower-seed | PUBLISHED | 3 | 9 | 9 | 0 | 0 | 0 | 9 |

Local seeds are a subset of Production (7 of 16), so the totals intentionally differ from the live report.

### C2. Production cases named in the brief

| Case | Read from Production? | Recommended action |
|---|---|---|
| The Midnight Blueprint | No access | Open in audit workspace; confirm scene images and regions; record decisions |
| Test | No access | Decide whether a test case should stay player-visible; archive if not, after approval |
| The Locked Room | No access | Visual pass over every region |
| The Missing Observatory Lens | No access | Visual pass; check image aspect ratios |
| The Last Train Compartment | No access | Visual pass |
| The Vanished Telegram | No access | Visual pass; check Arabic copy |
| The Sealed Manor | No access | Visual pass |
| The Last Painting | No access | Visual pass |
| File Number 09 | No access | Visual pass |
| The Last Night in Room 307 – Version 2 (`room-307`) | No access; values from live report | Correct `cctv` (see §G), then re-review all 12 |
| The Last Night in Room 307 (older version) | No access | Confirm it is the archived older version, not the live one |
| The Vanishing Blue Moonflower Seed | No access | Visual pass (one overlap pair) |
| The Blue Ring Heist | No access | Visual pass (one overlap pair) |
| The Clock That Stopped at 8:17 | No access | Visual pass (one overlap pair) |
| The Missing 180 | No access | Visual pass |
| The Missing Trophy | No access | Visual pass |

All 147 items remain **needs review**; no item was marked correct.

---

## D. Code changes

**Frontend**
- `src/detective/audit.ts` — `resetReviewsForImage`, `filterEvidence`, `neighbourId`; `commitProblems` now enforces the staged-image rule; removed `hasUnreviewed`.
- `src/detective/EvidenceAuditEditor.tsx` — status reset on stage, image-completeness block, evidence search, previous/next, wheel-scroll fix, keyboard selection, published gating for add/delete.
- `src/pages/admin/DetectiveAuditCase.tsx` — passes `published`, Correct/Corrected totals, clears stale errors on reload.
- `src/detective/AuditCaseTable.tsx` — Correct/Corrected cards, separate Missing images and Load errors columns.
- `src/detective/auditApi.ts` — de-duplicated probe failures; bilingual message for `audit_image_replacement_incomplete`.

**Database**
- `supabase/migrations/0060_detective_publish_geometry_gate.sql` — replaces `validate_detective_case` with `hotspot_out_of_bounds` and `hotspot_too_small`, preserving all existing rules, grants, `SECURITY DEFINER` and fixed `search_path`; idempotent (`create or replace`), self-checking.

**Tests**
- `src/detective/audit.test.ts` — +5 tests (reset semantics, replacement completeness, search, stepping, stale-after-replacement counters).
- `src/detective/auditUi.test.tsx` — Correct/Corrected cards, Missing images header.
- `supabase/tests/detective_visual_audit.sql` — publish-geometry-gate block.

No changes to `0056`, `0059`, migration history, RLS policies, role grants or published content.

---

## E. Test results

| Check | Command | Result |
|---|---|---|
| Unit/UI suite | `npx vitest run` | **32 files, 277 tests passed** (baseline was 272) |
| Types | `npx tsc --noEmit` | **passed**, no output |
| Production build | `npm run build` | **passed** (`built in 13.21s`; only the pre-existing chunk-size warning) |
| Migration chain | fresh DB, `0001` → `0060` | **all applied** |
| SQL — packs | `detective_case_packs` | **PASS**, 5 packs (room-307 score 335, etc.) |
| SQL — hybrid | `detective_hybrid` | passed (no error) |
| SQL — Room 307 runtime | `detective_room_307` | **PASS** (verdict 100/100, total 520) |
| SQL — grading / payload gating | `detective_grading_contract`, `detective_payload_gating` | passed (no error) |
| SQL — visual audit | `detective_visual_audit` | **PASS**, includes new gate block |
| Publish gate red/green | suite on 0059-only DB, then +0060 | **FAIL “accepted a hotspot past the right edge”** → **PASS** |
| All local cases validate | `validate_detective_case` for 7 cases | `errors: []` for every case |

Environment: local PostgreSQL 19 harness (CI uses PostgreSQL 16, Production 17). The concurrency suite needs `dblink` and could not connect locally (`could not establish connection`), so concurrent-admin behaviour is covered only by CI. Suites using `psql` variables also only run in CI.

---

## F. Production status

| Layer | Status |
|---|---|
| Locally verified | Code paths above, unit/UI tests, fresh 0001→0060 migration chain, six SQL suites, seeded-data queries |
| Verified in CI | **Yes** — “SQL tests (PostgreSQL 16)” run [46451872837](https://github.com/MahmouddFouadd/Puzzle-Game/actions/runs/46451872837) completed **success** on `92eef2c` |
| Verified in Production | **No.** No Supabase credentials, service-role key or admin session are available in this environment, so the page, its API calls and the database aggregates could not be exercised |
| Production data changed | **No.** No migration applied, no evidence edited, no review decision written |

### Manual production verification (for an authorized admin)
1. Open https://puzzle-game-652.pages.dev/admin/detective/audit, signed in with `story.manage`.
2. Confirm the cards read 16 cases / 49 scenes / 147 evidence / 0 reviewed / 146 valid / 147 needs review, and that no console or PostgREST error appears.
3. Open *The Last Night in Room 307 – Version 2*, scene 4 (“Corridor / cameras”), and confirm “Corridor cameras” is the only invalid region.
4. Fix it per §G, commit, reload: valid regions must become 147 and reviewed ≥ 1; the audit-history table must gain exactly one row.
5. Filter by PUBLISHED/DRAFT/ARCHIVED and by each review status; search a case, then a scene, then evidence.
6. Read-only SQL to identify the row (run as an admin in the SQL editor):
   ```sql
   select e.id, c.slug, s.position, e.evidence_key, e.internal_title,
          e.x, e.y, e.width, e.height, round(e.width * e.height, 1) as area
     from public.detective_evidence e
     join public.detective_scenes s on s.id = e.scene_id
     join public.detective_case_versions v on v.id = s.version_id
     join public.detective_cases c on c.id = v.case_id
    where c.slug = 'room-307'
      and (e.width * e.height > 2500 or e.width > 80 or e.height > 80
           or e.x + e.width > 100 or e.y + e.height > 100);
   ```

---

## G. Remaining manual work

1. **All 147 evidence items still need a human visual decision.** No automated process can prove a box highlights the right object; nothing was approved here.
2. **Room 307 `cctv`:** in the audit workspace, select the item, drag the handles until the box covers only the camera cluster, choose `CORRECTED`, add a short note, commit. Target is area ≤ 2500 and both sides ≤ 80. If the box already looked right to a human, `CORRECT` is the appropriate status — but that call belongs to the administrator, not this report.
3. **Three overlap pairs (B12):** nudge one box in each pair by a few percent so only one clue owns the shared edge.
4. **Image load errors:** the overview probes images in the browser; a full pass on the deployed origin is still needed to prove every `media/...` path resolves (local seeds report 0 missing, and the live report reported 0).
5. **Case-by-case pass** over the 16 production cases using the matrix in §C2.

---

## H. Pull request

- **Branch:** `audit/detective-mode-e2e`, commit `92eef2c`, pushed to GitHub.
- **Create link:** https://github.com/MahmouddFouadd/Puzzle-Game/pull/new/audit/detective-mode-e2e
- This environment has no GitHub credential that can open a pull request (only the platform-managed push). The branch and its CI result are ready; opening the PR needs one click on the link above, or the repository owner’s token.
- **Migration:** `0060_detective_publish_geometry_gate.sql` must be applied before the new frontend is expected to block invalid publishes; it is backwards compatible (it only adds errors) and does not alter existing published rows.
- **Deployment requirements:** apply `0060` through the normal migration pipeline, deploy the frontend, then run the manual checks in §F.
- **Screenshots:** none — this environment has no browser access to the authenticated admin app and no local Supabase instance, so UI changes were verified by unit render tests and the production build, not visually. The pull request therefore contains no fabricated screenshots.
- **No merge and no deploy** were performed.
