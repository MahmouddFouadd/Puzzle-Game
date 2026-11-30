# Detective — Evidence Visual Audit (repository pass)

Generated: 2026-11-30T12:22:22.820Z

> **No investigation is visually verified by this report.** It applies geometry and
> content checks to the case packs committed to the repository, and separates those
> from a manual overlay inspection of the five investigations whose coordinates are in
> the repository. That inspection is recorded as an observation only — nothing was
> committed. It cannot see rows that exist only in the production database. Visual
> verification happens in **Admin → Detective → Evidence Visual Audit**, where each
> hotspot is reviewed against the actual scene image and the result is committed to
> `detective_evidence_reviews` with an audit trail.

## What this pass covered

- Investigations in the repository catalogue: **16**
- Scene images referenced: **48** (image reachability: 1 failure(s), from the committed image manifest)
- Cases whose evidence counts are available in the repository: **8**
- Evidence items whose counts are known: **78**; of these, **48** have hotspot coordinates in a committed pack
- Cases not covered by the repository data: **8** (their rows live only in the production database; not inspected)
- Cases visually inspected in this pass: **5**; cases still awaiting a human in front of the image: **11**
- Items inspected visually for this report (uncommitted observations): **48** (46 covered, 2 ambiguous)
- Items verified and committed through the admin workflow: **0**

## Manual overlay inspection (observations only — not committed)

Each scene image from public/demo/detective/<pack>/scene-N.webp was opened with the pack's hotspot rectangles and evidence keys drawn over it at native resolution (1600x900), and every described object was compared with its rectangle. Only the five case packs committed to the repository carry coordinates; production-only rows could not be inspected.

| Inspected | Object visible & covered | Manual review | Not visible | Image replacement |
| ---: | ---: | ---: | ---: | ---: |
| 48 | 46 | 2 | 0 | 0 |

> These are inspection observations, not committed reviews. No database was reachable from the audit environment, so nothing was written to detective_evidence_reviews. An administrator must confirm or change each result in Admin -> Detective -> Evidence Visual Audit before it counts. A rectangle that covers the object is marked CORRECT; ambiguity is marked MANUAL_REVIEW_REQUIRED rather than moved on a guess.

| Investigation | Scenes | Evidence inspected | Correct | Manual review |
| --- | ---: | ---: | ---: | ---: |
| The Blue Ring Heist (`the-blue-ring-heist`) | 3 | 9 | 9 | 0 |
| The Clock That Stopped at 8:17 (`the-clock-that-stopped`) | 3 | 9 | 8 | 1 |
| The Missing 180 (`the-missing-180`) | 3 | 9 | 9 | 0 |
| The Blue Moonflower Seed (`the-blue-moonflower-seed`) | 3 | 9 | 9 | 0 |
| Room 307 (`room-307`) | 4 | 12 | 11 | 1 |

### Observed items needing a human decision

| Investigation | Scene | Evidence | Observation | Suggested status |
| --- | ---: | --- | --- | --- |
| The Clock That Stopped at 8:17 (`the-clock-that-stopped`) | 1 | `service_pin` | The rectangle sits on the lower dial rim and the door head. A small brass pin beside the pendulum is not clearly identifiable inside it at this resolution; a human must confirm or move it. | MANUAL_REVIEW_REQUIRED |
| Room 307 (`room-307`) | 4 | `jacket-stain` | The rectangle sits on the chair arm and the jacket edge; a small dark cuff stain cannot be clearly seen inside it. A human must confirm the stain or replace the image. | MANUAL_REVIEW_REQUIRED |

### Advisory notes (no move required unless the administrator disagrees)

**The Blue Ring Heist:**
- restorer_gloves and altered_manifest rectangles overlap by a narrow strip; both objects are still covered, so a player tap in the shared edge can resolve to the smaller box.
- The committed pack has no English descriptions for these nine items (migration 0046 added them in production). This is pack drift, not a visual defect.

**The Clock That Stopped at 8:17:**
- service_order and clock_service_key rectangles overlap by a narrow strip; both described objects are covered.

**The Blue Moonflower Seed:**
- humidity_log and signed_transfer_slip rectangles overlap by a narrow strip; both described objects are covered.

## Structural findings (pack-backed cases only)

| Finding | Count |
| --- | ---: |
| Out-of-bounds / zero-size regions | 0 |
| Regions smaller than 2% on a side | 0 |
| Regions covering more than 25% of the image (or 80% on a side) | 1 |
| Evidence with no bilingual description | 9 |
| Overlapping hotspot pairs | 6 |
| Scene images failing the reachability check | 1 |

A pack-level finding is a prompt to look, not a verdict: the committed packs can lag the
production rows (migration 0046, for example, filled English descriptions after these
packs were written). Confirm the current row in the admin screen before changing anything.

## By investigation

| Investigation | Status | Scenes | Evidence | Structural issues | Committed reviews | Image failures |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| File Number 09 (`file-number-09-mwyz2q6z`) | PUBLISHED | 2 | not in repo | — | 0 | 0 |
| Room 307 (`room-307`) | PUBLISHED | 4 | 12 | 1 | 0 | 0 |
| Test (`test-mwx3ongl`) | ARCHIVED | 1 | not in repo | — | 0 | 1 |
| The Vanishing Blue Moonflower Seed (`the-blue-moonflower-seed`) | PUBLISHED | 3 | 9 | 2 | 0 | 0 |
| The Blue Ring Heist (`the-blue-ring-heist`) | PUBLISHED | 3 | 9 | 9 | 0 | 0 |
| The Clock That Stopped at 8:17 (`the-clock-that-stopped`) | PUBLISHED | 3 | 9 | 2 | 0 | 0 |
| The Last Night In Room 307 (`the-last-night-in-room-307-mwyz14pa`) | PUBLISHED | 4 | not in repo | — | 0 | 0 |
| The Last Painting (`the-last-painting-mwyz1k2i`) | PUBLISHED | 4 | not in repo | — | 0 | 0 |
| The Last Train Compartment (`the-last-train-compartment-mwyz2dif`) | PUBLISHED | 4 | 12 | — | 0 | 0 |
| The Locked Room (`the-locked-room-mwyz1ypv`) | DRAFT | 4 | not in repo | — | 0 | 0 |
| The Midnight Blueprint (`the-midnight-blueprint`) | ARCHIVED | 2 | not in repo | — | 0 | 0 |
| The Missing 180 (`the-missing-180`) | PUBLISHED | 3 | 9 | 0 | 0 | 0 |
| The Missing Observatory Lens (`the-missing-observatory-lens-mx0byx21`) | DRAFT | 2 | not in repo | — | 0 | 0 |
| The Missing Trophy (`the-missing-trophy`) | PUBLISHED | 3 | not in repo | — | 0 | 0 |
| The Sealed Manor (`the-sealed-manor`) | PUBLISHED | 3 | 9 | — | 0 | 0 |
| The Vanished Telegram (`the-vanished-telegram`) | PUBLISHED | 3 | 9 | — | 0 | 0 |

## Items that need a human in front of the image

The five investigations inspected above are not repeated here; their per-item observations are in that section. Everything below has **no committed review and, where noted, no coordinates in the repository**.

Unresolved from the inspection above:

- **The Clock That Stopped at 8:17** scene 1 `service_pin` — MANUAL_REVIEW_REQUIRED. The rectangle sits on the lower dial rim and the door head. A small brass pin beside the pendulum is not clearly identifiable inside it at this resolution; a human must confirm or move it.
- **Room 307** scene 4 `jacket-stain` — MANUAL_REVIEW_REQUIRED. The rectangle sits on the chair arm and the jacket edge; a small dark cuff stain cannot be clearly seen inside it. A human must confirm the stain or replace the image.

### File Number 09 (`file-number-09-mwyz2q6z`)
- **Not inspected.** Hotspot coordinates for this investigation are not in the repository; open it in the Admin audit screen.

### Test (`test-mwx3ongl`)
- **Not inspected.** Hotspot coordinates for this investigation are not in the repository; open it in the Admin audit screen.

### The Last Night In Room 307 (`the-last-night-in-room-307-mwyz14pa`)
- **Not inspected.** Hotspot coordinates for this investigation are not in the repository; open it in the Admin audit screen.

### The Last Painting (`the-last-painting-mwyz1k2i`)
- **Not inspected.** Hotspot coordinates for this investigation are not in the repository; open it in the Admin audit screen.

### The Last Train Compartment (`the-last-train-compartment-mwyz2dif`)
- **Not inspected.** Hotspot coordinates for this investigation are not in the repository; open it in the Admin audit screen.

### The Locked Room (`the-locked-room-mwyz1ypv`)
- **Not inspected.** Hotspot coordinates for this investigation are not in the repository; open it in the Admin audit screen.

### The Midnight Blueprint (`the-midnight-blueprint`)
- **Not inspected.** Hotspot coordinates for this investigation are not in the repository; open it in the Admin audit screen.

### The Missing Observatory Lens (`the-missing-observatory-lens-mx0byx21`)
- **Not inspected.** Hotspot coordinates for this investigation are not in the repository; open it in the Admin audit screen.

### The Missing Trophy (`the-missing-trophy`)
- **Not inspected.** Hotspot coordinates for this investigation are not in the repository; open it in the Admin audit screen.

### The Sealed Manor (`the-sealed-manor`)
- **Not inspected.** Hotspot coordinates for this investigation are not in the repository; open it in the Admin audit screen.

### The Vanished Telegram (`the-vanished-telegram`)
- **Not inspected.** Hotspot coordinates for this investigation are not in the repository; open it in the Admin audit screen.

## How to close this out

1. Open **Admin → Detective → Evidence Visual Audit**.
2. Scan the images (the page fetches every scene image and counts real load failures).
3. For each scene, confirm the described object is visible, drag/resize the hotspot if not, and mark one of:
   `CORRECT`, `CORRECTED`, `NOT_VISIBLE_IN_IMAGE`, `IMAGE_REPLACEMENT_REQUIRED`, `MANUAL_REVIEW_REQUIRED`.
4. Commit the scene. The RPC writes coordinates, the review state, the audit trail and any replacement image in one transaction.
5. Export the report from the same screen; only items whose current review is `CORRECT`/`CORRECTED` count as verified.

