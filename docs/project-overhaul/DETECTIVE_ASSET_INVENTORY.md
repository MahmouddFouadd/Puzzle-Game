# DETECTIVE ASSET INVENTORY

Read-only audit of `2026-11-28`. **No asset was generated or uploaded** — the environment has no Supabase
storage write credentials, and claiming an upload without one would be false.

## 1. Buckets

| Bucket | Public | Policy | Note |
| --- | --- | --- | --- |
| `detective-case-assets` | yes | INSERT requires `has_permission('detective.manage')` — **permission does not exist**; only SUPER_ADMIN can upload | fixed in `0035` (uses `story.manage`, adds UPDATE/DELETE) |
| `story-originals`, `story-pieces` | no | `story_files_staff` ALL with `story.manage` | unchanged |

## 2. Case-level covers

All **12** published cases have a non-null `cover_image_path` (**PASS**). The 3 empty drafts and the archived
case have none (expected).

## 3. Per-case structure (published)

| Case | Scenes | Evidence | Suspects | Hints | Timeline | Cover |
| --- | --- | --- | --- | --- | --- | --- |
| File Number 09 | 2 | 9 | 4 | 5 | **0** | ✓ |
| The Blue Ring Heist | 3 | 9 | 3 | 3 | 7 | ✓ |
| The Clock That Stopped at 8:17 | 3 | 9 | 3 | 3 | 6 | ✓ |
| The Last Night in Room 307 | 4 | 12 | 3 | 3 | 5 | ✓ |
| The Last Night in Room 307 – Version 2 | 4 | 12 | 3 | 4 | 9 | ✓ |
| The Last Painting | 4 | 12 | 3 | 3 | 7 | ✓ |
| The Last Train Compartment | 4 | 12 | 3 | 3 | 3 | ✓ |
| The Missing 180 | 3 | 9 | 3 | 3 | 6 | ✓ |
| The Missing Trophy | 3 | 10 | 3 | 6 | 5 | ✓ |
| The Sealed Manor | 3 | 9 | 3 | 3 | 4 | ✓ |
| The Vanished Telegram | 3 | 9 | 3 | 3 | 4 | ✓ |
| The Vanishing Blue Moonflower Seed | 3 | 9 | 3 | 3 | 5 | ✓ |

## 4. Per-evidence image audit — NOT VERIFIED

Scene images exist for every scene (12 cases × 2–4 scenes). The following were **not** queried per row in this
session and must be checked before any "assets complete" claim:

```sql
-- evidence zoom images / bilingual titles
select case_id, count(*) filter (where coalesce(zoom_image_path,'') = '') as no_zoom,
       count(*) filter (where coalesce(public_title_ar,'') = '') as no_ar
from public.detective_evidence e
join public.detective_scenes sc on sc.id = e.scene_id
join public.detective_case_versions v on v.id = sc.version_id
group by 1;

-- lab report bodies
select count(*) filter (where coalesce(report,'{}'::jsonb) = '{}'::jsonb) as lab_no_report
from public.detective_lab_procedures;
```

## 5. Suspect portraits

`detective_suspects` carries no image column in the published schema (name/description/relationship/alibi/
statements only). **There is no place to store a portrait today** — "missing suspect portraits" is a schema
gap, not a missing file. Adding portraits requires a migration (`portrait_path`) plus a Studio field.

## 6. Asset checklist per case (template to satisfy before publish)

- [ ] cover image (JPEG/PNG/WebP ≤ 5 MB, in `detective-case-assets`)
- [ ] one scene image per scene, same art direction, no answer-revealing detail
- [ ] hotspot boxes inside 0–100 scene coordinates and non-overlapping for distinct evidence
- [ ] evidence zoom crops for every evidence item (`zoom_image_path`)
- [ ] one lab document image per `DNA/BLOOD/FINGERPRINT/WEAPON/TOXICOLOGY` procedure
- [ ] suspect portrait **after** the schema change in §5
- [ ] Arabic and English titles/descriptions for every asset
- [ ] asset validation passes (`validate_detective_case` returns no errors)

## 7. Recommendation

1. Add `detective_suspects.portrait_path` + Studio upload + report rendering.
2. Generate scenes with a consistent per-case style prompt and per-suspect reference portrait.
3. Never place the decisive clue only in an image at low resolution; keep the textual description authoritative.
