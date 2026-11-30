# Detective Mode — Image Asset Manifest

* Generator: the built-in image generator (not Canva; Canva was not available as
  a generation tool in this environment).
* Location: committed in the repository under `public/media/detective/<case>/`.
* Serving: relative paths stored in the database (`media/detective/...`), resolved
  by `src/detective/imageUrl.ts` to `/<path>` on the same origin, so the images
  ship with the site build rather than from Supabase Storage.
* Count: 45 suspect portraits + 8 scene/cover images.

## Case directories

```
public/media/detective/
  the-last-train-compartment-mwyz2dif/suspects/     3 portraits
  the-sealed-manor/suspects/                        3 portraits
  the-vanished-telegram/suspects/                   3 portraits
  the-last-night-in-room-307-mwyz14pa/suspects/     3 portraits
  room-307/suspects/                                3 portraits
  the-locked-room-mwyz1ypv/suspects/                3 portraits
  the-locked-room-mwyz1ypv/cover-locked-library.jpg
  the-last-painting-mwyz1k2i/suspects/              3 portraits
  file-number-09-mwyz2q6z/suspects/                 4 portraits
  the-blue-moonflower-seed/suspects/                3 portraits
  the-blue-ring-heist/suspects/                     3 portraits
  the-clock-that-stopped/suspects/                  3 portraits
  the-missing-180/suspects/                         3 portraits
  the-missing-trophy/suspects/                      3 portraits
  the-missing-observatory-lens-mx0byx21/            cover.jpg, scene-1.jpg,
                                                    scene-2.jpg, 3 portraits
  the-midnight-blueprint/                           cover.jpg, scene-1.jpg,
                                                    scene-2.jpg
```

## Rules applied

* One portrait file per suspect id; nothing is shared between suspects.
* Each portrait matches the dossier written for that id (role, age, setting).
* Every scene image corresponds to a real scene row, and every evidence hotspot
  remains inside its scene's 0–100 box.
* File names are lowercase, hyphenated, ASCII, and contain no spaces — required by
  the scene/portrait path gate.
* The three original `.svg` placeholder paths were replaced by `.jpg` renders, so
  no published image is a vector placeholder any more.

The full per-file list is in the repository; `git ls-files public/media/detective`
is the authoritative inventory.

---

## Verification pass — 2026-11-30

Every image path referenced by production was re-audited against the repository and the
live site. Machine-readable output: `reports/detective_image_manifest.json`
(regenerate with `sh scripts/audit_detective_images.sh`).

* 111 references: 45 suspect portraits, 16 covers, 48 scenes, 2 evidence close-ups.
* 108 resolve with HTTP 200, an `image/*` content type and a non-empty local file.
* 3 do not resolve, none of them in published content: `test-mwx3ongl` has no cover
  (`NULL`) and the two observatory draft scenes point at a non-existent
  `/demo/detective/missing-observatory-lens/scene-{1,2}.webp`.
* The 45 / 42 / 37 numbers differ by case status, not by missing files:
  45 suspects exist, 37 sit in published cases, 6 in drafts, 2 in the archived blueprint.
  The earlier "42" predates the three observatory suspects.
* 4 orphaned files in the repository are referenced by nothing
  (`the-midnight-blueprint/scene-{1,2}.jpg`, the two observatory `scene-{1,2}.jpg`).
* Base URL correction: `puzzle-game.pages.dev` returns the SPA shell (`text/html`) for
  asset paths; `puzzle-game-652.pages.dev` is the deployment that serves the files.
