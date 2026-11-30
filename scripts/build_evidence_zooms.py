"""Build evidence close-up images (3:2 crops around each hotspot) from the case scenes.

Reads scripts/data/detective-evidence-hotspots.tsv (exported from detective_evidence: slug, scene
position, evidence_key, scene image path, x, y, w, h, existing zoom) and writes
public/media/detective/<slug>/evidence/<evidence_key>.webp, skipping evidence that already has a
curated close-up. Run it from the repository root with Pillow installed (pip install pillow).
"""
from __future__ import annotations

import os
import sys
from PIL import Image, ImageEnhance

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TSV = os.path.join(ROOT, 'scripts', 'data', 'detective-evidence-hotspots.tsv')
OUT = os.path.join(ROOT, 'public', 'media', 'detective')
TARGET_W, TARGET_H = 720, 480
ASPECT = TARGET_W / TARGET_H

rows = []
with open(TSV, encoding='utf-8') as fh:
    for line in fh:
        line = line.rstrip('\n')
        if not line.strip():
            continue
        parts = line.split('\t')
        if len(parts) < 8:
            sys.exit(f'bad row: {line!r}')
        slug, _pos, key, image_path, x, y, w, h = parts[:8]
        existing = parts[8] if len(parts) > 8 else ''
        rows.append((slug, key, image_path, float(x), float(y), float(w), float(h), existing))

made, skipped = 0, 0
values = []
for slug, key, image_path, x, y, w, h, existing in rows:
    src_path = os.path.join(ROOT, 'public', image_path)
    if existing.strip():
        skipped += 1
        continue
    if not os.path.isfile(src_path):
        sys.exit(f'missing scene image: {src_path}')
    with Image.open(src_path) as raw:
        img = raw.convert('RGB')
    iw, ih = img.size
    bx, by = x / 100 * iw, y / 100 * ih
    bw, bh = w / 100 * iw, h / 100 * ih

    # Context around the hotspot: at least 1.9x the box and at least 18% of the frame.
    cw = max(bw * 1.9, iw * 0.18)
    ch = max(bh * 1.9, ih * 0.18)
    if cw / ch > ASPECT:
        ch = cw / ASPECT
    else:
        cw = ch * ASPECT

    cx, cy = bx + bw / 2, by + bh / 2
    left = cx - cw / 2
    top = cy - ch / 2
    left = min(max(left, 0), max(iw - cw, 0))
    top = min(max(top, 0), max(ih - ch, 0))
    cw = min(cw, iw)
    ch = min(ch, ih)
    box = (round(left), round(top), round(left + cw), round(top + ch))
    crop = img.crop(box).resize((TARGET_W, TARGET_H), Image.LANCZOS)
    crop = ImageEnhance.Sharpness(crop).enhance(1.15)

    out_dir = os.path.join(OUT, slug, 'evidence')
    os.makedirs(out_dir, exist_ok=True)
    out_path = os.path.join(out_dir, f'{key}.webp')
    crop.save(out_path, 'WEBP', quality=82, method=6)
    rel = f'media/detective/{slug}/evidence/{key}.webp'
    values.append(rel)
    made += 1

print(f'generated {made} crops, skipped {skipped} (curated close-ups)')
print(f'{len(values)} rows now point at media/detective/<case>/evidence/<evidence-key>.webp')
