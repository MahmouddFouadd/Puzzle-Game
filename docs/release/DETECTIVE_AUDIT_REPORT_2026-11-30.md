# Detective Mode & Evidence Visual Audit — Verification and Repair

**Date:** 2026-11-30
**Repository:** `MahmouddFouadd/Puzzle-Game`
**Branch:** `audit/detective-mode-e2e` (from `main` @ `149c79d`, which includes the merged `0059_detective_evidence_visual_audit_repair.sql`)
**Commit:** branch head on `audit/detective-mode-e2e`, pushed with this report (the SQL workflow runs on every push; see §H)
**Scope:** Detective Mode end-to-end review, Evidence Visual Audit UI repair, publish-gate hardening, tests
**Production:** https://puzzle-game-652.pages.dev/admin/detective/audit (Supabase ref `zrbvgtqspekxrnnzegwh`) — **not verified from this environment; see §F**

---

## A. Executive summary

The Detective data model, RPCs, RLS and player pipeline are sound: the five audit objects exist with RLS, direct writes are revoked, both RPCs are `SECURITY DEFINER` with a fixed `search_path` and their own permission check, and every local SQL suite covering packs, hybrid play, Room 307 runtime, grading, payload gating and the audit RPC passes.

Six defects were serious enough to fix, two of them found only in the final review of the first implementation:

1. **Audit integrity, client (High):** staging a replacement scene image kept the previous review decisions, and `detective_audit_commit` records those decisions against the *new* image. One save could therefore assert “CORRECT” for art nobody had looked at. The workspace now clears every status when an image is staged and refuses to commit a replacement until every evidence item has a fresh decision.
2. **Audit integrity, server (High):** the guarantee above lived only in the browser. `detective_audit_commit` (0059) still stamped *any* partial batch with the new image and left the omitted rows merely stale, so a stale client, a script or a crafted request could still launder approvals onto unreviewed art. Migration `0061` re-creates the RPC unchanged except for one guard: an image replacement must carry a decision for every evidence item on the scene, checked before the scene row is written. The UI's existing `audit_image_replacement_incomplete` message was previously unreachable; it is now the error the server returns.
3. **Publish gate (High):** `validate_detective_case` only checked that `x` and `y` were in `0..100`. A hotspot running past the right/bottom edge, or a 1×1 sliver, could be published into a playable case. Migration `0060` rejects both, with a SQL test that fails on the old function and passes on the new one.
4. **Tolerance drift (Low):** the editor and the commit RPC accept a right/bottom edge up to `100.001` (float-noise tolerance); the first draft of `0060` rejected anything above `100`. Aligned to `100.001` so the gate is never stricter than the two paths that produce the value.
5. **0029 validator silently dropped (High, found in final review):** the first `0060` replaced `validate_detective_case` with a reduced 0014-style body, removing `duplicate_evidence_keys`, `unreachable_evidence`, `lab_evidence_not_in_case`, `lab_result_missing`, `broken_confrontation_reference`, `invalid_verdict_criteria`, `verdict_evidence_not_in_case`, `verdict_timeline_unknown_event` and both translation warnings — and narrowing the original hotspot rule. `0060` now restores the complete 0029 function verbatim and appends the two geometry checks; a self-check lists every preserved code, and the SQL suite triggers each one.
6. **Duplicate evidence id in a “complete” batch (High, found in final review):** `0061` compared the scene's evidence count with `COUNT(DISTINCT evidence_id)`, so `[E1, E2, E2]` satisfied it and then applied `E2` twice (ending in a misleading `duplicate: true` rollback). The RPC now compares the JSON array length with the distinct non-null ids and raises `audit_items_duplicate` before the scene is locked, so nothing is written.

Remaining content defects are data/visual, not code: the Room 307 `cctv` region is 65.5 × 42 (area 2751 > 2500) and is the single invalid region behind “12 evidence / 11 valid regions”; three published scenes have small overlapping hotspot pairs that can steal a tap. These are left for human visual correction — no coordinates were invented and no evidence was approved.

**Nothing was changed in Production, no migration was applied to Production, and no evidence was auto-approved.**

---

## B. Findings

### B1. Replacement image inherited old review decisions — **High** — fixed
- **Files:** `src/detective/EvidenceAuditEditor.tsx`, `src/detective/audit.ts`
- **Reproduction:** open a scene where every item is `CORRECT` → *Replace image* → pick a new file → the sidebar still shows all items green → commit. The RPC writes `image_path_at_review = new image` for the reviewed rows, so the overview counts them as reviewed against art that was never inspected.
- **Root cause:** `pickImage` only set `pending`; drafts and their statuses were untouched. `commitProblems` ignored the pending image entirely (its parameters were prefixed `_pendingImage`, `_currentImage`).
- **Fix:** new `resetReviewsForImage()` clears every status but keeps notes and coordinates; staging calls it and resets undo history. `commitProblems()` now takes the pending image and blocks the commit while any item is `UNREVIEWED`, with a bilingual message naming the remaining count. The dialog shows the block before saving.
- **Tests:** `audit.test.ts` → “clears every status and keeps the reviewer notes…”, “refuses an image replacement until every evidence item has a fresh decision”, and the commit payload now asserted to contain every scene item with the old image path.
- **Server-side enforcement — `0061_detective_audit_image_replacement_completeness.sql` (added during this review):** 0059 writes review rows as `image_path_at_review = p_image_path` whenever the same call changes the scene image. A partial batch therefore recorded “reviewed against the new art” for rows nobody re-checked, while the rows left out went stale. `0061` re-creates `detective_audit_commit` unchanged except for two guards. Immediately after the payload-shape check, and before the scene row is locked, it requires the JSON array length to equal the number of distinct non-null `evidence_id`s; a repeated or null id raises `audit_items_duplicate`. Then, after image-path validation and **before** `update public.detective_scenes`, an image replacement requires the scene's evidence count to equal the number of distinct ids; a partial batch raises `audit_image_replacement_incomplete`. Both refusals write nothing: image, coordinates, reviews, audit rows and batch row stay untouched. A non-image commit keeps the old contract (send only the items reviewed). Grants, `SECURITY DEFINER`, fixed `search_path` and the function comment are re-asserted, and the self-check proves both guards are present and `anon` still cannot execute.
- **Duplicate-id regression test:** a payload containing E1, E2 and a repeated E2 is refused with `audit_items_duplicate`, and the test asserts the scene image, both hotspot coordinates, and the review/audit/batch counts are byte-identical after the refusal. On the previous `0061` this test fails with “a payload with a duplicate evidence id was accepted”.
- **Why it could not stay client-only:** the audit workspace is not the only caller shape the RPC accepts, and the DB is the trust boundary. The error string already existed in `auditApi.ts`, which shows the original design expected this rule server-side.
- **Rollout coupling:** the frontend must be live before `0061`, because an old editor sends only re-approved items when replacing an image. Those saves now fail cleanly (no partial write) rather than silently laundering reviews; that is the intended failure mode during the deploy window.

### B2. Publish gate accepted unplayable geometry — **High** — fixed
- **Object:** `public.validate_detective_case(uuid)` (created in `0014`), used by `publish_detective_case`
- **Reproduction:** insert evidence at `x = 95, width = 10` (or `width = 1, height = 1`) on the latest version and call `validate_detective_case`; the errors array stayed empty, so the case could publish.
- **Root cause:** only `x`/`y` range was checked; `x + width`, `y + height` and a minimum tappable size were never validated. Table constraints allow `width` up to 100 and `> 0`, so both states are reachable.
- **Fix:** migration `0060_detective_publish_geometry_gate.sql` restores the **complete 0029 validator verbatim** (every hybrid reference check, the duplicate-key check, the original `invalid_hotspot_coordinates` rule and both translation warnings) and appends `hotspot_out_of_bounds` (`x+width > 100.001` or `y+height > 100.001`) and `hotspot_too_small` (`width < 2` or `height < 2`). It preserves grants and the fixed `search_path`; a self-check fails the migration if any of the ten 0029 codes or either geometry code is missing from the deployed body, or if the function loses `SECURITY DEFINER`, its `search_path`, or gains `anon` access. The `100.001` threshold is deliberate: it is the tolerance the commit RPC (`> 100.001`) and `validateRect` already use, so a value those accept cannot be rejected only at publish time.
- **Deliberately not gated:** the audit’s “larger than 25 % / wider than 80 %” heuristic. It is a human-review signal, not proof of a defect, and hard-blocking it would also block legitimate wide objects. Recorded as a product decision.
- **Compatibility with existing published cases:** the function is invoked only by `publish_detective_case` (the admin UI has no validation-preview call), so applying `0060` does not re-validate, modify or unpublish anything. A live case keeps serving players; the new errors can only appear if someone re-publishes that case. The preflight in §I lists every latest-version row the gate would reject so that can be handled knowingly. All seven locally seeded published cases still validate with `errors: []`.
- **Tests:** `supabase/tests/detective_visual_audit.sql` has two blocks. The “publish geometry gate” block is **red on the pre-0060 function** (`FAIL the publish gate accepted a hotspot past the right edge`) and green after 0060; it pins the boundaries (`2×2` and `100.001` accepted; `1.999` wide and `100.002` rejected; bottom edge rejected) and proves the validator is read-only. The “0029 hybrid validator regressions” block builds a clean hybrid fixture (baseline `errors: []`, `warnings: []`) and then triggers every restored rule one at a time: duplicate evidence keys, unreachable unlock rule, foreign lab evidence, missing lab Arabic result, broken confrontation reference, invalid verdict criteria, foreign verdict key evidence, unknown verdict timeline event, both translation warnings (as warnings, not errors), and 0029's own `invalid_hotspot_coordinates` alongside the new `hotspot_out_of_bounds`. Against the previous reduced 0060 it fails at `FAIL 0029 duplicate_evidence_keys was dropped`; with the restored function it passes and the fixture returns to a clean baseline.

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
- `src/detective/auditApi.ts` — de-duplicated probe failures; bilingual messages for `audit_image_replacement_incomplete` and the new `audit_items_duplicate`.

**Database**
- `supabase/migrations/0060_detective_publish_geometry_gate.sql` — the complete 0029 validator verbatim plus `hotspot_out_of_bounds` and `hotspot_too_small`; preserves grants, `SECURITY DEFINER` and fixed `search_path`; idempotent (`create or replace`), self-checking (including every 0029 code).
- `supabase/migrations/0061_detective_audit_image_replacement_completeness.sql` — the 0059 body plus a duplicate-id guard (before any lock/write) and the image-completeness guard; idempotent, self-checking, re-asserts grants.
- Neither migration contains a top-level `insert`, `update`, `delete`, `alter table`, `drop` or `truncate`: they only replace two function bodies. The DML inside `detective_audit_commit` runs when an admin commits an audit, not when the migration is applied.

**Tests**
- `src/detective/audit.test.ts` — +5 tests (reset semantics, replacement completeness, search, stepping, stale-after-replacement counters), plus boundary assertions for `validateRect` (`2`, `1.999`, `100.001`, `100.002`), the full commit payload, and `neighbourId` when the selection is filtered out.
- `src/detective/auditUi.test.tsx` — Correct/Corrected cards, Missing images header.
- `supabase/tests/detective_visual_audit.sql` — publish-geometry-gate block extended with boundaries and a read-only assertion; a new 0029-regression block triggers every hybrid validator rule and both translation warnings; a partial image replacement must fail with `audit_image_replacement_incomplete` and leave the image, coordinates and the full-row digests of the review, audit and batch tables untouched; a complete payload with a duplicated id must fail with `audit_items_duplicate` and reproduce the same digests exactly; a payload whose array length and distinct-id count both match the scene but which includes an evidence id from another scene must fail with `audit_evidence_not_found`, with the image, all four coordinates and the same three digests unchanged; a complete replacement must review all items; an out-of-band image change must make every review stale; the pre-existing atomicity test sends a complete batch so it still exercises the out-of-bounds rollback rather than the completeness error.

No changes to `0056`, `0059`, migration history, RLS policies, role grants or published content.

---

## E. Test results

| Check | Command | Result |
|---|---|---|
| Unit/UI suite | `npx vitest run` | **32 files, 277 tests passed** (baseline was 272; new assertions extend existing cases) |
| Types | `npx tsc --noEmit` | **passed**, no output |
| Production build | `npm run build` | **passed** (`built in 24.60s`; only the pre-existing chunk-size warning) |
| Migration chain | fresh DB, `0001` → `0061` | **all applied** |
| Migration idempotency | 0060 and 0061 re-applied twice to a seeded DB | **both succeeded**, data unchanged |
| SQL — packs | `detective_case_packs` | **PASS**, 5 packs (room-307 score 335, etc.) |
| SQL — hybrid | `detective_hybrid` | passed (no error) |
| SQL — Room 307 runtime | `detective_room_307` | **PASS** (verdict 100/100, total 520) |
| SQL — grading / payload gating | `detective_grading_contract`, `detective_payload_gating` | passed (no error) |
| SQL — visual audit | `detective_visual_audit` | **PASS**, includes gate, completeness, staleness and access-control blocks |
| Publish gate red/green | suite on 0059-only DB, then +0060 | **FAIL “accepted a hotspot past the right edge”** → **PASS** |
| Completeness red/green | new suite on 0060-only DB, then +0061 | **FAIL “a partial image replacement was accepted”** → **PASS** |
| 0029-regression red/green | suite with the previous reduced 0060, then the restored 0060 | **FAIL “0029 duplicate_evidence_keys was dropped”** → **PASS** (all ten rules exercised) |
| Duplicate-id red/green | suite with the previous 0061, then the new 0061 | **FAIL “a payload with a duplicate evidence id was accepted”** → **PASS**, full-row digests unchanged |
| Cross-scene id red/green | suite on 0061 with only `e.scene_id = p_scene` removed from the lookup | **FAIL “an evidence id from another scene was accepted”** → **PASS** (`audit_evidence_not_found`, image/coordinates/digests unchanged) |
| All local cases validate | `validate_detective_case` for 7 cases after 0060+0061 | `errors: []`, `warnings: []` for every case |

Environment: local PostgreSQL 19 harness (CI uses PostgreSQL 16, Production 17). The concurrency suite needs `dblink` and could not connect locally (`could not establish connection`), so concurrent-admin behaviour is covered only by CI. Suites using `psql` variables also only run in CI.

---

## F. Production status

| Layer | Status |
|---|---|
| Locally verified | Code paths above, unit/UI tests, fresh 0001→0061 migration chain, six SQL suites, seeded-data queries |
| Verified in CI | **Yes, for the previous head** — “SQL tests (PostgreSQL 16)” run [46451872837](https://github.com/MahmouddFouadd/Puzzle-Game/actions/runs/46451872837) succeeded on `92eef2c`; the workflow re-runs on the review commit (§H) |
| Verified in Production | **No.** No Supabase credentials, service-role key or admin session are available in this environment, so the page, its API calls and the database aggregates could not be exercised |
| Production data changed | **No.** No migration applied, no evidence edited, no review decision written |

### Manual production verification (for an authorized admin)

Do the migration separately, following §I: preflight first, frontend second, then `0060` and `0061`, then the post-check.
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
- **Migrations:** two forward migrations, in this order after the frontend is live: `0060_detective_publish_geometry_gate.sql`, then `0061_detective_audit_image_replacement_completeness.sql`. `0060` only adds errors on publish, so it is backwards compatible and alters no row. `0061` is frontend-coupled: it rejects the partial image-replacement batches an older editor could send, so deploying it before the frontend would make those specific saves fail (safely, with no partial write).
- **Deployment requirements:** run the §I preflight, record its output, deploy the frontend, apply both migrations through the normal pipeline, run the §I post-check, then run the manual checks in §F. Do not re-publish a case until any §I preflight row is fixed by a human.
- **Screenshots:** none — this environment has no browser access to the authenticated admin app and no local Supabase instance, so UI changes were verified by unit render tests and the production build, not visually. The pull request therefore contains no fabricated screenshots.
- **No merge and no deploy** were performed.

---

## I. Production preflight, migration and post-check

Nothing in this section has been run against Production. Both migrations are function-only, so the risk is not data loss but a re-publish being blocked by a legacy region; the preflight makes that visible *before* anyone applies anything.

### I1. Read-only preflight (run in the Supabase SQL editor, before `0060`)

```sql
-- 1. Migration history and what is already applied.
select version, name
  from supabase_migrations.schema_migrations
 where version like '0060%' or version like '0061%';

select version, name
  from supabase_migrations.schema_migrations
 order by version desc
 limit 5;

-- 2. Latest-version hotspots the new gate would reject on the next publish.
--    These rows stay live and untouched; they only block a future re-publish until a human fixes them.
with latest as (
  select v.id as version_id, v.case_id
    from public.detective_case_versions v
   where v.version_number = (
     select max(x.version_number) from public.detective_case_versions x where x.case_id = v.case_id)
)
select c.slug, c.status, s.position, e.evidence_key, e.internal_title,
       e.x, e.y, e.width, e.height,
       round(e.x + e.width, 3)  as right_edge,
       round(e.y + e.height, 3) as bottom_edge,
       round(e.width * e.height, 1) as area,
       concat_ws(', ',
         case when e.x + e.width > 100.001 or e.y + e.height > 100.001
              then 'hotspot_out_of_bounds' end,
         case when e.width < 2 or e.height < 2
              then 'hotspot_too_small' end) as new_gate_errors
  from public.detective_evidence e
  join public.detective_scenes s on s.id = e.scene_id
  join latest l on l.version_id = s.version_id
  join public.detective_cases c on c.id = l.case_id
 where e.x + e.width > 100.001 or e.y + e.height > 100.001
    or e.width < 2 or e.height < 2
 order by c.slug, s.position, e.evidence_key;

-- 3. Baseline counts and digests. The post-check must return exactly these values.
select (select count(*) from public.detective_cases)            as cases,
       (select count(*) from public.detective_case_versions)    as versions,
       (select count(*) from public.detective_scenes)           as scenes,
       (select count(*) from public.detective_evidence)         as evidence,
       (select count(*) from public.detective_evidence_reviews) as reviews,
       (select count(*) from public.detective_audit_batches)    as batches,
       (select md5(string_agg(id::text || ':' || x::text || ',' || y::text || ',' ||
                             width::text || ',' || height::text, '|' order by id))
          from public.detective_evidence)                       as evidence_geometry_md5,
       (select md5(string_agg(id::text || ':' || image_path, '|' order by id))
          from public.detective_scenes)                         as scene_images_md5;

-- 4. Function posture before the change (both RPCs must be SECURITY DEFINER, fixed search_path).
select p.proname, p.prosecdef, p.proconfig,
       has_function_privilege('anon', p.oid, 'EXECUTE') as anon_can_execute
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
 where n.nspname = 'public'
   and p.proname in ('validate_detective_case', 'detective_audit_commit');

-- 5. Case status mix, so a later change is attributable.
select status, count(*) from public.detective_cases group by 1 order by 1;
```

Record the output, especially every row from query 2 and the two digests from query 3. Query 2 is expected to contain the Room 307 `cctv` region only if Production matches local seeds; any extra row must be reviewed by a human before a re-publish, not silently accepted.

### I2. Execution procedure

1. Run §I1 and save the output. Do **not** continue if query 1 already lists `0060` or `0061`. **Stop and review with the owner if query 2 returns rows** — they do not block the migration, but they will block the next re-publish of those cases.
2. Deploy the frontend (merge + Pages build) and confirm the audit workspace loads. This must precede `0061`: the new completeness rule rejects the partial replacements an older editor can send.
3. Apply `0060_detective_publish_geometry_gate.sql` through the normal migration pipeline. It is one `CREATE OR REPLACE FUNCTION`; no data is read or written.
4. Apply `0061_detective_audit_image_replacement_completeness.sql` the same way. It replaces `detective_audit_commit` and self-checks the guard and grants.
5. Run §I3. Do not re-publish any detective case until every query-2 row has been fixed and visually confirmed.
6. If a step fails, do **not** retry blindly: `0060` and `0061` are idempotent, but a failure after `0060` should be diagnosed before applying `0061`.

### I3. Post-migration verification (read-only)

```sql
-- 1. Both migrations applied.
select version, name
  from supabase_migrations.schema_migrations
 where version like '0060%' or version like '0061%'
 order by version;

-- 2. The deployed bodies carry the new rules.
select position('hotspot_out_of_bounds' in
         pg_get_functiondef('public.validate_detective_case(uuid)'::regprocedure)) > 0 as gate_present,
       position('audit_image_replacement_incomplete' in
         pg_get_functiondef('public.detective_audit_commit(uuid,uuid,uuid,text,jsonb)'::regprocedure)) > 0 as completeness_present;

-- 3. Posture: SECURITY DEFINER, fixed search_path, anon cannot execute.
select p.proname, p.prosecdef, p.proconfig,
       has_function_privilege('anon', p.oid, 'EXECUTE') as anon_can_execute
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
 where n.nspname = 'public'
   and p.proname in ('validate_detective_case', 'detective_audit_commit');

-- 4. Data unchanged: these must equal the §I1 query-3 output exactly.
select (select count(*) from public.detective_cases)            as cases,
       (select count(*) from public.detective_case_versions)    as versions,
       (select count(*) from public.detective_scenes)           as scenes,
       (select count(*) from public.detective_evidence)         as evidence,
       (select count(*) from public.detective_evidence_reviews) as reviews,
       (select count(*) from public.detective_audit_batches)    as batches,
       (select md5(string_agg(id::text || ':' || x::text || ',' || y::text || ',' ||
                             width::text || ',' || height::text, '|' order by id))
          from public.detective_evidence)                       as evidence_geometry_md5,
       (select md5(string_agg(id::text || ':' || image_path, '|' order by id))
          from public.detective_scenes)                         as scene_images_md5;

-- 5. Optional: confirm a published case still validates for an authorized admin.
--    Replace the UUID with the account you use for /admin/detective/audit (read-only: the
--    function is STABLE and writes nothing).
select set_config('app.uid', '00000000-0000-0000-0000-000000000000', false);
select c.slug, public.validate_detective_case(c.id) -> 'errors' as errors
  from public.detective_cases c
 where c.status = 'PUBLISHED'
 order by c.slug;
```

Expected: `gate_present` and `completeness_present` are both `true`; `anon_can_execute` is `false` for both; query 4 matches the preflight digests; query 5 returns `[]` for cases that were clean before (and the same `hotspot_out_of_bounds` / `hotspot_too_small` entries, if any, that §I1 query 2 predicted).

### I4. Rollback

Both changes are reversible without data loss by re-applying the earlier function bodies: `0014_detective_publish_validator.sql` for `validate_detective_case`, `0059_detective_evidence_visual_audit_repair.sql` for `detective_audit_commit`. Do not revert to “fix” a blocked publish — revert only if the new gate itself misbehaves, because reverting reopens the integrity hole and the geometry gate.

