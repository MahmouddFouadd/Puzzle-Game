# Detective Mode — Comprehensive Visual Audit and Repair

**Date:** 2026-11-30  
**Branch:** `audit/detective-mode-comprehensive-repair` (rebased directly onto current `main` at `e870b5c`)  
**Base:** current `main` after PR #33 (`e870b5c`, “Audit/detective mode e2e (#33)”).  
**Repository:** `MahmouddFouadd/Puzzle-Game`  
**Production audit UI:** https://puzzle-game-652.pages.dev/admin/detective/audit  
**Production data:** owner-reported snapshot of 2026-11-30. This environment has no Production database session, so the counts below are accepted as reported, not re-queried here.

PR #33 was merged into `main` as `e870b5c`. Its migrations `0060_detective_publish_geometry_gate.sql` and `0061_detective_audit_image_replacement_completeness.sql` are therefore already part of the base and are already applied to Production. They are not new changes in this PR. The branch was rebased from the pre-merge PR #33 head onto `e870b5c`, so PR #34 contains only the comprehensive-repair work described here.

## A. Executive summary

This branch adds the missing **overlap-risk analysis**, exposes it inside the scene audit workspace, and corrects one hotspot whose defect was established from the actual Production image rather than from seed assumptions.

Delivered:

1. **Reusable overlap engine** (`src/detective/overlapAnalysis.ts`) with intersection width/height/area, smaller-area denominator, percentage, IoU, touch-only exclusion, configurable thresholds (30/20/10) and stable evidence-id pairs.
2. **Admin overlap panel** (`src/detective/OverlapRiskPanel.tsx`) in the evidence audit editor. Every intersecting pair is listed by severity; selecting either name is a reliable way to reach a hotspot that sits under another. The selected record now shows its stable `evidence_key` and UUID.
3. **Register of all 14 reported Production pairs** (`docs/release/detective-overlap-register.json`), with a test that requires all 14 exactly once and re-derives every severity from the shared threshold policy.
4. **Room 307 CCTV correction** (`0063_detective_room307_cctv_geometry.sql`). The Production image was fetched read-only and is byte-identical to the inspected repository image (`sha256 b4270c38…`). The old `0,0,65.5,42` box clips the right monitor column and bottom row; the verified box is `0,0,72,44`. Seed pack and seed SQL were aligned so a fresh environment cannot reintroduce the old box.
5. **Advisory close-up warning** (`0062_detective_missing_zoom_warning.sql`). Adds `missing_zoom_image` as a warning while preserving the complete 0060 validator verbatim. It cannot block publishing.
6. **Regression coverage** for overlap metrics/boundaries/ordering, the 14-pair register, Arabic/English panel output, Room 307 CCTV coverage and neighbour isolation.

Not delivered, deliberately:

- **None of the 14 overlap pairs was moved.** Their live coordinates and image paths are not available in this environment, and repository seeds do not match Production geometry (for example, the Midnight Blueprint seed does not reproduce the reported 44.11% pair). Changing them from percentages alone would be guessing, which the brief forbids. They remain explicit manual-review tasks with owner SQL in §K.
- **Two edge-touching records could not be inspected**: `sealed_crate` (The Last Painting) and `dust_tracks` (The Sealed Manor) have no scene asset or seed coordinates in this repository. They are listed as manual review, not assumed defective.
- **The historical MD5 discrepancy is not reconciled.** Exact reconciliation is impossible without the original baseline dump or a complete write log. The most plausible cause is now identified: the legacy case editor and hotspot editor write scene images and geometry directly, outside `detective_audit_commit`, so those changes leave no batch/review record. Row counts cannot prove values are unchanged.
- **No Production migration was executed.** All SQL below is for the owner to apply through the normal pipeline after review.
- **No visual browser session was run** in this cloud environment, so layout at mobile widths was not exercised. Responsive CSS and existing transform tests were reviewed; this is stated as unverified, not as passing.

## B. Existing implementation — findings

### B1. Audit data flow

`src/detective/audit.ts` keeps the audit pure and testable:

- `validateRect`, `MIN_SIZE` and the `100.001` edge tolerance.
- `containBox`, `imageToClient`, `clientToImage`, `pointerToPercent`, `clampView` for image-space/client-space conversion.
- `auditScene`, review statuses, change construction and commit payloads.
- Existing tests already pin normalization, boundaries, aspect-ratio containment and zoom/pan round trips.

`src/detective/EvidenceAuditEditor.tsx` renders the scene at its natural aspect ratio, overlays absolute percentage boxes, supports zoom/pan/drag/resize, keeps a scene-local search and prev/next navigation, stages images, resets reviews on replacement, and submits through `detective_audit_commit`.

### B2. Existing server protections

Migrations 0059–0061 are intact and inherited from current `main`:

- `detective_audit_commit` and `validate_detective_case` are `SECURITY DEFINER` with `search_path = public`; `anon` has no EXECUTE.
- Direct writes to audit tables are revoked; authenticated staff have read-only access where intended.
- 0061 rejects duplicate evidence ids, partial image replacements, cross-scene evidence ids and stale writes atomically.
- 0060 preserves the complete 0029 validator and adds out-of-bounds and sub-2% geometry checks.

`0060` and `0061` were merged through PR #33 and are already applied to Production; this PR does not modify either file. `0062` does **not** replace 0061. It replaces only `validate_detective_case`; a body diff against 0060 shows exactly one added block (the missing-zoom count and warning).

### B3. Gaps found

1. **No quantitative overlap analysis in the UI.** The legacy `overlaps()` returned only true/false pairs with a minimum area of 4, so an administrator could not see which pair was riskier or jump to the hidden side.
2. **Legacy write paths bypass the audit trail.** `src/pages/admin/DetectiveCaseEditor.tsx` updates `detective_scenes.image_path` directly, and `src/detective/HotspotEditor.tsx` updates `detective_evidence` geometry directly. Both require staff permission/RLS, but neither creates a `detective_evidence_audit` or batch row. This is the strongest explanation for a changed dataset with unchanged counts and zero audit batches.
3. **Missing close-up images were not reported at publish time.** All Production rows currently have one, but a future case could publish clues without inspectable art.
4. **No explicit review queue for legitimate overlaps.** Geometry alone cannot decide whether two clues share an object; the new panel labels this as a priority, never a verdict.

## C. Overlap analysis

### C1. Metrics

For rectangles A and B in percentage coordinates:

- `intersectionWidth = max(0, min(A.right, B.right) - max(A.left, B.left))`
- `intersectionHeight` analogously.
- `intersectionArea = width × height`.
- `smallerArea = min(A.area, B.area)`.
- `overlapPercent = intersectionArea / smallerArea × 100`.
- `unionArea = A.area + B.area − intersectionArea`.
- `IoU = intersectionArea / unionArea` (0–1).
- `intersects` is true only when both intersection dimensions are **strictly greater than zero**. Edge contact and corner contact are not overlaps.

Pairs are keyed by evidence `id`, not `evidence_key`; two records with the same human key cannot be coalesced. Results sort by severity, then percentage, then ids, so the queue is deterministic.

### C2. Threshold policy and the label mismatch

The implemented policy is `critical >= 30`, `high >= 20`, `medium >= 10`, `low < 10`.

The audit brief grouped `23.57%` and `20.11%` under “Critical”, but those values fall in **High** under the stated thresholds. The register keeps the brief’s `reportedPriority` for traceability and computes `severity` from the policy. The UI shows the computed severity. This is a documentation discrepancy, not a code error; changing thresholds to force the labels would make `20%` the critical boundary and leave no High band.

### C3. All 14 reported pairs

Severity below is threshold-derived. Every row is **manual visual review pending** unless noted; none is declared defective from geometry alone.

| # | Case | Scene | Evidence A | Evidence B | Overlap | Severity | Status |
|---|---|---|---|---|---|---|---|
| 1 | The Midnight Blueprint | The Garden Route | wet-trail | copied-shed-key-trace | 44.11% | Critical | Manual review |
| 2 | The Locked Room | Old Mansion Library | desk-book | desk-knife | 38.18% | Critical | Manual review |
| 3 | The Locked Room | Bookshelf and Dust Trail | moved-shelf | dust-trail | 23.57% | High | Manual review |
| 4 | File Number 09 | IT Service Station | shared_workstation | network_service_rack | 20.11% | High | Manual review |
| 5 | The Locked Room | Bookshelf and Dust Trail | family-photo | dust-trail | 17.14% | Medium | Manual review |
| 6 | The Midnight Blueprint | The Sealed Study | gold-seal | locked-window | 17.05% | Medium | Manual review |
| 7 | The Missing Observatory Lens | Observatory Dome | lens-shard | empty-cradle | 15.38% | Medium | Manual review |
| 8 | File Number 09 | Quality Control Lab | printed_generic_report | multiple_prints_cup | 11.11% | Medium | Manual review |
| 9 | The Blue Ring Heist | The Restoration Workshop | restorer_gloves | altered_manifest | 10.94% | Medium | Manual review |
| 10 | File Number 09 | Quality Control Lab | removable_media | multiple_prints_cup | 6.67% | Low | Manual review |
| 11 | The Locked Room | Broken Window Latch | dust-floor | missing-key | 6.48% | Low | Manual review |
| 12 | The Clock That Stopped at 8:17 | The Restoration Workshop | service_order | clock_service_key | 6.27% | Low | Manual review |
| 13 | The Missing Observatory Lens | Observatory Dome | night-log | parked-mount | 3.70% | Low | Manual review |
| 14 | The Vanishing Blue Moonflower Seed | The Greenhouse Records Bench | humidity_log | signed_transfer_slip | 3.35% | Low | Manual review |

Why no coordinates were changed:

- This environment cannot read Production rows. The brief supplies percentages, not boxes.
- Repository seeds are not a reliable substitute. The Midnight Blueprint seed geometry does not produce the reported 44.11% pair, so at least one input differs from Production.
- Percentages alone admit infinitely many box pairs. Moving a box to make a number smaller would be precisely the “shrink to reduce overlap” failure the brief prohibits.

## D. Room 307 and edge-touching hotspots

### D1. CCTV — corrected in a guarded migration

- Production asset fetched read-only: `/demo/detective/room-307/scene-3.webp`.
- SHA-256: `b4270c382aa41d7333fea6623cec09da04912033cfe738a22813e5c57020d719`, byte-identical to `public/demo/detective/room-307/scene-3.webp` (1600×900).
- The monitor bank starts at the top-left frame and its right bezel ends at approximately 72% width; the bottom bezel ends at approximately 44% height.
- Old box `0,0,65.5,42` excludes the rightmost monitor column and part of the bottom row, so a tap there selects nothing.
- New box `0,0,72,44` grows the region. It still starts at the frame corner, stays in bounds, remains a large tap target, and does not intersect any other evidence in the scene (all other boxes begin at `y >= 65`).

`0063` updates only when exactly one `room-307`, scene 3, `cctv` row still has the exact old geometry. A prior human correction makes it a no-op. A fresh database without the seed is also a no-op.

This is the only coordinate change in this branch. It is not one of the 14 overlap pairs.

### D2. Edge-touching records

| Record | Scene | Inspection | Decision |
|---|---|---|---|
| `cctv` (Room 307) | Security room | Production image verified; monitor bank clipped by old box | Corrected to `0,0,72,44` |
| `knife-bag` (Room 307) | Kitchen / evidence table | Repository image inspected; bag sits at the left frame edge, box `0,60,27,30` covers it | Legitimate edge contact; no change |
| `access-log` (Room 307) | Security room | Repository image inspected; printed log at lower left, box `6.5,69,41,31` covers it, bottom touches frame because paper is cut off | Legitimate; no change |
| `access_log` (Clock 8:17) | The Service Corridor | Repository scene inspected; open ledger occupies lower-left and is cut by frame; seed `0,62/64,35/36` matches | Legitimate left-edge contact; no change |
| `sealed_crate` (The Last Painting) | — | No scene asset or seed coordinates in this repository | **Manual review required** |
| `dust_tracks` (The Sealed Manor) | — | No scene asset or seed coordinates in this repository | **Manual review required** |

Edge contact is not a publish error and is not flagged as one. It is a visual-review item only.

## E. Audit workflow and safety

Preserved and re-tested:

- Only staff with `story.manage` can reach the workspace/RPC; `anon` EXECUTE remains denied.
- CORRECT / CORRECTED / NOT_VISIBLE_IN_IMAGE / IMAGE_REPLACEMENT_REQUIRED / MANUAL_REVIEW_REQUIRED remain the review vocabulary.
- A staged scene image clears prior decisions; a replacement commit must decide every evidence item.
- Duplicate payload ids, partial replacements, cross-scene evidence ids and stale rows are rejected atomically; failed calls leave geometry, image, reviews, audit rows and batches unchanged.
- Review rows record the image path they were made against, so replacing art makes old approvals non-current rather than silently valid.

Open gap, documented rather than silently “fixed”:

- The legacy case editor and hotspot editor can still write scene images and geometry directly. Those writes are permission-checked but do not create an audit batch. Closing that fully means routing both editors through the audit RPC (or adding a database trigger log). That is a larger behavioural change than this branch should make without owner approval, because it would alter the existing editing contract for published and draft cases. Recommendation: make the audit workspace the only geometry/image write path for published cases, or add a trigger that records every geometry/scene-image delta with `auth.uid()`.

## F. Validation changes

`0062` adds exactly one warning:

```json
{ "code": "missing_zoom_image", "count": N }
```

- It is appended to `warnings`, never `errors`.
- It applies to evidence in the latest version whose `zoom_image_path` is null/blank.
- Every 0029 hybrid rule, `missing_scene_image`, `hotspot_out_of_bounds`, `hotspot_too_small`, duplicate-key, reachability, lab/confrontation/verdict reference and translation rule is preserved from 0060.
- Grants, `SECURITY DEFINER`, fixed `search_path`, and the `anon` denial are re-asserted and self-checked.
- Production reported 147/147 evidence rows with close-ups, so this adds **no** live publish warning.

Deliberately not added:

- An error for “large” or “wide” hotspots. Size is a review heuristic, not proof of a defect; a wide object may legitimately need a wide box.
- An error for overlaps. Legitimate evidence objects can overlap; overlap is surfaced as a review queue.
- An unverifiable “evidence image mismatch” check. A path cannot prove that the picture depicts the clue; that requires human visual inspection.

## G. Historical MD5 discrepancy

### G1. The expressions

Both baseline and current hashes used the documented expressions:

```sql
select md5(string_agg(id::text || ':' || x::text || ',' || y::text || ',' ||
                      width::text || ',' || height::text, '|' order by id))
  from public.detective_evidence;

select md5(string_agg(id::text || ':' || image_path, '|' order by id))
  from public.detective_scenes;
```

Reported:

| Dataset | Baseline | Current |
|---|---|---|
| Evidence geometry | `b9c8bb8a22f6b440c4efaf6d03b9e4f3` | `0ac55748c69e16657540c584ebc983bc` |
| Scene images | `7227698abc8fde3339e4e0a1aeb331f8` | `775c67b9b66c01cdca037f016ded9878` |

Both datasets changed. Row counts did not.

### G2. What can change these hashes

- Any numeric coordinate update, however small (`65.5` → `65.500` is stable only if the column keeps the same scale; a changed value definitely changes the string).
- Any `image_path` update, including replacing a scene image with a different object reference.
- Any insert/delete that keeps the total count the same (one evidence removed and another added), because ids and order change.
- A different `id` ordering or different `string_agg` serialization between the two runs.
- A null `image_path`: `string_agg` over a null expression returns null, making the whole digest null rather than a hex value.

No migration through `0061` — the set applied when the historical hashes were taken — updates evidence geometry or scene images. `0062` only replaces the validator. `0063` is new and unapplied; it changes one CCTV row and therefore cannot explain a historical difference.

### G3. Most plausible cause

The application has two direct write paths outside the audited RPC:

- `DetectiveCaseEditor` → `detective_scenes.update({ image_path })`
- `HotspotEditor` → `detective_evidence.insert/update/delete` with coordinates

Those paths are available to staff and do not create `detective_audit_batches` or `detective_evidence_audit` rows. The owner-reported `0` audit batches is therefore consistent with image/geometry changes made through these editors. Earlier content migrations (0054, 0057, 0058) also intentionally updated scene paths and some coordinates; depending on when the baseline was taken, they can account for either hash.

### G4. Verdict

**Exact reconciliation is impossible from the available evidence.** The baseline dump, the exact timestamp of both runs, and a complete write log are absent. Matching row counts prove only that the number of rows is unchanged; they do not prove values are unchanged.

Do **not** restore an unverified hash. Restoring the old digest would require guessing which rows changed and would overwrite legitimate content. To make future reconciliation possible, capture a full ordered dump (not just a digest) with a timestamp and, ideally, close the direct-write audit gap in §E.

## H. Files changed

| File | Change |
|---|---|
| `src/detective/overlapAnalysis.ts` | New metrics, severity thresholds, stable-id pair analysis, ordered risks |
| `src/detective/OverlapRiskPanel.tsx` | New bilingual overlap queue; selects either side of a pair |
| `src/detective/EvidenceAuditEditor.tsx` | Computes scene risks, renders panel, shows evidence key + UUID |
| `src/detective/overlapAnalysis.test.ts` | Metrics, edge contact, containment, zero area, thresholds, ordering, 14-pair register |
| `src/detective/auditUi.test.tsx` | AR/EN overlap panel SSR, selected state, empty state |
| `src/detective/room307Cctv.test.ts` | CCTV coverage, bounds and neighbour isolation |
| `supabase/migrations/0062_detective_missing_zoom_warning.sql` | Advisory close-up warning; preserves 0060 validator |
| `supabase/migrations/0063_detective_room307_cctv_geometry.sql` | Guarded CCTV geometry correction + rollback notes |
| `supabase/seed/detective_room_307.sql` | CCTV seed aligned to verified geometry |
| `supabase/seed/packs/room-307.json` | Pack CCTV box aligned to verified geometry |
| `supabase/tests/detective_visual_audit.sql` | Missing-zoom warning regression; fixture close-ups |
| `docs/release/detective-overlap-register.json` | All 14 Production pairs and threshold policy |
| `docs/release/DETECTIVE_COMPREHENSIVE_AUDIT_2026-11-30.md` | This report |

`0060` and `0061` are inherited from `main` (PR #33) and are not in this PR's changed-file list. The migration order in this PR is `0062` then `0063`, after the already-merged `0061`.

### H1. Rebase verification

The branch was rebased with `git rebase --onto e870b5c 050bc11`. The rebased commit's parent is `e870b5c`, the tree diff against `e870b5c` is exactly the 13 files above, and `0060`/`0061` do not appear in the diff. The only migrations in the diff are `0062` and `0063`, in that order.

## I. Tests and results

Executed locally on this branch:

| Check | Result |
|---|---|
| `npx vitest run` | **34 files, 293 tests passed** |
| `npx tsc --noEmit` | Passed |
| `npm run build` | Passed (Vite build; only the pre-existing large-chunk warning) |
| Fresh migration chain (0001→0063) | Passed; `0063` correctly no-ops without seed data |
| `detective_visual_audit.sql` | Passed, including missing-zoom warning and all 0060/0061 regressions |
| `detective_case_packs.sql` | Passed (5 packs) |
| `detective_room_307.sql` | Passed (12 clues, 9 labs, 9 confrontations, verdict 100/100) |
| `detective_hybrid.sql`, `detective_content_gates.sql` | Ran; content-gate suite reports its known content notices, no SQL error |
| `detective_payload_gating.sql` | Passed |
| `detective_asset_policies.sql` | Passed with Supabase-equivalent grants applied (the raw harness lacks those grants) |
| `0063` applied to a seeded local DB | `cctv` changed from `0,0,65.5,42` to `0,0,72,44`; all other Room 307 geometry stayed byte-identical; a second run was a no-op; audit suite still passed |
| ESLint | **Not run: the project has no ESLint dependency or config.** `npx eslint` fetched an unrelated ESLint 10 and could not find a config. |
| Mobile/desktop visual pass | **Not performed.** No browser session was used. The panel uses wrapping flex rows, `min-h-8` buttons and truncation, but this is a code review, not a visual verification. |

No tests were removed or weakened. Existing transform, boundary, zoom/pan and rollback tests remain.

## J. Production deployment requirements

### J1. Preflight (read-only)

```sql
-- 1. Neither migration is already applied.
select version, name
  from supabase_migrations.schema_migrations
 where version like '0062%' or version like '0063%'
 order by version;

-- 2. The exact row 0063 is allowed to touch, and its current geometry.
select c.slug, s.position, e.evidence_key, e.id,
       e.x, e.y, e.width, e.height, s.image_path
  from public.detective_evidence e
  join public.detective_scenes s on s.id = e.scene_id
  join public.detective_case_versions v on v.id = s.version_id
  join public.detective_cases c on c.id = v.case_id
 where c.slug = 'room-307' and s.position = 3 and e.evidence_key = 'cctv';

-- 3. Counts and digests before deployment (record verbatim).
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
```

Expected preflight for `0063`: exactly one row with `x=0, y=0, width=65.5, height=42`. If the row is absent, already corrected, or has different values, stop. The migration is designed to no-op rather than overwrite, but the owner must know which case applies.

### J2. Apply order

1. Deploy this branch's frontend first. The overlap panel and ID display are additive; the SQL is independent, but deploying the UI first avoids a window where admins cannot see the new queue.
2. Apply `supabase/migrations/0062_detective_missing_zoom_warning.sql` through the normal migration pipeline.
3. Apply `supabase/migrations/0063_detective_room307_cctv_geometry.sql` through the same pipeline.
4. Do **not** paste either migration into an ad-hoc transaction outside the tracked migration system. `0062` is a function replacement; `0063` is the only data change and is guarded/idempotent.
5. Do **not** re-publish any case as part of this deployment. `0062` adds only a warning; `0063` changes a hotspot but does not create a review or approve one.

### J3. Post-check

```sql
-- 1. Both migrations recorded.
select version, name
  from supabase_migrations.schema_migrations
 where version like '0062%' or version like '0063%'
 order by version;

-- 2. Validator still carries the complete 0060 rules plus the advisory warning.
select position('hotspot_out_of_bounds' in
         pg_get_functiondef('public.validate_detective_case(uuid)'::regprocedure)) > 0 as geometry_gate,
       position('missing_scene_image' in
         pg_get_functiondef('public.validate_detective_case(uuid)'::regprocedure)) > 0 as scene_image_gate,
       position('missing_zoom_image' in
         pg_get_functiondef('public.validate_detective_case(uuid)'::regprocedure)) > 0 as zoom_warning,
       position('duplicate_evidence_keys' in
         pg_get_functiondef('public.validate_detective_case(uuid)'::regprocedure)) > 0 as hybrid_duplicate_rule;

-- 3. RPC posture unchanged.
select p.proname, p.prosecdef, p.proconfig,
       has_function_privilege('anon', p.oid, 'EXECUTE') as anon_can_execute
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
 where n.nspname = 'public'
   and p.proname in ('validate_detective_case', 'detective_audit_commit');

-- 4. CCTV geometry corrected.
select c.slug, s.position, e.evidence_key, e.x, e.y, e.width, e.height
  from public.detective_evidence e
  join public.detective_scenes s on s.id = e.scene_id
  join public.detective_case_versions v on v.id = s.version_id
  join public.detective_cases c on c.id = v.case_id
 where c.slug = 'room-307' and s.position = 3 and e.evidence_key = 'cctv';

-- 5. Counts unchanged; scene digest unchanged; geometry digest changes only by the one row.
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

-- 6. No published case gained a missing-zoom warning.
select c.slug,
       public.validate_detective_case(c.id) -> 'warnings' as warnings
  from public.detective_cases c
 where c.status = 'PUBLISHED'
 order by c.slug;
```

### J4. Rollback

`0062` rollback: re-apply the 0060 body (it remains in `supabase/migrations/0060_detective_publish_geometry_gate.sql`). This removes only the warning and restores the previous validator exactly.

`0063` rollback is documented in the migration header:

```sql
update public.detective_evidence e
   set x = 0, y = 0, width = 65.5, height = 42
  from public.detective_scenes s, public.detective_case_versions v, public.detective_cases c
 where e.scene_id = s.id and s.version_id = v.id and v.case_id = c.id
   and c.slug = 'room-307' and s.position = 3 and e.evidence_key = 'cctv'
   and e.x = 0 and e.y = 0 and e.width = 72 and e.height = 44;
```

Only run a rollback if the verified image changes back or the correction is rejected in review. It restores the known-clipped geometry, so it is a last resort, not a routine undo.

## K. Manual review still required

### K1. The 14 overlap pairs — exact owner query

Run this read-only query to obtain the live ids and coordinates for the queue. It uses the same smaller-area definition as the UI.

```sql
with boxes as (
  select c.title as case_title, c.slug, s.position, s.title as scene_title,
         e.id, e.evidence_key, e.x, e.y, e.width, e.height,
         (e.width * e.height) as area
    from public.detective_evidence e
    join public.detective_scenes s on s.id = e.scene_id
    join public.detective_case_versions v on v.id = s.version_id
    join public.detective_cases c on c.id = v.case_id
), pairs as (
  select a.case_title, a.scene_title,
         a.id as a_id, a.evidence_key as a_key,
         b.id as b_id, b.evidence_key as b_key,
         greatest(0, least(a.x + a.width, b.x + b.width) - greatest(a.x, b.x)) as iw,
         greatest(0, least(a.y + a.height, b.y + b.height) - greatest(a.y, b.y)) as ih,
         least(a.area, b.area) as smaller_area
    from boxes a
    join boxes b on b.slug = a.slug and b.position = a.position and b.id > a.id
)
select case_title, scene_title, a_id, a_key, b_id, b_key,
       round((iw * ih / nullif(smaller_area, 0) * 100)::numeric, 2) as overlap_percent
  from pairs
 where iw > 0 and ih > 0
 order by overlap_percent desc, a_key, b_key;
```

For each pair:

1. Open the case and scene in `/admin/detective/audit`.
2. Use the overlap panel to select each side in turn; zoom to the actual objects.
3. Decide whether the overlap is legitimate. Record one of the existing statuses and a note. Do not move a box simply to lower the percentage.
4. If one box is wrong, correct it through the audited commit flow so old/new geometry and the reviewer are recorded. Re-run the query afterward and confirm the pair either disappears or is documented as legitimate.
5. If the art does not show the object, use `NOT_VISIBLE_IN_IMAGE` or `IMAGE_REPLACEMENT_REQUIRED`; do not guess.
6. Preserve at least the 2% minimum and enough area for a player tap. Verify the close-up matches the clue.
7. Add a regression note to the review; no coordinate should be changed without an inspected image.

### K2. Edge-touching audit query

```sql
select c.slug, s.position, s.title as scene, e.evidence_key, e.id,
       e.x, e.y, e.width, e.height, s.image_path
  from public.detective_evidence e
  join public.detective_scenes s on s.id = e.scene_id
  join public.detective_case_versions v on v.id = s.version_id
  join public.detective_cases c on c.id = v.case_id
 where e.x <= 0.001 or e.y <= 0.001
    or e.x + e.width >= 99.999 or e.y + e.height >= 99.999
 order by c.slug, s.position, e.evidence_key;
```

Expected six rows: Room 307 `cctv`, `knife-bag`, `access-log`; Clock `access_log`; The Last Painting `sealed_crate`; The Sealed Manor `dust_tracks`. The first four are assessed above; the last two remain manual.

### K3. All 147 evidence / 49 scenes

The owner-reported snapshot accounts for all rows. This environment cannot enumerate them. Use the audit overview and these checks before signing off:

```sql
-- Evidence without a scene, scene without an image, geometry issues.
select count(*) filter (where e.scene_id is null) as evidence_without_scene,
       count(*) filter (where e.zoom_image_path is null or btrim(e.zoom_image_path) = '') as evidence_without_zoom
  from public.detective_evidence e;

select count(*) filter (where s.image_path is null or btrim(s.image_path) = '') as scenes_without_image
  from public.detective_scenes s;

select count(*) as out_of_bounds
  from public.detective_evidence
 where x < 0 or y < 0 or width < 2 or height < 2
    or x + width > 100.001 or y + height > 100.001;

-- Review coverage (0 before the audit; must rise only through human submissions).
select count(*) as reviews,
       count(*) filter (where status = 'UNREVIEWED') as unreviewed
  from public.detective_evidence_reviews;
```

## L. Pull request summary

**Problem:** Detective hotspots can overlap, and the admin UI exposed only a weak boolean check. The Room 307 CCTV box clipped real monitor content. Missing close-ups had no publish signal. A historical digest change could not be explained because legacy editors write outside the audit trail.

**Root causes:** boolean-only overlap geometry; no review queue; a seed/production box that excluded part of the verified object; missing advisory validation; direct geometry/image writes bypassing `detective_audit_commit`.

**Implementation:** new overlap engine and panel; verified CCTV correction with guarded migration and aligned seeds; advisory zoom warning preserving 0060; 14-pair register; regression tests.

**Not changed:** 14 overlap pairs remain manual review; two edge records remain manual; no review/approval was fabricated; no Production SQL was run; no images were replaced.

**Base:** current `main` at `e870b5c`; PR #33 and its `0060`/`0061` migrations are already merged and applied to Production, and are not part of this diff.

**Deployment:** frontend, then `0062`, then `0063`, through the normal migration pipeline; run §J1 and §J3; do not execute here.

**Reviewer decisions needed:** whether to accept the CCTV expansion (`0,0,72,44`), whether the threshold mismatch (23.57/20.11 labelled Critical in the brief but High by policy) is acceptable, and whether to close the direct-write audit gap by routing legacy editors through the audit RPC or adding a trigger log.
