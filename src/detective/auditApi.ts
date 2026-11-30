import { supabase } from '../lib/supabase'
import type { AuditEvidenceInput, CaseAuditSummary, CommitItem, EvidenceReview, ReviewStatus } from './audit'

export type AuditCase = {
  id: string
  slug: string
  title: string
  title_ar: string
  status: string
  cover_image_path?: string | null
}

export type AuditScene = {
  id: string
  position: number
  title: string
  title_ar: string
  image_path: string
  introduction?: string | null
  introduction_ar?: string | null
}

export type AuditCaseDetail = {
  case: AuditCase
  version: { id: string; version_number: number; status: string } | null
  scenes: AuditScene[]
  evidence: AuditEvidenceInput[]
  reviews: Record<string, EvidenceReview>
}

const EVIDENCE_COLS = 'id,scene_id,evidence_key,internal_title,public_title,public_title_ar,public_description,public_description_ar,x,y,width,height'

const must = <T>(result: { data: T | null; error: { message: string } | null }): T => {
  if (result.error) throw new Error(result.error.message)
  if (result.data === null) throw new Error('No data returned')
  return result.data
}

/** Every investigation (published, draft, archived) with its audit counters. */
export async function loadAuditOverview(): Promise<CaseAuditSummary[]> {
  return must(await supabase.rpc('detective_audit_overview')) as CaseAuditSummary[]
}

export async function loadAuditCase(caseId: string): Promise<AuditCaseDetail> {
  const c = await supabase.from('detective_cases')
    .select('id,slug,title,title_ar,status,cover_image_path')
    .eq('id', caseId).single()
  if (c.error) throw new Error(c.error.message)
  const versions = await supabase.from('detective_case_versions')
    .select('id,version_number,status')
    .eq('case_id', caseId).order('version_number', { ascending: false }).limit(1)
  if (versions.error) throw new Error(versions.error.message)
  const version = versions.data?.[0] ?? null
  if (!version) return { case: c.data as AuditCase, version: null, scenes: [], evidence: [], reviews: {} }

  const scenes = await supabase.from('detective_scenes')
    .select('id,position,title,title_ar,image_path,introduction,introduction_ar')
    .eq('version_id', version.id).order('position')
  if (scenes.error) throw new Error(scenes.error.message)
  const list = (scenes.data ?? []) as AuditScene[]

  const evidence = list.length
    ? await supabase.from('detective_evidence').select(EVIDENCE_COLS).in('scene_id', list.map((s) => s.id))
    : { data: [], error: null }
  if (evidence.error) throw new Error(evidence.error.message)
  const rows = (evidence.data ?? []) as AuditEvidenceInput[]

  const ids = rows.map((r) => r.id)
  const reviews = ids.length
    ? await supabase.from('detective_evidence_reviews')
        .select('evidence_id,status,note,image_path_at_review,reviewed_at,reviewed_by').in('evidence_id', ids)
    : { data: [], error: null }
  if (reviews.error) throw new Error(reviews.error.message)

  const map: Record<string, EvidenceReview> = {}
  for (const row of (reviews.data ?? []) as Array<EvidenceReview & { evidence_id: string }>) {
    const { evidence_id, ...review } = row
    map[evidence_id] = review
  }
  return { case: c.data as AuditCase, version, scenes: list, evidence: rows.map((r) => ({ ...r, review: map[r.id] ?? null })), reviews: map }
}

export type CommitResult = {
  duplicate: boolean
  batch_id: string
  case_id?: string
  scene_id?: string
  items?: number
  updated?: number
  image_changed?: boolean
  image_from?: string | null
  image_to?: string | null
  statuses?: Record<ReviewStatus, number>
}

export async function commitSceneAudit(input: {
  caseId: string
  sceneId: string
  batchId: string
  imagePath: string | null
  items: CommitItem[]
}): Promise<CommitResult> {
  const result = await supabase.rpc('detective_audit_commit', {
    p_case: input.caseId,
    p_scene: input.sceneId,
    p_batch: input.batchId,
    p_image_path: input.imagePath,
    p_items: input.items
  })
  if (result.error) throw new Error(result.error.message)
  return result.data as CommitResult
}

export type AuditLogRow = {
  id: number
  batch_id: string
  case_id: string
  scene_id: string
  evidence_id: string
  admin_id: string
  old_x: number; old_y: number; old_width: number; old_height: number
  new_x: number; new_y: number; new_width: number; new_height: number
  old_image_path: string | null
  new_image_path: string | null
  review_status: ReviewStatus
  note: string | null
  committed_at: string
}

export async function loadAuditLog(caseId: string, limit = 100): Promise<AuditLogRow[]> {
  const r = await supabase.from('detective_evidence_audit')
    .select('*').eq('case_id', caseId).order('committed_at', { ascending: false }).limit(limit)
  if (r.error) throw new Error(r.error.message)
  return (r.data ?? []) as AuditLogRow[]
}

const ERROR_TEXT: Record<string, [string, string]> = {
  // [Arabic, English]
  permission: ['مش مسموح لك بالإجراء ده.', 'You are not allowed to do that.'],
  forbidden: ['مش مسموح لك بالإجراء ده.', 'You are not allowed to do that.'],
  audit_scene_not_found: ['المشهد مش تابع للقضية دي.', 'That scene does not belong to this case.'],
  audit_evidence_not_found: ['دليل مش تابع للمشهد ده.', 'An evidence item does not belong to this scene.'],
  audit_stale: ['حد تاني عدّل نفس الدليل. حمّل الصفحة تاني وشوف الفرق.', 'Someone else changed this evidence. Reload and review the difference.'],
  audit_status_conflict: ['حرّكت مربع من غير ما تحدّد «تم تصحيح المربع»، أو حرّكت دليل مش ظاهر.', 'A hotspot was moved without marking it corrected, or an invisible item was moved.'],
  audit_note_required: ['الحالة دي محتاجة ملاحظة مكتوبة.', 'This status needs a written note.'],
  audit_zero_size: ['مربع بطول أو عرض صفر مش مسموح.', 'A zero-size hotspot cannot be saved.'],
  audit_out_of_bounds: ['فيه مربع خارج حدود الصورة.', 'A hotspot is outside the image bounds.'],
  audit_invalid_image_path: ['مسار الصورة الجديدة غير صالح.', 'The new image path is invalid.'],
  audit_items_required: ['مفيش تغييرات للحفظ.', 'There is nothing to commit.'],
  audit_items_duplicate: [
    'نفس الدليل متكرر أكتر من مرة في نفس الحفظ؛ شيل التكرار وحاول تاني.',
    'The same evidence item appears more than once in this save; remove the duplicate and retry.'
  ],
  audit_image_replacement_incomplete: [
    'استبدال الصورة لازم يراجع كل أدلة المشهد مرة واحدة على الصورة الجديدة.',
    'An image replacement must re-review every evidence item on the scene in the same save.'
  ],
  audit_batch_exists: ['التغييرات دي اتحفظت قبل كده.', 'These changes were already committed.']
}

export function auditErrorText(e: unknown, ar: boolean): string {
  const message = e instanceof Error ? e.message : String(e)
  for (const [code, [a, en]] of Object.entries(ERROR_TEXT)) if (message.includes(code)) return ar ? a : en
  if (/fetch|network|timeout/i.test(message)) return ar ? 'الاتصال انقطع… جرّب تاني.' : 'Connection lost… try again.'
  return message || (ar ? 'حصلت مشكلة غير متوقعة.' : 'Something went wrong.')
}

/** Upload a scene image without touching the database: the row changes only on commit. */
export function sceneImageUrl(reference: string | null | undefined): string {
  const value = (reference ?? '').trim()
  if (!value) return ''
  if (/^https?:\/\//i.test(value)) return value
  return `/${value.replace(/^\/+/, '')}`
}

/** Probes each scene image in the browser so "image loading errors" is measured, not assumed. */
export async function probeImages(paths: string[], timeoutMs = 12000): Promise<{ total: number; failed: string[] }> {
  const failed: string[] = []
  await Promise.all([...new Set(paths.filter(Boolean))].map((path) => new Promise<void>((resolve) => {
    const url = sceneImageUrl(path)
    const image = new Image()
    const timer = setTimeout(() => { image.src = ''; failed.push(path); resolve() }, timeoutMs)
    image.onload = () => { clearTimeout(timer); resolve() }
    image.onerror = () => { clearTimeout(timer); failed.push(path); resolve() }
    image.src = url
  })))
  // A timeout that later fires onerror must not double-count the same path.
  return { total: new Set(paths.filter(Boolean)).size, failed: [...new Set(failed)] }
}
