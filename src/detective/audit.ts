/**
 * Detective evidence visual audit — shared, framework-free logic.
 *
 * Everything here is deliberately pure so the admin screens, the commit RPC payload and the
 * tests all use exactly the same rules. Hotspots are always image-relative percentages
 * (0–100); screen pixels only ever exist inside this file as a transient display value.
 */
import { MIN_SIZE, overlaps, type Rect } from './hotspotGeometry'

export type ReviewStatus =
  | 'CORRECT'
  | 'CORRECTED'
  | 'NOT_VISIBLE_IN_IMAGE'
  | 'IMAGE_REPLACEMENT_REQUIRED'
  | 'MANUAL_REVIEW_REQUIRED'

export const REVIEW_STATUSES: readonly ReviewStatus[] = [
  'CORRECT', 'CORRECTED', 'NOT_VISIBLE_IN_IMAGE', 'IMAGE_REPLACEMENT_REQUIRED', 'MANUAL_REVIEW_REQUIRED'
]

/** Statuses that mean "a human must still do something before this evidence is verified". */
export const UNRESOLVED_STATUSES: readonly ReviewStatus[] = [
  'NOT_VISIBLE_IN_IMAGE', 'IMAGE_REPLACEMENT_REQUIRED', 'MANUAL_REVIEW_REQUIRED'
]

const REVIEW_LABEL: Record<ReviewStatus, [string, string]> = {
  // [English, Arabic]
  CORRECT: ['Object found and hotspot covers it', 'الكائن موجود والمربع بيغطيه'],
  CORRECTED: ['Hotspot corrected', 'تم تصحيح المربع'],
  NOT_VISIBLE_IN_IMAGE: ['Object not visible in image', 'الكائن مش ظاهر في الصورة'],
  IMAGE_REPLACEMENT_REQUIRED: ['Image replacement required', 'الصورة محتاجة استبدال'],
  MANUAL_REVIEW_REQUIRED: ['Manual review required', 'محتاج مراجعة يدوية']
}

export function reviewLabel(status: ReviewStatus | 'UNREVIEWED', ar: boolean): string {
  if (status === 'UNREVIEWED') return ar ? 'لسه ما اتراجعش' : 'Not reviewed yet'
  return REVIEW_LABEL[status][ar ? 1 : 0]
}

/** A note is mandatory when the auditor is saying the picture cannot support the evidence. */
export function reviewRequiresNote(status: ReviewStatus): boolean {
  return status === 'NOT_VISIBLE_IN_IMAGE' || status === 'IMAGE_REPLACEMENT_REQUIRED'
}

export type EvidenceReview = {
  status: ReviewStatus
  note: string | null
  image_path_at_review: string | null
  reviewed_at?: string | null
  reviewed_by?: string | null
}

export type AuditEvidenceInput = {
  id: string
  scene_id: string
  evidence_key: string
  internal_title?: string | null
  public_title: string
  public_title_ar: string
  public_description: string | null
  public_description_ar: string | null
  x: number
  y: number
  width: number
  height: number
  review?: EvidenceReview | null
}

export type RectIssueCode = 'zero_size' | 'out_of_bounds' | 'too_small' | 'too_large'
export type AuditIssueCode =
  | RectIssueCode
  | 'missing_description'
  | 'missing_image'
  | 'unreviewed'
  | 'stale_review'
  | 'overlap'
  | 'not_visible'
  | 'image_replacement'
  | 'manual_review'

export type AuditIssue = { code: AuditIssueCode; ar: string; en: string }

const ISSUE_TEXT: Record<AuditIssueCode, [string, string]> = {
  zero_size: ['مربع بطول أو عرض صفر', 'The region has zero width or height'],
  out_of_bounds: ['المربع خارج حدود الصورة', 'The region extends outside the image'],
  too_small: ['المربع صغير جدًا للاعب', 'The region is too small for a player to tap'],
  too_large: ['المربع كبير جدًا ومش محدد', 'The region is too large to identify a specific object'],
  missing_description: ['مفيش وصف للدليل يتطابق مع الصورة', 'The evidence has no description to verify against'],
  missing_image: ['المشهد مالوش صورة', 'The scene has no image'],
  unreviewed: ['محتاج مراجعة بصرية', 'Waiting for a visual review'],
  stale_review: ['الصورة اتغيرت بعد المراجعة', 'The image changed after this review'],
  overlap: ['المربع متداخل مع دليل تاني', 'The region overlaps another evidence hotspot'],
  not_visible: ['الكائن مش ظاهر في الصورة', 'The described object is not visible in the image'],
  image_replacement: ['الصورة مش مناسبة', 'The image needs replacing'],
  manual_review: ['الكائن غامض', 'The object is ambiguous']
}

export const issue = (code: AuditIssueCode): AuditIssue => ({ code, ar: ISSUE_TEXT[code][1], en: ISSUE_TEXT[code][0] })

const r3 = (n: number) => Math.round(n * 1000) / 1000
export const clamp = (n: number, lo: number, hi: number) => Math.min(hi, Math.max(lo, n))
export const rectArea = (r: Rect) => Math.max(0, r.width) * Math.max(0, r.height)
export const sameRect = (a: Rect, b: Rect, epsilon = 0.005) =>
  Math.abs(a.x - b.x) <= epsilon && Math.abs(a.y - b.y) <= epsilon &&
  Math.abs(a.width - b.width) <= epsilon && Math.abs(a.height - b.height) <= epsilon

/** Normalizes to 3 decimals (the database precision) and clamps fully inside the image. */
export function normalizeRect(r: Rect): Rect {
  const width = r3(clamp(r.width, 0, 100))
  const height = r3(clamp(r.height, 0, 100))
  return {
    x: r3(clamp(r.x, 0, 100 - width)),
    y: r3(clamp(r.y, 0, 100 - height)),
    width,
    height
  }
}

/** Structural validation shared by the UI and mirrored by `detective_audit_commit`. */
export function validateRect(r: Rect): RectIssueCode[] {
  const out: RectIssueCode[] = []
  if (![r.x, r.y, r.width, r.height].every((n) => Number.isFinite(n))) return ['out_of_bounds']
  if (r.width <= 0 || r.height <= 0) out.push('zero_size')
  if (r.x < 0 || r.y < 0 || r.x + r.width > 100.001 || r.y + r.height > 100.001) out.push('out_of_bounds')
  if (r.width > 0 && r.height > 0 && (r.width < MIN_SIZE || r.height < MIN_SIZE)) out.push('too_small')
  // A hotspot that covers a quarter of the picture, or a whole edge, is not pointing at an object.
  if (rectArea(r) > 2500 || r.width > 80 || r.height > 80) out.push('too_large')
  return out
}

export const isValidRect = (r: Rect) => validateRect(r).length === 0

export type EvidenceAudit = AuditEvidenceInput & {
  rect: Rect
  status: ReviewStatus | 'UNREVIEWED'
  reviewCurrent: boolean
  needsReview: boolean
  issues: AuditIssue[]
}

export type SceneAuditInput = { sceneId: string; imagePath: string; evidence: AuditEvidenceInput[] }

export type SceneAudit = {
  sceneId: string
  imagePath: string
  evidence: EvidenceAudit[]
  evidenceCount: number
  validRegions: number
  reviewed: number
  needsReview: number
  correct: number
  corrected: number
  notVisible: number
  imageReplacement: number
  manualReview: number
  missingImages: number
  completion: number
  issues: number
}

/** Reviews are only current while the scene image they were made against is unchanged. */
export function isReviewCurrent(review: EvidenceReview | null | undefined, imagePath: string): boolean {
  if (!review) return false
  return (review.image_path_at_review ?? '') === (imagePath ?? '')
}

/** Audits one scene: every evidence item gets its structure, review state and issues. */
export function auditScene(input: SceneAuditInput): SceneAudit {
  const imagePath = input.imagePath ?? ''
  const missingImage = !imagePath.trim()
  const clash = overlaps(input.evidence.map((e) => ({ id: e.id, ...rectOf(e) })))
  const inClash = new Set(clash.flat())

  const evidence: EvidenceAudit[] = input.evidence.map((item) => {
    const rect = rectOf(item)
    const rectIssues = validateRect(rect)
    const review = item.review ?? null
    const reviewCurrent = isReviewCurrent(review, imagePath)
    const issues: AuditIssue[] = rectIssues.map(issue)
    if (!item.public_description?.trim() && !item.public_description_ar?.trim()) issues.push(issue('missing_description'))
    if (missingImage) issues.push(issue('missing_image'))
    if (inClash.has(item.id)) issues.push(issue('overlap'))
    if (!review) issues.push(issue('unreviewed'))
    else if (!reviewCurrent) issues.push(issue('stale_review'))
    else if (review.status === 'NOT_VISIBLE_IN_IMAGE') issues.push(issue('not_visible'))
    else if (review.status === 'IMAGE_REPLACEMENT_REQUIRED') issues.push(issue('image_replacement'))
    else if (review.status === 'MANUAL_REVIEW_REQUIRED') issues.push(issue('manual_review'))

    const status: ReviewStatus | 'UNREVIEWED' = reviewCurrent && review ? review.status : 'UNREVIEWED'
    return {
      ...item,
      rect,
      status,
      reviewCurrent,
      needsReview: !reviewCurrent || status === 'MANUAL_REVIEW_REQUIRED',
      issues
    }
  })

  const count = (predicate: (e: EvidenceAudit) => boolean) => evidence.filter(predicate).length
  const reviewed = count((e) => e.reviewCurrent)
  return {
    sceneId: input.sceneId,
    imagePath,
    evidence,
    evidenceCount: evidence.length,
    validRegions: count((e) => isValidRect(e.rect)),
    reviewed,
    needsReview: count((e) => e.needsReview),
    correct: count((e) => e.status === 'CORRECT'),
    corrected: count((e) => e.status === 'CORRECTED'),
    notVisible: count((e) => e.status === 'NOT_VISIBLE_IN_IMAGE'),
    imageReplacement: count((e) => e.status === 'IMAGE_REPLACEMENT_REQUIRED'),
    manualReview: count((e) => e.status === 'MANUAL_REVIEW_REQUIRED'),
    missingImages: missingImage ? 1 : 0,
    completion: evidence.length ? Math.round((reviewed / evidence.length) * 1000) / 10 : 0,
    issues: evidence.reduce((n, e) => n + e.issues.length, 0)
  }
}

const rectOf = (e: Pick<Rect, 'x' | 'y' | 'width' | 'height'>): Rect => ({ x: e.x, y: e.y, width: e.width, height: e.height })

export type CaseAuditSummary = {
  case_id: string
  slug: string
  title: string
  title_ar: string
  status: string
  updated_at?: string | null
  scene_count: number
  evidence_count: number
  valid_regions: number
  reviewed: number
  correct: number
  corrected: number
  not_visible: number
  image_replacement: number
  manual_review: number
  needs_review: number
  missing_images: number
  images: string[]
  /** Filled by the admin screen after actually loading each scene image. */
  load_errors?: number
}

export function completionPercent(row: Pick<CaseAuditSummary, 'reviewed' | 'evidence_count'>): number {
  if (!row.evidence_count) return 0
  return Math.round((row.reviewed / row.evidence_count) * 1000) / 10
}

export type PlatformAudit = {
  cases: number
  scenes: number
  evidence: number
  reviewed: number
  validRegions: number
  needsReview: number
  correct: number
  corrected: number
  notVisible: number
  imageReplacement: number
  manualReview: number
  missingImages: number
  loadErrors: number
  completion: number
}

export function summarizePlatform(rows: CaseAuditSummary[]): PlatformAudit {
  const sum = (key: keyof CaseAuditSummary) => rows.reduce((n, r) => n + (Number(r[key]) || 0), 0)
  const evidence = sum('evidence_count')
  const reviewed = sum('reviewed')
  return {
    cases: rows.length,
    scenes: sum('scene_count'),
    evidence,
    reviewed,
    validRegions: sum('valid_regions'),
    needsReview: sum('needs_review'),
    correct: sum('correct'),
    corrected: sum('corrected'),
    notVisible: sum('not_visible'),
    imageReplacement: sum('image_replacement'),
    manualReview: sum('manual_review'),
    missingImages: sum('missing_images'),
    loadErrors: sum('load_errors'),
    completion: evidence ? Math.round((reviewed / evidence) * 1000) / 10 : 0
  }
}

// ---------------------------------------------------------------------------
// Display maths. Hotspots are percentages; these convert to and from screen
// pixels without ever letting a screen position reach the database.
// ---------------------------------------------------------------------------

export type Size = { width: number; height: number }
export type Box = { left: number; top: number; width: number; height: number }
export type ViewTransform = { scale: number; offsetX: number; offsetY: number }
export const IDENTITY: ViewTransform = { scale: 1, offsetX: 0, offsetY: 0 }

/** Letterboxed image box inside a container, exactly like CSS `object-fit: contain`. */
export function containBox(image: Size, container: Size): Box {
  const iw = Math.max(1, image.width), ih = Math.max(1, image.height)
  const cw = Math.max(1, container.width), ch = Math.max(1, container.height)
  const scale = Math.min(cw / iw, ch / ih)
  const width = iw * scale, height = ih * scale
  return { left: (cw - width) / 2, top: (ch - height) / 2, width, height }
}

export function scaleAroundCenter(t: ViewTransform, factor: number, maxScale = 6): ViewTransform {
  const scale = clamp(t.scale * factor, 1, maxScale)
  const applied = scale / t.scale
  return {
    scale,
    offsetX: t.scale === 0 ? 0 : t.offsetX * applied,
    offsetY: t.scale === 0 ? 0 : t.offsetY * applied
  }
}

/** Keeps the image covering the frame while zoomed, mirroring SceneViewer's clamp. */
export function clampView(t: ViewTransform, container: Size, maxScale = 6): ViewTransform {
  const scale = clamp(t.scale, 1, maxScale)
  const maxX = (Math.max(1, container.width) * (scale - 1)) / 2
  const maxY = (Math.max(1, container.height) * (scale - 1)) / 2
  return { scale, offsetX: clamp(t.offsetX, -maxX, maxX), offsetY: clamp(t.offsetY, -maxY, maxY) }
}

/** Percent inside the (possibly zoomed and panned) image → screen pixels. */
export function imageToClient(p: { x: number; y: number }, container: Size, t: ViewTransform = IDENTITY): { x: number; y: number } {
  const cx = (p.x / 100) * container.width
  const cy = (p.y / 100) * container.height
  return {
    x: (cx - container.width / 2) * t.scale + container.width / 2 + t.offsetX,
    y: (cy - container.height / 2) * t.scale + container.height / 2 + t.offsetY
  }
}

/** Screen pixels → percent inside the image. The inverse of `imageToClient`. */
export function clientToImage(client: { x: number; y: number }, container: Size, t: ViewTransform = IDENTITY): { x: number; y: number } {
  const x = (client.x - t.offsetX - container.width / 2) / t.scale + container.width / 2
  const y = (client.y - t.offsetY - container.height / 2) / t.scale + container.height / 2
  return { x: (x / container.width) * 100, y: (y / container.height) * 100 }
}

/** Pointer event → percent, taking the element's client rect and view transform into account. */
export function pointerToPercent(clientX: number, clientY: number, rect: Box, t: ViewTransform = IDENTITY): { x: number; y: number } {
  return clientToImage({ x: clientX - rect.left, y: clientY - rect.top }, { width: rect.width, height: rect.height }, t)
}

/** Percent inside a letterboxed (`contain`) image → pixels relative to the container. */
export function percentToContained(p: { x: number; y: number }, image: Size, container: Size): { x: number; y: number } {
  const b = containBox(image, container)
  return { x: b.left + (p.x / 100) * b.width, y: b.top + (p.y / 100) * b.height }
}

/** Pixels relative to a letterboxed container → percent inside the image (null when outside it). */
export function containedToPercent(p: { x: number; y: number }, image: Size, container: Size): { x: number; y: number } | null {
  const b = containBox(image, container)
  if (!b.width || !b.height) return null
  const x = ((p.x - b.left) / b.width) * 100
  const y = ((p.y - b.top) / b.height) * 100
  if (x < 0 || x > 100 || y < 0 || y > 100) return null
  return { x, y }
}

// ---------------------------------------------------------------------------
// Commit diffing and validation (client side mirrors the RPC)
// ---------------------------------------------------------------------------

export type AuditDraft = AuditEvidenceInput & { status: ReviewStatus | 'UNREVIEWED'; note: string }

/** Editor starting state. A review made against a previous image is stale and starts unreviewed. */
export function toAuditDrafts(items: AuditEvidenceInput[], imagePath: string): AuditDraft[] {
  return items.map((e) => ({
    ...e,
    status: isReviewCurrent(e.review ?? null, imagePath) ? (e.review?.status ?? 'UNREVIEWED') : 'UNREVIEWED',
    note: e.review?.note ?? ''
  }))
}

/**
 * Every visual decision belongs to the image it was made on. Staging a replacement image therefore
 * clears the statuses: the reviewer has to look at the new picture before approving anything.
 * Notes are kept because they usually still describe the object, not the old pixels.
 */
export function resetReviewsForImage(drafts: AuditDraft[]): AuditDraft[] {
  return drafts.map((d) => ({ ...d, status: 'UNREVIEWED' }))
}

/** Case-insensitive evidence search over both titles, the key and both descriptions. */
export function filterEvidence<T extends {
  evidence_key?: string | null
  public_title?: string | null
  public_title_ar?: string | null
  public_description?: string | null
  public_description_ar?: string | null
}>(items: T[], query: string): T[] {
  const q = query.trim().toLowerCase()
  if (!q) return items
  return items.filter((i) => [i.evidence_key, i.public_title, i.public_title_ar, i.public_description, i.public_description_ar]
    .some((v) => (v ?? '').toLowerCase().includes(q)))
}

/** Next/previous id in a list, stopping at the ends instead of wrapping to the other side. */
export function neighbourId(ids: string[], current: string | null, delta: 1 | -1): string | null {
  if (!ids.length) return null
  const index = current ? ids.indexOf(current) : -1
  if (index < 0) return ids[delta > 0 ? 0 : ids.length - 1]
  return ids[Math.min(ids.length - 1, Math.max(0, index + delta))] ?? null
}

export type AuditChange = {
  evidenceId: string
  titleAr: string
  title: string
  description: string | null
  descriptionAr: string | null
  oldRect: Rect
  newRect: Rect
  moved: boolean
  status: ReviewStatus
  note: string | null
  previousStatus: ReviewStatus | 'UNREVIEWED'
}

export type CommitItem = {
  evidence_id: string
  old_x: number
  old_y: number
  old_width: number
  old_height: number
  x: number
  y: number
  width: number
  height: number
  status: ReviewStatus
  note: string | null
  old_image_path: string
}

export type CommitProblem = { evidenceId: string | null; ar: string; en: string }

/** Every item that will be written: reviewed, moved, or explicitly flagged. */
export function buildChanges(items: AuditEvidenceInput[], drafts: AuditDraft[]): AuditChange[] {
  const original = new Map(items.map((i) => [i.id, i]))
  const out: AuditChange[] = []
  for (const d of drafts) {
    const before = original.get(d.id)
    if (!before) continue
    if (d.status === 'UNREVIEWED' && sameRect(rectOf(before), rectOf(d))) continue
    out.push({
      evidenceId: d.id,
      titleAr: d.public_title_ar,
      title: d.public_title,
      description: d.public_description,
      descriptionAr: d.public_description_ar,
      oldRect: rectOf(before),
      newRect: normalizeRect(rectOf(d)),
      moved: !sameRect(rectOf(before), rectOf(d)),
      status: d.status === 'UNREVIEWED' ? 'MANUAL_REVIEW_REQUIRED' : d.status,
      note: d.note.trim() || null,
      previousStatus: before.review?.status ?? 'UNREVIEWED'
    })
  }
  return out
}

/** Blocking problems. Anything listed here stops the commit instead of guessing. */
export function commitProblems(items: AuditEvidenceInput[], drafts: AuditDraft[], pendingImage: string | null = null, _currentImage = ''): CommitProblem[] {
  const out: CommitProblem[] = []
  const original = new Map(items.map((i) => [i.id, i]))
  // A replacement image moves the ground under every hotspot: the commit must carry a fresh
  // decision for all of them, because the server records those decisions against the new image.
  if (pendingImage && drafts.some((d) => d.status === 'UNREVIEWED')) {
    const waiting = drafts.filter((d) => d.status === 'UNREVIEWED').length
    out.push({
      evidenceId: null,
      ar: `الصورة بديلة: راجع كل الأدلة (${waiting}) على الصورة الجديدة قبل الحفظ`,
      en: `Replacement image: review all ${waiting} remaining evidence item(s) on the new image before committing`
    })
  }
  for (const d of drafts) {
    const before = original.get(d.id)
    if (!before) continue
    // Validate the draft as the reviewer left it; normalizing first would silently clamp an
    // out-of-image box instead of rejecting it.
    const rectIssues = validateRect(rectOf(d))
    if (rectIssues.includes('zero_size') || rectIssues.includes('out_of_bounds')) {
      out.push({ evidenceId: d.id, ar: 'المربع خارج حدود الصورة أو بطول صفر', en: 'A hotspot is outside the image or has zero size' })
    }
    const moved = !sameRect(rectOf(before), rectOf(d))
    if (moved && d.status !== 'CORRECTED') {
      out.push({ evidenceId: d.id, ar: 'حرّكت المربع: لازم تختار «تم تصحيح المربع»', en: 'You moved a hotspot: mark it “Hotspot corrected”' })
    }
    if (moved && (d.status === 'NOT_VISIBLE_IN_IMAGE' || d.status === 'IMAGE_REPLACEMENT_REQUIRED')) {
      out.push({ evidenceId: d.id, ar: 'ماينفعش تحرّك مربع لدليل مش ظاهر أو محتاج صورة جديدة', en: 'Do not move a hotspot you marked as not visible or needing a new image' })
    }
    if (d.status !== 'UNREVIEWED' && reviewRequiresNote(d.status) && !d.note.trim()) {
      out.push({ evidenceId: d.id, ar: 'الحالة دي محتاجة ملاحظة مكتوبة', en: 'This status needs a written note' })
    }
  }
  return out
}

export function buildCommitItems(items: AuditEvidenceInput[], drafts: AuditDraft[], currentImage: string): CommitItem[] {
  const original = new Map(items.map((i) => [i.id, i]))
  return buildChanges(items, drafts).map((change) => {
    const before = original.get(change.evidenceId)!
    const d = drafts.find((x) => x.id === change.evidenceId)!
    const rect = normalizeRect(rectOf(d))
    return {
      evidence_id: d.id,
      old_x: r3(before.x), old_y: r3(before.y), old_width: r3(before.width), old_height: r3(before.height),
      x: rect.x, y: rect.y, width: rect.width, height: rect.height,
      status: change.status,
      note: change.note,
      old_image_path: currentImage
    }
  })
}

// ---------------------------------------------------------------------------
// Undo / redo history
// ---------------------------------------------------------------------------

export type History<T> = { past: T[]; present: T; future: T[] }

export function pushHistory<T>(h: History<T>, next: T, limit = 60): History<T> {
  return { past: [...h.past, h.present].slice(-limit), present: next, future: [] }
}
export function undoHistory<T>(h: History<T>): History<T> {
  if (!h.past.length) return h
  return { past: h.past.slice(0, -1), present: h.past[h.past.length - 1], future: [h.present, ...h.future].slice(0, 60) }
}
export function redoHistory<T>(h: History<T>): History<T> {
  if (!h.future.length) return h
  return { past: [...h.past, h.present].slice(-60), present: h.future[0], future: h.future.slice(1) }
}

// ---------------------------------------------------------------------------
// Markdown report (used by the admin export and by the committed report)
// ---------------------------------------------------------------------------

const n = (v: number) => (Number.isInteger(v) ? String(v) : v.toFixed(3).replace(/0+$/, '').replace(/\.$/, ''))

export function buildAuditReport(rows: CaseAuditSummary[], opts: { ar: boolean; generatedAt: string; source: string }): string {
  const total = summarizePlatform(rows)
  const ar = opts.ar
  const L = ar
    ? {
        title: 'تقرير المراجعة البصرية لأدلة المحقق',
        generated: 'اتولّد في', source: 'المصدر',
        summary: 'ملخص المنصة', cases: 'القضايا', scenes: 'المشاهد', evidence: 'الأدلة',
        reviewed: 'اتراجعت', valid: 'مناطق سليمة', needs: 'محتاجة مراجعة',
        correct: 'صحيحة', corrected: 'اتصححت', notVisible: 'مش ظاهرة في الصورة',
        replace: 'محتاجة صورة بديلة', manual: 'مراجعة يدوية', missingImages: 'صور ناقصة', loadErrors: 'صور مش بتحمّل',
        completion: 'نسبة الإنجاز', table: 'حسب القضية', case: 'القضية', status: 'الحالة', done: 'الإنجاز',
        note: 'الحالات اللي اتقال عليها «صحيحة» اتراجعت بصريًا بواسطة مسؤول. الباقي لسه محتاج مراجعة.',
        queue: 'قائمة المراجعة اليدوية', none: 'مفيش بنود معلّقة.',
        unresolved: 'بنود لسه محتاجة قرار'
      }
    : {
        title: 'Detective evidence visual audit report',
        generated: 'Generated', source: 'Source',
        summary: 'Platform summary', cases: 'Cases', scenes: 'Scenes', evidence: 'Evidence',
        reviewed: 'Reviewed', valid: 'Valid regions', needs: 'Needs review',
        correct: 'Correct', corrected: 'Corrected', notVisible: 'Not visible in image',
        replace: 'Image replacement', manual: 'Manual review', missingImages: 'Missing images', loadErrors: 'Image load errors',
        completion: 'Completion', table: 'By case', case: 'Case', status: 'Status', done: 'Completion',
        note: 'Only items whose current review says “correct” were visually checked by an administrator. Everything else still needs review.',
        queue: 'Manual review queue', none: 'No unresolved items.',
        unresolved: 'Items awaiting a decision'
      }

  const lines: string[] = []
  lines.push(`# ${L.title}`)
  lines.push('')
  lines.push(`- ${L.generated}: ${opts.generatedAt}`)
  lines.push(`- ${L.source}: ${opts.source}`)
  lines.push('')
  lines.push(`## ${L.summary}`)
  lines.push('')
  lines.push(`| ${L.cases} | ${L.scenes} | ${L.evidence} | ${L.reviewed} | ${L.valid} | ${L.needs} | ${L.correct} | ${L.corrected} | ${L.notVisible} | ${L.replace} | ${L.manual} | ${L.missingImages} | ${L.loadErrors} | ${L.completion} |`)
  lines.push('| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |')
  lines.push(`| ${total.cases} | ${total.scenes} | ${total.evidence} | ${total.reviewed} | ${total.validRegions} | ${total.needsReview} | ${total.correct} | ${total.corrected} | ${total.notVisible} | ${total.imageReplacement} | ${total.manualReview} | ${total.missingImages} | ${total.loadErrors} | ${n(total.completion)}% |`)
  lines.push('')
  lines.push(`> ${L.note}`)
  lines.push('')
  lines.push(`## ${L.table}`)
  lines.push('')
  lines.push(`| ${L.case} | ${L.status} | ${L.scenes} | ${L.evidence} | ${L.valid} | ${L.reviewed} | ${L.needs} | ${L.notVisible} | ${L.replace} | ${L.manual} | ${L.missingImages} | ${L.loadErrors} | ${L.done} |`)
  lines.push('| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |')
  for (const row of rows) {
    const label = ar ? row.title_ar || row.title : row.title || row.title_ar
    lines.push(`| ${label} (\`${row.slug}\`) | ${row.status} | ${row.scene_count} | ${row.evidence_count} | ${row.valid_regions} | ${row.reviewed} | ${row.needs_review} | ${row.not_visible} | ${row.image_replacement} | ${row.manual_review} | ${row.missing_images} | ${row.load_errors ?? 0} | ${n(completionPercent(row))}% |`)
  }
  lines.push('')
  lines.push(`## ${L.queue}`)
  lines.push('')
  const queue = rows.filter((r) => r.needs_review > 0 || r.not_visible > 0 || r.image_replacement > 0 || r.manual_review > 0 || r.missing_images > 0)
  if (!queue.length) lines.push(L.none)
  else {
    lines.push(`| ${L.case} | ${L.needs} | ${L.notVisible} | ${L.replace} | ${L.manual} | ${L.missingImages} |`)
    lines.push('| --- | ---: | ---: | ---: | ---: | ---: |')
    for (const row of queue) {
      const label = ar ? row.title_ar || row.title : row.title || row.title_ar
      lines.push(`| ${label} (\`${row.slug}\`) | ${row.needs_review} | ${row.not_visible} | ${row.image_replacement} | ${row.manual_review} | ${row.missing_images} |`)
    }
  }
  lines.push('')
  return lines.join('\n')
}
