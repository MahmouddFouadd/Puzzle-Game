import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'
import {
  auditScene, buildAuditReport, buildChanges, buildCommitItems, clientToImage, clampView,
  commitProblems, completionPercent, containBox, containedToPercent, filterEvidence, imageToClient, isReviewCurrent,
  neighbourId, normalizeRect, percentToContained, pushHistory, redoHistory, resetReviewsForImage, reviewLabel, reviewRequiresNote,
  summarizePlatform, toAuditDrafts, undoHistory, validateRect, type AuditDraft, type AuditEvidenceInput, type CaseAuditSummary
} from './audit'
import { moveRect, resizeRect } from './hotspotGeometry'
// @ts-expect-error plain ESM helper shared with the Node importer
import { normalizePack, packVersion, validatePack } from '../../scripts/detective-pack-lib.mjs'

const read = (path: string) => JSON.parse(readFileSync(new URL(`../../${path}`, import.meta.url), 'utf8'))
const V1 = ['blue-ring-heist', 'clock-that-stopped', 'missing-180', 'blue-moonflower-seed']

const evidence = (over: Partial<AuditEvidenceInput> = {}): AuditEvidenceInput => ({
  id: 'ev-1', scene_id: 'scene-1', evidence_key: 'knife', public_title: 'Knife', public_title_ar: 'سكين',
  public_description: 'A long knife with a stained blade.', public_description_ar: 'سكين طويلة على نصلها بقعة.',
  x: 10, y: 20, width: 8, height: 10, review: null, ...over
})

describe('hotspot validation and normalization', () => {
  it('normalizes to database precision and keeps regions inside the image', () => {
    expect(normalizeRect({ x: -4, y: 99, width: 18, height: 40 })).toEqual({ x: 0, y: 60, width: 18, height: 40 })
    expect(normalizeRect({ x: 10.12345, y: 20.98765, width: 3.3333, height: 4.4444 }))
      .toEqual({ x: 10.123, y: 20.988, width: 3.333, height: 4.444 })
  })

  it('rejects zero-size, out-of-bounds and untappable regions', () => {
    expect(validateRect({ x: 0, y: 0, width: 0, height: 10 })).toContain('zero_size')
    expect(validateRect({ x: 90, y: 90, width: 20, height: 5 })).toContain('out_of_bounds')
    expect(validateRect({ x: 5, y: 5, width: 1, height: 30 })).toContain('too_small')
    expect(validateRect({ x: 0, y: 0, width: 80, height: 80 })).toContain('too_large')
    expect(validateRect({ x: 10, y: 10, width: 12, height: 12 })).toEqual([])
    // The publish gate and the commit RPC share this tolerance, so the editor must as well.
    expect(validateRect({ x: 90.001, y: 10, width: 10, height: 10 })).toEqual([])
    expect(validateRect({ x: 90.002, y: 10, width: 10, height: 10 })).toContain('out_of_bounds')
    expect(validateRect({ x: 10, y: 10, width: 2, height: 2 })).toEqual([])
    expect(validateRect({ x: 10, y: 10, width: 1.999, height: 2 })).toContain('too_small')
  })

  it('never treats a screen pixel as a database coordinate', () => {
    // 800×450 image inside a 300×300 letterboxed preview.
    const box = containBox({ width: 800, height: 450 }, { width: 300, height: 300 })
    expect(box).toEqual({ left: 0, top: 65.625, width: 300, height: 168.75 })
    const inside = percentToContained({ x: 50, y: 50 }, { width: 800, height: 450 }, { width: 300, height: 300 })
    expect(inside).toEqual({ x: 150, y: 150 })
    expect(containedToPercent(inside, { width: 800, height: 450 }, { width: 300, height: 300 })).toEqual({ x: 50, y: 50 })
    // A click in the letterbox area is outside the image and must not become a hotspot.
    expect(containedToPercent({ x: 150, y: 10 }, { width: 800, height: 450 }, { width: 300, height: 300 })).toBeNull()
  })

  it('round-trips pointers through zoom and pan at different aspect ratios', () => {
    const container = { width: 960, height: 540 }
    for (const transform of [{ scale: 1, offsetX: 0, offsetY: 0 }, { scale: 2.5, offsetX: 120, offsetY: -80 }, { scale: 4, offsetX: -300, offsetY: 210 }]) {
      const point = { x: 37.5, y: 62.25 }
      const client = imageToClient(point, container, transform)
      const back = clientToImage(client, container, transform)
      expect(back.x).toBeCloseTo(point.x, 6)
      expect(back.y).toBeCloseTo(point.y, 6)
    }
    const portrait = { width: 400, height: 900 }
    const client = imageToClient({ x: 10, y: 90 }, portrait, { scale: 1, offsetX: 0, offsetY: 0 })
    expect(clientToImage(client, portrait)).toEqual({ x: 10, y: 90 })
  })

  it('clamps pan so the image never leaves the frame', () => {
    expect(clampView({ scale: 2, offsetX: 9999, offsetY: -9999 }, { width: 400, height: 300 })).toEqual({ scale: 2, offsetX: 200, offsetY: -150 })
    expect(clampView({ scale: 0.2, offsetX: 50, offsetY: 50 }, { width: 400, height: 300 })).toEqual({ scale: 1, offsetX: 0, offsetY: 0 })
  })

  it('drags and resizes through the same percent conversion the editor uses', () => {
    const rect = { x: 10, y: 10, width: 20, height: 20 }
    const container = { width: 1000, height: 500 }
    const view = { scale: 3, offsetX: 150, offsetY: -60 }
    const start = imageToClient({ x: 20, y: 20 }, container, view)
    const end = imageToClient({ x: 30, y: 26 }, container, view)
    const delta = { x: clientToImage(end, container, view).x - clientToImage(start, container, view).x, y: clientToImage(end, container, view).y - clientToImage(start, container, view).y }
    const moved = moveRect(rect, delta.x, delta.y)
    expect(moved.x).toBeCloseTo(20, 6)
    expect(moved.y).toBeCloseTo(16, 6)
    const corner = imageToClient({ x: 95, y: 95 }, container, view)
    const resized = resizeRect(rect, 'se', clientToImage(corner, container, view))
    expect(resized.x).toBeCloseTo(10, 6)
    expect(resized.x + resized.width).toBeCloseTo(95, 6)
    expect(resized.y + resized.height).toBeCloseTo(95, 6)
  })
})

describe('scene audit state', () => {
  const reviewed = (status: 'CORRECT' | 'CORRECTED' | 'NOT_VISIBLE_IN_IMAGE' | 'IMAGE_REPLACEMENT_REQUIRED' | 'MANUAL_REVIEW_REQUIRED', image = 'scenes/1.webp') =>
    ({ status, note: status === 'CORRECT' || status === 'CORRECTED' ? null : 'reason', image_path_at_review: image })

  it('counts current reviews, stale reviews and unresolved statuses', () => {
    const audit = auditScene({
      sceneId: 'scene-1', imagePath: 'scenes/1.webp',
      evidence: [
        evidence({ id: 'a', review: reviewed('CORRECT') }),
        evidence({ id: 'b', x: 40, y: 40, review: reviewed('CORRECTED') }),
        evidence({ id: 'c', x: 70, y: 70, review: reviewed('NOT_VISIBLE_IN_IMAGE') }),
        evidence({ id: 'd', x: 80, y: 10, review: reviewed('CORRECT', 'scenes/old.webp') }),
        evidence({ id: 'e', x: 30, y: 75, review: null })
      ]
    })
    expect(audit.evidenceCount).toBe(5)
    expect(audit.reviewed).toBe(3)
    expect(audit.correct).toBe(1)
    expect(audit.corrected).toBe(1)
    expect(audit.notVisible).toBe(1)
    expect(audit.needsReview).toBe(2) // the stale review and the unreviewed item
    expect(audit.completion).toBe(60)
    expect(audit.evidence.find((e) => e.id === 'd')?.issues.map((i) => i.code)).toContain('stale_review')
    expect(audit.evidence.find((e) => e.id === 'd')?.status).toBe('UNREVIEWED')
  })

  it('flags missing descriptions, overlaps, invalid regions and missing images', () => {
    const audit = auditScene({
      sceneId: 's', imagePath: '',
      evidence: [
        evidence({ id: 'a', x: 10, y: 10, width: 20, height: 20, public_description: null, public_description_ar: null }),
        evidence({ id: 'b', x: 15, y: 15, width: 20, height: 20 }),
        evidence({ id: 'c', x: 99, y: 99, width: 10, height: 10 })
      ]
    })
    expect(audit.missingImages).toBe(1)
    expect(audit.evidence.find((e) => e.id === 'a')?.issues.map((i) => i.code)).toEqual(expect.arrayContaining(['missing_description', 'overlap', 'missing_image', 'unreviewed']))
    expect(audit.evidence.find((e) => e.id === 'c')?.issues.map((i) => i.code)).toContain('out_of_bounds')
    expect(audit.validRegions).toBe(2)
  })

  it('only treats a review as current for the exact image it was made against', () => {
    expect(isReviewCurrent({ status: 'CORRECT', note: null, image_path_at_review: 'a.webp' }, 'a.webp')).toBe(true)
    expect(isReviewCurrent({ status: 'CORRECT', note: null, image_path_at_review: 'a.webp' }, 'b.webp')).toBe(false)
    expect(isReviewCurrent(null, 'a.webp')).toBe(false)
  })

  it('never carries a stale review status into the editor', () => {
    const image = 'scenes/1.webp'
    const drafts = toAuditDrafts([
      evidence({ id: 'a', review: { status: 'CORRECT', note: null, image_path_at_review: image } }),
      evidence({ id: 'b', review: { status: 'CORRECT', note: 'old art', image_path_at_review: 'scenes/old.webp' } })
    ], image)
    expect(drafts[0].status).toBe('CORRECT')
    expect(drafts[1].status).toBe('UNREVIEWED')
    expect(drafts[1].note).toBe('old art')
  })
})

describe('commit preparation', () => {
  const original = [evidence({ id: 'a' }), evidence({ id: 'b', x: 40, y: 40 })]
  const draft = (over: Partial<AuditDraft>): AuditDraft => ({ ...evidence(), status: 'UNREVIEWED', note: '', ...over } as AuditDraft)

  it('diffs only reviewed or moved evidence and keeps old/new positions', () => {
    const drafts = [draft({ id: 'a', x: 15, status: 'CORRECTED' }), draft({ id: 'b', status: 'CORRECT' })]
    const changes = buildChanges(original, drafts)
    expect(changes).toHaveLength(2)
    expect(changes[0].moved).toBe(true)
    expect(changes[0].oldRect).toEqual({ x: 10, y: 20, width: 8, height: 10 })
    expect(changes[0].newRect).toEqual({ x: 15, y: 20, width: 8, height: 10 })
    const items = buildCommitItems(original, drafts, 'scenes/1.webp')
    expect(items[0]).toMatchObject({ evidence_id: 'a', x: 15, old_x: 10, status: 'CORRECTED', old_image_path: 'scenes/1.webp' })
  })

  it('blocks moving without marking corrected, moving invisible evidence and missing notes', () => {
    const moved = [draft({ id: 'a', x: 30, status: 'CORRECT' })]
    expect(commitProblems(original, moved, null, 'scenes/1.webp').map((p) => p.en)).toEqual(
      expect.arrayContaining(['You moved a hotspot: mark it “Hotspot corrected”'])
    )
    const invisible = [draft({ id: 'a', x: 30, status: 'NOT_VISIBLE_IN_IMAGE', note: 'not there' })]
    expect(commitProblems(original, invisible, null, 'scenes/1.webp').length).toBeGreaterThan(0)
    const noNote = [draft({ id: 'a', status: 'IMAGE_REPLACEMENT_REQUIRED', note: '  ' })]
    expect(commitProblems(original, noNote, null, 'scenes/1.webp').map((p) => p.en)).toContain('This status needs a written note')
    expect(reviewRequiresNote('IMAGE_REPLACEMENT_REQUIRED')).toBe(true)
    expect(reviewRequiresNote('CORRECTED')).toBe(false)
  })

  it('allows a re-verified "correct" item to stay correct after an image change', () => {
    const drafts = [draft({ id: 'a', status: 'CORRECT' })]
    // A stale review is the signal; the administrator may confirm the same box on the new art.
    expect(commitProblems(original, drafts, 'https://img/new.webp', 'scenes/1.webp')).toEqual([])
    expect(commitProblems(original, drafts, null, 'scenes/1.webp')).toEqual([])
  })

  it('rejects out-of-bounds drafts even before the server sees them', () => {
    const drafts = [draft({ id: 'a', x: 98, width: 20, status: 'CORRECTED' })]
    expect(commitProblems(original, drafts, null, 'scenes/1.webp').map((p) => p.en))
      .toContain('A hotspot is outside the image or has zero size')
  })
})

describe('undo / redo', () => {
  it('walks the history both ways without losing the present', () => {
    let h = { past: [] as number[], present: 0, future: [] as number[] }
    h = pushHistory(h, 1); h = pushHistory(h, 2)
    expect(h.present).toBe(2)
    h = undoHistory(h); expect(h.present).toBe(1)
    h = redoHistory(h); expect(h.present).toBe(2)
    h = undoHistory(undoHistory(h)); expect(h.present).toBe(0)
    expect(undoHistory(h)).toEqual(h)
  })
})

describe('platform summary and report', () => {
  const rows: CaseAuditSummary[] = [
    { case_id: '1', slug: 'train', title: 'Train', title_ar: 'القطار', status: 'PUBLISHED', scene_count: 4, evidence_count: 12, valid_regions: 11, reviewed: 9, correct: 6, corrected: 3, not_visible: 0, image_replacement: 0, manual_review: 0, needs_review: 3, missing_images: 0, images: [], load_errors: 0 },
    { case_id: '2', slug: 'manor', title: 'Manor', title_ar: 'المنزل', status: 'DRAFT', scene_count: 3, evidence_count: 9, valid_regions: 8, reviewed: 4, correct: 2, corrected: 1, not_visible: 1, image_replacement: 0, manual_review: 1, needs_review: 5, missing_images: 1, images: ['missing.webp'], load_errors: 1 }
  ]

  it('aggregates counters and completion', () => {
    const total = summarizePlatform(rows)
    expect(total).toMatchObject({ cases: 2, scenes: 7, evidence: 21, reviewed: 13, needsReview: 8, notVisible: 1, manualReview: 1, missingImages: 1, loadErrors: 1 })
    expect(total.completion).toBe(61.9)
    expect(completionPercent(rows[1])).toBe(44.4)
  })

  it('writes an English and an Arabic report with the manual review queue', () => {
    const en = buildAuditReport(rows, { ar: false, generatedAt: '2026-11-30T00:00:00Z', source: 'test' })
    expect(en).toContain('# Detective evidence visual audit report')
    expect(en).toContain('| Cases | Scenes | Evidence | Reviewed |')
    expect(en).toContain('Manor (`manor`)')
    expect(en).toContain('Only items whose current review says “correct” were visually checked')
    const ar = buildAuditReport(rows, { ar: true, generatedAt: '2026-11-30T00:00:00Z', source: 'اختبار' })
    expect(ar).toContain('# تقرير المراجعة البصرية لأدلة المحقق')
    expect(ar).toContain('المنزل (`manor`)')
    expect(reviewLabel('NOT_VISIBLE_IN_IMAGE', true)).toContain('مش ظاهر')
    expect(reviewLabel('UNREVIEWED', false)).toBe('Not reviewed yet')
  })
})

describe('case-pack V1/V2 compatibility', () => {
  const boxOf = (pack: { scenes: Array<{ evidence: Array<Record<string, unknown>> }> }, boxes: Record<string, Record<string, number>>) => {
    const out: Array<{ key: string; scene: number; rect: { x: number; y: number; width: number; height: number } }> = []
    pack.scenes.forEach((scene, index) => {
      for (const e of scene.evidence) {
        const b = boxes[String(e.key)] ?? (e as Record<string, number>)
        out.push({ key: String(e.key), scene: index + 1, rect: { x: b.x, y: b.y, width: b.width, height: b.height } })
      }
    })
    return out
  }

  it.each(V1)('keeps every hotspot of the v1 pack %s inside the image', (name) => {
    const pack = read(`supabase/seed/packs/${name}.json`)
    const boxes = read(`supabase/seed/packs/${name}.boxes.json`)
    expect(packVersion(pack)).toBe(1)
    expect(validatePack(pack, { boxes }).errors).toEqual([])
    const all = boxOf(pack, boxes)
    expect(all.length).toBeGreaterThan(0)
    for (const { key, rect } of all) {
      const codes = validateRect(rect)
      expect(codes, `${name}:${key}`).not.toContain('out_of_bounds')
      expect(codes, `${name}:${key}`).not.toContain('zero_size')
    }
  })

  it('accepts the room-307 pack and the v2 hybrid fixture', () => {
    const room = read('supabase/seed/packs/room-307.json')
    const all = boxOf(room, {})
    expect(all.length).toBe(12)
    for (const { key, rect } of all) expect(validateRect(rect), key).not.toContain('out_of_bounds')
    const v2 = read('supabase/tests/fixtures/hybrid-mini.json')
    expect(packVersion(v2)).toBe(2)
    expect(validatePack(v2).errors).toEqual([])
    expect(normalizePack(v2).lab_procedures.length).toBeGreaterThan(0)
  })

  it('still catches an out-of-range hotspot in an otherwise valid pack', () => {
    const pack = read('supabase/tests/fixtures/hybrid-mini.json')
    pack.scenes[0].evidence[1].x = 95
    expect(validatePack(pack).errors).toContain('hotspot out of range for towel')
  })
})

describe('replacement images invalidate earlier review decisions', () => {
  const twoItems = [
    evidence({ id: 'ev-a' }),
    evidence({ id: 'ev-b', x: 40, y: 40 })
  ]
  const drafted = toAuditDrafts([
    evidence({ id: 'ev-a', review: { status: 'CORRECT', note: 'blade is visible', image_path_at_review: 'media/old.webp' } }),
    evidence({ id: 'ev-b', x: 40, y: 40, review: { status: 'CORRECTED', note: null, image_path_at_review: 'media/old.webp' } })
  ], 'media/old.webp')

  it('clears every status and keeps the reviewer notes when a new image is staged', () => {
    expect(drafted.map((d) => d.status)).toEqual(['CORRECT', 'CORRECTED'])
    const reset = resetReviewsForImage(drafted)
    expect(reset.map((d) => d.status)).toEqual(['UNREVIEWED', 'UNREVIEWED'])
    expect(reset[0].note).toBe('blade is visible')
    // Coordinates survive, because they are still the reviewer's best placement on the new art.
    expect(reset.map((d) => [d.x, d.y, d.width, d.height])).toEqual(drafted.map((d) => [d.x, d.y, d.width, d.height]))
  })

  it('refuses an image replacement until every evidence item has a fresh decision', () => {
    const reset = resetReviewsForImage(drafted)
    const partial = reset.map((d, i) => (i === 0 ? { ...d, status: 'CORRECT' as const } : d))
    const blocked = commitProblems(twoItems, partial, 'media/new.webp', 'media/old.webp')
    expect(blocked.some((p) => /Replacement image/.test(p.en))).toBe(true)
    expect(blocked.some((p) => /صورة بديلة/.test(p.ar))).toBe(true)

    const complete = reset.map((d) => ({ ...d, status: 'CORRECT' as const }))
    expect(commitProblems(twoItems, complete, 'media/new.webp', 'media/old.webp')).toEqual([])
    // The commit payload must carry every scene item: the server rejects a partial replacement.
    const payload = buildCommitItems(twoItems, complete, 'media/old.webp')
    expect(payload).toHaveLength(twoItems.length)
    expect(new Set(payload.map((p) => p.evidence_id))).toEqual(new Set(twoItems.map((i) => i.id)))
    expect(payload.every((p) => p.old_image_path === 'media/old.webp')).toBe(true)
    // Without a staged image the same drafts are simply a normal review.
    expect(commitProblems(twoItems, partial, null, 'media/old.webp')).toEqual([])
  })

  it('keeps an already-committed image replacement re-verifiable from scratch', () => {
    const scene = auditScene({ sceneId: 'scene-1', imagePath: 'media/new.webp', evidence: twoItems })
    expect(scene.reviewed).toBe(0)
    expect(scene.needsReview).toBe(2)
    expect(scene.completion).toBe(0)
  })
})

describe('evidence search and next/previous navigation', () => {
  const drafts = toAuditDrafts([
    evidence({ id: 'a', evidence_key: 'knife', public_title: 'Knife', public_title_ar: 'سكين', public_description: 'A long blade', public_description_ar: 'نصل طويل' }),
    evidence({ id: 'b', evidence_key: 'towel', public_title: 'Towel', public_title_ar: 'فوطة', public_description: 'Bloodstained towel', public_description_ar: 'فوطة عليها دم' }),
    evidence({ id: 'c', evidence_key: 'glass', public_title: 'Glass', public_title_ar: 'كوب مكسور', public_description: 'Broken glass', public_description_ar: 'كوب مكسور على الأرض' })
  ], 'media/scene.webp')

  it('filters by key, either title and either description, ignoring case and Arabic', () => {
    expect(filterEvidence(drafts, '').map((d) => d.id)).toEqual(['a', 'b', 'c'])
    expect(filterEvidence(drafts, '  KNIFE ').map((d) => d.id)).toEqual(['a'])
    expect(filterEvidence(drafts, 'stained').map((d) => d.id)).toEqual(['b'])
    expect(filterEvidence(drafts, 'كوب').map((d) => d.id)).toEqual(['c'])
    expect(filterEvidence(drafts, 'nothing here')).toEqual([])
  })

  it('steps through the filtered list and stops at both ends', () => {
    const ids = ['a', 'b', 'c']
    expect(neighbourId(ids, null, 1)).toBe('a')
    expect(neighbourId(ids, null, -1)).toBe('c')
    expect(neighbourId(ids, 'a', 1)).toBe('b')
    expect(neighbourId(ids, 'a', -1)).toBe('a')
    expect(neighbourId(ids, 'c', 1)).toBe('c')
    expect(neighbourId([], 'a', 1)).toBeNull()
    // A selected item hidden by the current search falls back to the edge of the filtered list.
    expect(neighbourId(['a'], 'c', 1)).toBe('a')
    expect(neighbourId(['a'], 'c', -1)).toBe('a')
  })
})
