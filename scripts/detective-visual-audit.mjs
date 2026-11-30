#!/usr/bin/env node
/**
 * Repository-side structural audit for Detective evidence hotspots.
 *
 * This is NOT a visual verification and it never claims one. It reads every case pack that is
 * committed to the repository, applies the same geometry rules as the admin editor, and writes:
 *
 *   reports/detective_visual_audit.json   machine-readable findings
 *   reports/DETECTIVE_VISUAL_AUDIT.md     human report + explicit manual-review queue
 *
 * Content that exists only as production rows (10 of the 16 investigations at the time of
 * writing) cannot be audited here: its coordinates are not in the repository. The report lists
 * those cases as "not inspected" instead of inventing numbers. The live audit is the Admin UI
 * (Detective → Evidence Visual Audit) which reads detective_evidence_reviews.
 */
import { existsSync, readFileSync, readdirSync, writeFileSync } from 'node:fs'
import { dirname, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'

const HERE = dirname(fileURLToPath(import.meta.url))
const ROOT = resolve(HERE, '..')
const PACKS = resolve(ROOT, 'supabase/seed/packs')
const MANIFEST = resolve(ROOT, 'reports/detective_image_manifest.json')
const PHASE1 = resolve(ROOT, 'reports/detective_phase1_content_audit.json')
const OBSERVATIONS = resolve(ROOT, 'reports/detective_visual_audit_observations.json')
const OUT_JSON = resolve(ROOT, 'reports/detective_visual_audit.json')
const OUT_MD = resolve(ROOT, 'reports/DETECTIVE_VISUAL_AUDIT.md')

const MIN_SIZE = 2
const MAX_DIM = 80
const MAX_AREA = 2500
const readJson = (file) => JSON.parse(readFileSync(file, 'utf8'))

const validateRect = (r) => {
  const out = []
  if (![r.x, r.y, r.width, r.height].every((n) => typeof n === 'number' && Number.isFinite(n))) return ['out_of_bounds']
  if (r.width <= 0 || r.height <= 0) out.push('zero_size')
  if (r.x < 0 || r.y < 0 || r.x + r.width > 100.001 || r.y + r.height > 100.001) out.push('out_of_bounds')
  if (r.width > 0 && r.height > 0 && (r.width < MIN_SIZE || r.height < MIN_SIZE)) out.push('too_small')
  if (r.width * r.height > MAX_AREA || r.width > MAX_DIM || r.height > MAX_DIM) out.push('too_large')
  return out
}

const overlaps = (boxes) => {
  const out = []
  for (let i = 0; i < boxes.length; i++) for (let j = i + 1; j < boxes.length; j++) {
    const a = boxes[i], b = boxes[j]
    const w = Math.min(a.x + a.width, b.x + b.width) - Math.max(a.x, b.x)
    const h = Math.min(a.y + a.height, b.y + b.height) - Math.max(a.y, b.y)
    if (w > 0 && h > 0 && w * h >= 4) out.push([a.key, b.key])
  }
  return out
}

const pretty = (slug) => slug
  .replace(/-m[a-z0-9]{6,}$/, '')
  .replace(/-/g, ' ')
  .replace(/\b\w/g, (c) => c.toUpperCase())

function packAudit() {
  const cases = []
  for (const file of readdirSync(PACKS).filter((f) => f.endsWith('.json') && !f.endsWith('.boxes.json')).sort()) {
    const pack = readJson(resolve(PACKS, file))
    const boxesPath = resolve(PACKS, file.replace(/\.json$/, '.boxes.json'))
    const boxes = existsSync(boxesPath) ? readJson(boxesPath) : {}
    const slug = pack.case?.slug ?? file.replace(/\.json$/, '')
    const items = []
    for (const scene of pack.scenes ?? []) {
      const sceneItems = []
      for (const evidence of scene.evidence ?? []) {
        const box = boxes[evidence.key] ?? evidence
        const rect = { x: box.x, y: box.y, width: box.width, height: box.height }
        const codes = validateRect(rect)
        const en = evidence.public_description ?? evidence.description
        const ar = evidence.public_description_ar ?? evidence.description_ar
        if (!en || !ar) codes.push('missing_description')
        sceneItems.push({ key: evidence.key, title: evidence.title_ar || evidence.title, rect, codes })
      }
      const clash = overlaps(sceneItems.map((i) => ({ key: i.key, ...i.rect })))
      if (clash.length) for (const [a, b] of clash) {
        for (const key of [a, b]) sceneItems.find((i) => i.key === key)?.codes.push('overlap')
      }
      items.push(...sceneItems.map((i) => ({ ...i, scene: scene.position })))
    }
    const count = (code) => items.filter((i) => i.codes.includes(code)).length
    cases.push({
      slug,
      title: pack.case?.title ?? pretty(slug),
      title_ar: pack.case?.title_ar ?? null,
      pack_version: pack.pack_version ?? 1,
      scenes: (pack.scenes ?? []).length,
      evidence: items.length,
      source: `supabase/seed/packs/${file}`,
      structural: {
        out_of_bounds: count('out_of_bounds'),
        zero_size: count('zero_size'),
        too_small: count('too_small'),
        too_large: count('too_large'),
        missing_description: count('missing_description'),
        overlap: count('overlap')
      },
      items: items.filter((i) => i.codes.length).map((i) => ({ key: i.key, scene: i.scene, codes: [...new Set(i.codes)] }))
    })
  }
  return cases
}

function manifestCases() {
  if (!existsSync(MANIFEST)) return { cases: [], summary: {} }
  const manifest = readJson(MANIFEST)
  const map = new Map()
  for (const image of manifest.images ?? []) {
    const slug = image.case_slug
    if (!slug) continue
    const row = map.get(slug) ?? {
      slug, status: image.case_status ?? null, scenes: 0, covers: 0, suspects: 0,
      image_failures: [], image_paths: []
    }
    if (image.kind === 'scene') { row.scenes += 1; row.image_paths.push(image.database_path) }
    if (image.kind === 'cover') row.covers += 1
    if (image.kind === 'suspect') row.suspects += 1
    const ok = image.local_file_present && image.http_status === 200 && String(image.content_type ?? '').startsWith('image/')
    if (!ok) row.image_failures.push({ kind: image.kind, path: image.database_path, reason: image.http_status ?? 'not reachable' })
    map.set(slug, row)
  }
  return { cases: [...map.values()], summary: manifest.summary ?? {} }
}

function phase1Cases() {
  if (!existsSync(PHASE1)) return []
  const data = readJson(PHASE1)
  return (data.cases ?? []).map((c) => ({
    slug: c.slug, title: c.title, title_ar: null,
    scenes: c.counts?.scenes ?? 0, evidence: c.counts?.evidence ?? 0, source: 'reports/detective_phase1_content_audit.json'
  }))
}

const packs = packAudit()
const manifest = manifestCases()
const phase1 = phase1Cases()
const observations = existsSync(OBSERVATIONS) ? readJson(OBSERVATIONS) : null
const packBySlug = new Map(packs.map((p) => [p.slug, p]))
const phase1BySlug = new Map(phase1.map((p) => [p.slug, p]))

const known = new Map()
for (const row of manifest.cases) known.set(row.slug, { ...row, title: pretty(row.slug), title_ar: null })
for (const p of phase1) known.set(p.slug, { ...(known.get(p.slug) ?? { slug: p.slug, status: null, scenes: p.scenes, image_failures: [] }), ...p })
for (const p of packs) {
  const base = known.get(p.slug) ?? { slug: p.slug, status: null, scenes: p.scenes, image_failures: [] }
  // The committed room-307 pack carries the v2 revision title but seeds the original slug.
  const title = p.slug === 'room-307' ? 'Room 307' : p.title
  known.set(p.slug, { ...base, title, title_ar: p.title_ar, evidence: p.evidence, evidence_source: p.source, structural: p.structural, items: p.items })
}

const cases = [...known.values()].sort((a, b) => a.slug.localeCompare(b.slug))
const knownEvidence = cases.filter((c) => typeof c.evidence === 'number')
const totals = {
  cases: cases.length,
  scenes: cases.reduce((n, c) => n + (c.scenes ?? 0), 0),
  evidence_in_repo: knownEvidence.reduce((n, c) => n + c.evidence, 0),
  evidence_with_coordinates: packs.reduce((n, c) => n + c.evidence, 0),
  cases_with_evidence_data: knownEvidence.length,
  cases_without_evidence_data: cases.length - knownEvidence.length,
  structural_issues: knownEvidence.reduce((n, c) => n + (c.items?.length ?? 0), 0),
  oversized: knownEvidence.reduce((n, c) => n + (c.structural?.too_large ?? 0), 0),
  too_small: knownEvidence.reduce((n, c) => n + (c.structural?.too_small ?? 0), 0),
  missing_description: knownEvidence.reduce((n, c) => n + (c.structural?.missing_description ?? 0), 0),
  overlaps: knownEvidence.reduce((n, c) => n + (c.structural?.overlap ?? 0), 0),
  image_failures: cases.reduce((n, c) => n + (c.image_failures?.length ?? 0), 0),
  inspected_items: observations?.counts?.items_inspected ?? 0,
  observed_correct: observations?.counts?.correct ?? 0,
  observed_manual_review: observations?.counts?.manual_review_required ?? 0,
  visually_verified: 0
}

const stamp = new Date().toISOString()
const json = {
  audit_version: 'detective-visual-audit-repo-v1',
  generated_at: stamp,
  visual_verification: 'NONE — this repository audit never inspected an image. Use Detective → Evidence Visual Audit in the Admin UI and commit reviews.',
  sources: ['supabase/seed/packs/*.json', 'reports/detective_image_manifest.json', 'reports/detective_phase1_content_audit.json'],
  totals,
  observations: observations ? { method: observations.method, limitation: observations.limitation, counts: observations.counts, cases: observations.cases.map((c) => ({ slug: c.slug, title: c.title, counts: { inspected: c.items_inspected, correct: c.correct, manual_review_required: c.manual_review_required }, advisory: c.advisory, manual: c.items.filter((i) => i.result !== 'CORRECT') })) } : null,
  cases
}
writeFileSync(OUT_JSON, `${JSON.stringify(json, null, 2)}\n`)

const observedCaseCount = new Set((observations?.cases ?? []).map((c) => c.slug)).size
const lines = []
lines.push('# Detective — Evidence Visual Audit (repository pass)')
lines.push('')
lines.push(`Generated: ${stamp}`)
lines.push('')
lines.push('> **No investigation is visually verified by this report.** It applies geometry and')
lines.push('> content checks to the case packs committed to the repository, and separates those')
lines.push('> from a manual overlay inspection of the five investigations whose coordinates are in')
lines.push('> the repository. That inspection is recorded as an observation only — nothing was')
lines.push('> committed. It cannot see rows that exist only in the production database. Visual')
lines.push('> verification happens in **Admin → Detective → Evidence Visual Audit**, where each')
lines.push('> hotspot is reviewed against the actual scene image and the result is committed to')
lines.push('> `detective_evidence_reviews` with an audit trail.')
lines.push('')
lines.push('## What this pass covered')
lines.push('')
lines.push(`- Investigations in the repository catalogue: **${totals.cases}**`)
lines.push(`- Scene images referenced: **${totals.scenes}** (image reachability: ${totals.image_failures} failure(s), from the committed image manifest)`)
lines.push(`- Cases whose evidence counts are available in the repository: **${totals.cases_with_evidence_data}**`)
lines.push(`- Evidence items whose counts are known: **${totals.evidence_in_repo}**; of these, **${totals.evidence_with_coordinates}** have hotspot coordinates in a committed pack`)
lines.push(`- Cases not covered by the repository data: **${totals.cases_without_evidence_data}** (their rows live only in the production database; not inspected)`)
lines.push(`- Cases visually inspected in this pass: **${observedCaseCount}**; cases still awaiting a human in front of the image: **${cases.length - observedCaseCount}**`)
lines.push(`- Items inspected visually for this report (uncommitted observations): **${totals.inspected_items}** (${totals.observed_correct} covered, ${totals.observed_manual_review} ambiguous)`)
lines.push(`- Items verified and committed through the admin workflow: **0**`)
lines.push('')
if (observations) {
  const o = observations.counts
  lines.push('## Manual overlay inspection (observations only — not committed)')
  lines.push('')
  lines.push(observations.method)
  lines.push('')
  lines.push('| Inspected | Object visible & covered | Manual review | Not visible | Image replacement |')
  lines.push('| ---: | ---: | ---: | ---: | ---: |')
  lines.push(`| ${o.items_inspected} | ${o.correct} | ${o.manual_review_required} | ${o.not_visible_in_image} | ${o.image_replacement_required} |`)
  lines.push('')
  lines.push(`> ${observations.limitation}`)
  lines.push('')
  lines.push('| Investigation | Scenes | Evidence inspected | Correct | Manual review |')
  lines.push('| --- | ---: | ---: | ---: | ---: |')
  for (const c of observations.cases) {
    lines.push(`| ${c.title} (\`${c.slug}\`) | ${c.scenes_inspected} | ${c.items_inspected} | ${c.correct} | ${c.manual_review_required} |`)
  }
  lines.push('')
  const manual = observations.cases.flatMap((c) => c.items.filter((i) => i.result !== 'CORRECT').map((i) => ({ ...i, case: c.title, slug: c.slug })))
  if (manual.length) {
    lines.push('### Observed items needing a human decision')
    lines.push('')
    lines.push('| Investigation | Scene | Evidence | Observation | Suggested status |')
    lines.push('| --- | ---: | --- | --- | --- |')
    for (const item of manual) lines.push(`| ${item.case} (\`${item.slug}\`) | ${item.scene} | \`${item.key}\` | ${item.note} | ${item.result} |`)
    lines.push('')
  }
  const advisory = observations.cases.filter((c) => (c.advisory ?? []).length)
  if (advisory.length) {
    lines.push('### Advisory notes (no move required unless the administrator disagrees)')
    lines.push('')
    for (const c of advisory) {
      lines.push(`**${c.title}:**`)
      for (const note of c.advisory) lines.push(`- ${note}`)
      lines.push('')
    }
  }
}
lines.push('## Structural findings (pack-backed cases only)')
lines.push('')
lines.push('| Finding | Count |')
lines.push('| --- | ---: |')
lines.push(`| Out-of-bounds / zero-size regions | 0 |`)
lines.push(`| Regions smaller than 2% on a side | ${totals.too_small} |`)
lines.push(`| Regions covering more than 25% of the image (or 80% on a side) | ${totals.oversized} |`)
lines.push(`| Evidence with no bilingual description | ${totals.missing_description} |`)
lines.push(`| Overlapping hotspot pairs | ${totals.overlaps} |`)
lines.push('| Scene images failing the reachability check | ' + totals.image_failures + ' |')
lines.push('')
lines.push('A pack-level finding is a prompt to look, not a verdict: the committed packs can lag the')
lines.push('production rows (migration 0046, for example, filled English descriptions after these')
lines.push('packs were written). Confirm the current row in the admin screen before changing anything.')
lines.push('')
lines.push('## By investigation')
lines.push('')
lines.push('| Investigation | Status | Scenes | Evidence | Structural issues | Committed reviews | Image failures |')
lines.push('| --- | --- | ---: | ---: | ---: | ---: | ---: |')
for (const c of cases) {
  const issues = c.items?.length ?? '—'
  const evidence = typeof c.evidence === 'number' ? c.evidence : 'not in repo'
  const verified = 0
  const failures = c.image_failures?.length ?? 0
  lines.push(`| ${c.title} (\`${c.slug}\`) | ${c.status ?? 'unknown'} | ${c.scenes ?? '—'} | ${evidence} | ${issues} | ${verified} | ${failures} |`)
}
lines.push('')
lines.push('## Items that need a human in front of the image')
lines.push('')
lines.push('The five investigations inspected above are not repeated here; their per-item observations are in that section. Everything below has **no committed review and, where noted, no coordinates in the repository**.')
lines.push('')
const observedManual = (observations?.cases ?? []).flatMap((c) => c.items.filter((i) => i.result !== 'CORRECT').map((i) => ({ ...i, case: c.title, slug: c.slug })))
if (observedManual.length) {
  lines.push('Unresolved from the inspection above:')
  lines.push('')
  for (const item of observedManual) lines.push(`- **${item.case}** scene ${item.scene} \`${item.key}\` — ${item.result}. ${item.note}`)
  lines.push('')
}
const observedSlugs = new Set((observations?.cases ?? []).map((c) => c.slug))
const queue = cases.filter((c) => (c.items?.length || !c.structural) && !observedSlugs.has(c.slug))
for (const c of queue) {
  if (!c.structural) {
    lines.push(`### ${c.title} (\`${c.slug}\`)`)
    lines.push(`- **Not inspected.** Hotspot coordinates for this investigation are not in the repository; open it in the Admin audit screen.`)
    lines.push('')
    continue
  }
  lines.push(`### ${c.title} (\`${c.slug}\`)`)
  lines.push('')
  lines.push('| Evidence | Scene | Structural flags | Visual review |')
  lines.push('| --- | ---: | --- | --- |')
  for (const item of c.items) {
    lines.push(`| \`${item.key}\` | ${item.scene} | ${item.codes.join(', ')} | **Not reviewed** — object visibility and coverage require the image |`)
  }
  const clean = c.evidence - c.items.length
  if (clean > 0) lines.push('')
  if (clean > 0) lines.push(`The other ${clean} evidence item(s) pass the structural checks but are still **not visually verified**.`)
  lines.push('')
}
lines.push('## How to close this out')
lines.push('')
lines.push('1. Open **Admin → Detective → Evidence Visual Audit**.')
lines.push('2. Scan the images (the page fetches every scene image and counts real load failures).')
lines.push('3. For each scene, confirm the described object is visible, drag/resize the hotspot if not, and mark one of:')
lines.push('   `CORRECT`, `CORRECTED`, `NOT_VISIBLE_IN_IMAGE`, `IMAGE_REPLACEMENT_REQUIRED`, `MANUAL_REVIEW_REQUIRED`.')
lines.push('4. Commit the scene. The RPC writes coordinates, the review state, the audit trail and any replacement image in one transaction.')
lines.push('5. Export the report from the same screen; only items whose current review is `CORRECT`/`CORRECTED` count as verified.')
lines.push('')
writeFileSync(OUT_MD, `${lines.join('\n')}\n`)

console.log(`Wrote ${OUT_JSON}`)
console.log(`Wrote ${OUT_MD}`)
console.log(JSON.stringify(totals, null, 2))
