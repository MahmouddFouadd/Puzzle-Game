import { supabase } from '../lib/supabase'
import { MAX_IMAGE_EDGE, looksLikeActiveContent, sniffRasterImage } from './imageSignature'

/**
 * Detective Studio case assets.
 *
 * Bucket, size limit, MIME allow-list and the write namespace:
 *   0035  bucket `detective-case-assets` (public), 5 MiB, image/png|jpeg|webp
 *   0041  write namespace `cases/<case-uuid>/<kind>/<file>` + admin SELECT
 *   0042  UPDATE guard (no namespace escape, no referenced-object rename) and the DELETE guard
 *         that refuses to remove an object any detective row still points at
 *   0043  durable cleanup queue for objects whose post-persist delete failed
 *
 * Everything here treats the uploaded file as untrusted:
 *   * the format is decided from the file signature, never from File.type or the file name;
 *   * the extension follows the sniffed format, so a stored key always ends in .png/.jpg/.webp;
 *   * the file name never reaches the storage key, so no path traversal is possible;
 *   * the key is content-addressed (`<sha256>.<ext>`), so two different files cannot collide and a
 *     retried upload of the same bytes lands on the same key instead of creating a duplicate;
 *   * replace/delete refuse to touch any key outside this case's own namespace.
 */

export const CASE_ASSET_BUCKET = 'detective-case-assets'
export const CASE_ASSET_MAX_BYTES = 5 * 1024 * 1024
export const CASE_ASSET_ACCEPT = 'image/png,image/jpeg,image/webp'
export const CASE_ASSET_KINDS = ['cover', 'scene', 'evidence', 'suspect'] as const
export type CaseAssetKind = (typeof CASE_ASSET_KINDS)[number]

const EXT_MIME: Record<string, string> = { jpg: 'image/jpeg', png: 'image/png', webp: 'image/webp' }
const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
const SHA_RE = /^[0-9a-f]{64}$/
const OBJECT_ROUTE = /^\/storage\/v1\/object\/(?:public|sign|authenticated)\/([^/]+)\/(.+)$/
const DANGEROUS_SUFFIX = /\.(png|jpe?g|webp)\.(php\d?|phtml|svg|html?|js|mjs|exe|sh|asp|aspx|jsp)$/i

export type CaseAssetErrorCode =
  | 'unsupported_type' | 'file_too_large' | 'empty_file'
  | 'unsafe_content' | 'invalid_filename' | 'mime_mismatch' | 'image_too_large'
  | 'invalid_case_id' | 'invalid_kind' | 'invalid_reference' | 'cross_case_path'
  | 'not_authenticated' | 'forbidden' | 'uploader_unavailable' | 'upload_failed'
  | 'persist_failed' | 'delete_failed' | 'reference_in_use' | 'conflict'

export class CaseAssetError extends Error {
  code: CaseAssetErrorCode
  constructor(code: CaseAssetErrorCode, message?: string) {
    super(message ?? code)
    this.name = 'CaseAssetError'
    this.code = code
  }
}

export function isCaseAssetError(e: unknown): e is CaseAssetError {
  return e instanceof CaseAssetError
}

const reason = (e: unknown) => (e instanceof Error ? e.message : '')
const codeOf = (e: unknown): CaseAssetErrorCode | null => (isCaseAssetError(e) ? e.code : null)

/** Arabic / English copy for every uploader failure, used by the UI and by the tests. */
export function assetErrorText(e: unknown, ar: boolean): string {
  const code = codeOf(e)
  const text: Record<CaseAssetErrorCode, [string, string]> = {
    unsupported_type: ['نوع الملف مش مدعوم. استخدم PNG أو JPEG أو WebP.', 'Unsupported file type. Use PNG, JPEG or WebP.'],
    file_too_large: ['الملف أكبر من 5 ميجابايت. صغّر الصورة وجرّب تاني.', 'File is larger than 5 MB. Compress the image and try again.'],
    empty_file: ['الملف فاضي أو مش مقروء.', 'The file is empty or unreadable.'],
    unsafe_content: ['الملف ده مش صورة حقيقية. ارفع صورة PNG أو JPEG أو WebP.', 'That file is not a real image. Upload a PNG, JPEG or WebP photo.'],
    invalid_filename: ['اسم الملف فيه امتداد مزدوج أو غلط. غيّر الاسم وجرّب تاني.', 'The file name has a double or unsupported extension. Rename it and try again.'],
    mime_mismatch: ['محتوى الملف مش مطابق لنوعه. حوّل الصورة لـ PNG أو JPEG أو WebP.', "The file's contents do not match its type. Convert it to PNG, JPEG or WebP."],
    image_too_large: ['أبعاد الصورة كبيرة أوي. الحد الأقصى 8192 بكسل.', 'The image dimensions are too large. The limit is 8192 pixels.'],
    invalid_case_id: ['القضية مش معروفة.', 'This case could not be identified.'],
    invalid_kind: ['نوع الصورة غلط.', 'Unsupported asset kind.'],
    invalid_reference: ['مسار الصورة غلط.', 'The image reference is invalid.'],
    cross_case_path: ['الصورة دي مش تابعة للقضية دي.', 'That image belongs to a different case.'],
    not_authenticated: ['لازم تسجّل دخول الأول.', 'Sign in first.'],
    forbidden: ['مش عندك صلاحية تعديل القضايا.', 'You do not have permission to edit detective cases.'],
    uploader_unavailable: ['خدمة رفع الصور مش متاحة دلوقتي. جرّب تاني بعد شوية أو كلّم المسؤول.', 'The image upload service is unavailable. Try again later or contact an administrator.'],
    upload_failed: ['الرفع فشل. اتأكد من الاتصال وجرّب تاني.', 'The upload failed. Check the connection and try again.'],
    persist_failed: ['الصورة اترفعت بس الحفظ فشل. جرّب تاني — مش هيتكرر.', 'The image uploaded but saving failed. Retry — it will not duplicate.'],
    delete_failed: ['مش قادرين نشيل الصورة دلوقتي. جرّب تاني.', 'The image could not be removed. Try again.'],
    reference_in_use: ['الصورة دي مستخدمة في مكان تاني، فمش هتتشال.', 'This image is still used elsewhere, so it was kept.'],
    conflict: ['حد تاني عدّل الصورة دي قبلك. حدّث الصفحة وجرّب تاني.', 'Someone else changed this image first. Reload and try again.']
  }
  if (code) return ar ? text[code][0] : text[code][1]
  if (/fetch|network|timeout|abort/i.test(reason(e))) return ar ? 'الاتصال انقطع… جرّب تاني.' : 'Connection lost… please retry.'
  return ar ? 'حصلت مشكلة غير متوقعة. جرّب تاني.' : 'Something went wrong. Please try again.'
}

export type ValidatedAssetFile = { mime: string; ext: string; bytes: number; width: number | null; height: number | null }

/** Fast metadata gate: size and the obviously dangerous declared types, before any byte is read. */
export function validateCaseAssetMetadata(file: { name?: string; type?: string; size: number }): void {
  if (!file || typeof file.size !== 'number' || file.size <= 0) throw new CaseAssetError('empty_file')
  if (file.size > CASE_ASSET_MAX_BYTES) throw new CaseAssetError('file_too_large')
  const declared = (file.type || '').toLowerCase().split(';')[0].trim()
  if (declared === 'image/svg+xml' || declared.startsWith('text/') || declared === 'application/xhtml+xml') {
    throw new CaseAssetError('unsafe_content')
  }
}

/**
 * Full gate: reads the bytes, decides the format from the signature, enforces size and dimension
 * limits, and refuses names whose extension disagrees with the real payload.
 */
export async function validateCaseAssetFile(
  file: { name?: string; type?: string; size: number; arrayBuffer(): Promise<ArrayBuffer> }
): Promise<ValidatedAssetFile> {
  validateCaseAssetMetadata(file)
  let data: ArrayBuffer
  try { data = await file.arrayBuffer() } catch { throw new CaseAssetError('empty_file') }
  const bytes = new Uint8Array(data)
  if (bytes.length === 0) throw new CaseAssetError('empty_file')
  if (bytes.length > CASE_ASSET_MAX_BYTES) throw new CaseAssetError('file_too_large')

  if (looksLikeActiveContent(bytes)) throw new CaseAssetError('unsafe_content')
  const sniffed = sniffRasterImage(bytes)
  if (!sniffed) throw new CaseAssetError('unsupported_type')

  if ((sniffed.width !== null && sniffed.width > MAX_IMAGE_EDGE) || (sniffed.height !== null && sniffed.height > MAX_IMAGE_EDGE)) {
    throw new CaseAssetError('image_too_large')
  }
  if (sniffed.width === 0 || sniffed.height === 0) throw new CaseAssetError('unsupported_type')

  const declared = (file.type || '').toLowerCase().split(';')[0].trim()
  if (declared && declared !== 'application/octet-stream' && declared.startsWith('image/')) {
    const declaredExt = declared === 'image/jpeg' ? 'jpg' : declared === 'image/png' ? 'png' : declared === 'image/webp' ? 'webp' : null
    if (declaredExt && declaredExt !== sniffed.ext) throw new CaseAssetError('mime_mismatch')
  }

  const name = file.name ?? ''
  // eslint-disable-next-line no-control-regex
  if (/[\u0000-\u001f\u007f]/.test(name)) throw new CaseAssetError('invalid_filename')
  if (DANGEROUS_SUFFIX.test(name)) throw new CaseAssetError('invalid_filename')
  const nameExt = /\.([a-z0-9]+)$/i.exec(name.trim())?.[1]?.toLowerCase()
  if (nameExt) {
    const normalised = nameExt === 'jpeg' ? 'jpg' : nameExt
    if (!EXT_MIME[normalised]) throw new CaseAssetError('invalid_filename')
    if (normalised !== sniffed.ext) throw new CaseAssetError('mime_mismatch')
  }

  return { mime: sniffed.mime, ext: sniffed.ext, bytes: bytes.length, width: sniffed.width, height: sniffed.height }
}

/** Display-only name: the original file name is never used in a storage key. */
export function sanitizeAssetFilename(name: string): string {
  return (name || '')
    .replace(/[\u0000-\u001f\u007f]/g, '')
    .replace(/[\\/]+/g, '-')
    .replace(/^[.\s-]+/, '')
    .trim()
    .slice(0, 120)
}

export function isSafeObjectKey(key: string): boolean {
  if (!key || key.startsWith('/') || key.includes('\\')) return false
  if (/[\u0000-\u001f\u007f?#]/.test(key)) return false
  return key.split('/').every((segment) => segment !== '' && segment !== '.' && segment !== '..')
}

export function caseAssetPath(caseId: string, kind: CaseAssetKind, sha256: string, ext: string): string {
  if (!UUID_RE.test(caseId || '')) throw new CaseAssetError('invalid_case_id')
  if (!CASE_ASSET_KINDS.includes(kind)) throw new CaseAssetError('invalid_kind')
  const hash = (sha256 || '').toLowerCase()
  if (!SHA_RE.test(hash)) throw new CaseAssetError('invalid_reference')
  const safeExt = (ext || '').toLowerCase()
  if (!EXT_MIME[safeExt]) throw new CaseAssetError('unsupported_type')
  return `cases/${caseId.toLowerCase()}/${kind}/${hash}.${safeExt}`
}

/** True only for a key inside this case's own namespace, e.g. cases/<id>/scene/<sha>.png. */
export function isCaseAssetObjectPath(key: string, caseId: string): boolean {
  if (!UUID_RE.test(caseId || '') || !isSafeObjectKey(key)) return false
  const parts = key.split('/')
  return parts.length === 4
    && parts[0] === 'cases'
    && parts[1] === caseId.toLowerCase()
    && (CASE_ASSET_KINDS as readonly string[]).includes(parts[2])
    && /^[a-z0-9][a-z0-9._-]*\.(png|jpg|webp)$/.test(parts[3])
}

/**
 * Bucket-relative key behind a stored reference. Accepts either the key itself or a Supabase
 * public/signed URL for this bucket. Anything else (another site, another bucket, a protocol-relative
 * URL, a traversal) returns null so callers can refuse to delete it.
 */
export function assetObjectPath(reference: string | null | undefined, supabaseUrl = import.meta.env.VITE_SUPABASE_URL ?? ''): string | null {
  const value = (reference ?? '').trim()
  if (!value) return null

  if (/^https?:\/\//i.test(value)) {
    let url: URL
    try { url = new URL(value) } catch { return null }
    if (url.username || url.password) return null
    let configured = ''
    try { configured = new URL(supabaseUrl).origin } catch { /* not configured */ }
    if (!configured || url.origin !== configured) return null
    const match = OBJECT_ROUTE.exec(url.pathname)
    if (!match) return null
    let bucket: string
    let key: string
    try {
      bucket = decodeURIComponent(match[1])
      key = decodeURIComponent(match[2])
    } catch { return null }
    if (bucket !== CASE_ASSET_BUCKET) return null
    return isSafeObjectKey(key) ? key : null
  }

  if (value.startsWith('//') || /^[a-z][a-z\d+.-]*:/i.test(value)) return null
  return isSafeObjectKey(value) ? value : null
}

export async function sha256Hex(data: ArrayBuffer): Promise<string> {
  const digest = await crypto.subtle.digest('SHA-256', data)
  return Array.from(new Uint8Array(digest), (b) => b.toString(16).padStart(2, '0')).join('')
}

export type AssetBucketClient = {
  upload(path: string, file: File, options?: { contentType?: string; upsert?: boolean; cacheControl?: string }):
    Promise<{ error: { message: string; statusCode?: string | number } | null }>
  remove(paths: string[]): Promise<{ error: { message: string } | null }>
  getPublicUrl(path: string): { data: { publicUrl: string } }
}

export function caseAssetBucket(): AssetBucketClient {
  return supabase.storage.from(CASE_ASSET_BUCKET) as unknown as AssetBucketClient
}

export type UploadStage = 'validating' | 'hashing' | 'uploading' | 'done'
export type AssetStage = UploadStage | 'saving' | 'cleaning'
export type UploadedAsset = { path: string; url: string; duplicate: boolean }

const IN_USE_OBJECT = /in use|in_use|23503|foreign key/i

/**
 * The one upload path. It is a call to the `detective-asset-upload` Edge Function, because 0044 removed
 * the client INSERT policy on `storage.objects`: bytes are validated on the server and written with the
 * service role, so a stolen JWT plus curl cannot put a payload in the bucket.
 */
export type AssetUploader = (input: { caseId: string; kind: CaseAssetKind; file: File }) => Promise<UploadedAsset>

export type FunctionsInvoker = {
  invoke(name: string, options: { body: FormData }): Promise<{
    data: unknown
    error: { message: string; context?: Response } | null
  }>
}

const UPLOAD_FUNCTION = 'detective-asset-upload'
const SERVER_CODES = new Set<string>([
  'unsupported_type', 'file_too_large', 'empty_file', 'unsafe_content', 'invalid_filename', 'mime_mismatch',
  'image_too_large', 'invalid_case_id', 'invalid_kind', 'forbidden', 'case_not_found', 'unauthorized'
])

async function uploadFailureCode(error: { message: string; context?: Response }): Promise<CaseAssetErrorCode> {
  const status = error.context?.status
  let serverCode = ''
  try {
    const body = (await error.context?.clone().json()) as { error?: string } | undefined
    serverCode = body?.error ?? ''
  } catch { /* not JSON: fall back to the status code */ }

  if (serverCode === 'unauthorized' || status === 401) return 'not_authenticated'
  if (status === 403) return 'forbidden'
  if (serverCode === 'case_not_found') return 'invalid_case_id'
  if (SERVER_CODES.has(serverCode)) return serverCode as CaseAssetErrorCode
  if (status === 404 || /not found|failed to send|relay/i.test(error.message)) return 'uploader_unavailable'
  if (status === 413) return 'file_too_large'
  return 'upload_failed'
}

/** Default uploader: multipart POST to the validating Edge Function; the client never names the key. */
export function functionUploader(invoker: FunctionsInvoker = supabase.functions as unknown as FunctionsInvoker): AssetUploader {
  return async ({ caseId, kind, file }) => {
    const form = new FormData()
    form.set('case_id', caseId)
    form.set('kind', kind)
    form.set('file', file, sanitizeAssetFilename(file.name) || 'asset')

    const { data, error } = await invoker.invoke(UPLOAD_FUNCTION, { body: form })
    if (error) throw new CaseAssetError(await uploadFailureCode(error), error.message)

    const payload = data as Partial<UploadedAsset> | null
    if (!payload?.path || !payload.url) throw new CaseAssetError('upload_failed', 'invalid_response')
    // The endpoint is the only writer and builds the key itself; a key outside this case's namespace
    // means something other than this endpoint answered.
    if (!isCaseAssetObjectPath(payload.path, caseId)) throw new CaseAssetError('upload_failed', 'unexpected_path')
    return { path: payload.path, url: payload.url, duplicate: payload.duplicate === true }
  }
}

export async function uploadCaseAsset(
  input: { caseId: string; kind: string; file: File; onStage?: (stage: AssetStage) => void },
  uploader: AssetUploader = functionUploader()
): Promise<UploadedAsset> {
  input.onStage?.('validating')
  if (!UUID_RE.test(input.caseId || '')) throw new CaseAssetError('invalid_case_id')
  if (!(CASE_ASSET_KINDS as readonly string[]).includes(input.kind)) throw new CaseAssetError('invalid_kind')
  validateCaseAssetMetadata(input.file)
  // Advisory only: the same rules run again, and authoritatively, in the Edge Function. This pass exists
  // so the editor can show a precise message without a round trip.
  await validateCaseAssetFile(input.file)

  input.onStage?.('uploading')
  const result = await uploader({ caseId: input.caseId, kind: input.kind as CaseAssetKind, file: input.file })
  input.onStage?.('done')
  return result
}

/** Every stored representation of one key, so a reference count catches both the URL and the key. */
function assetReferenceCandidates(key: string, bucket: AssetBucketClient): string[] {
  const url = bucket.getPublicUrl(key).data?.publicUrl
  return [...new Set([key, url].filter((v): v is string => Boolean(v)))]
}

export async function countAssetReferences(key: string, bucket: AssetBucketClient = caseAssetBucket()): Promise<number> {
  if (!isSafeObjectKey(key)) return 0
  const refs = assetReferenceCandidates(key, bucket)
  const [scenes, evidence, cases, suspects] = await Promise.all([
    supabase.from('detective_scenes').select('id', { count: 'exact', head: true }).in('image_path', refs),
    supabase.from('detective_evidence').select('id', { count: 'exact', head: true }).in('zoom_image_path', refs),
    supabase.from('detective_cases').select('id', { count: 'exact', head: true }).in('cover_image_path', refs),
    supabase.from('detective_suspects').select('id', { count: 'exact', head: true }).in('portrait_path', refs)
  ])
  for (const r of [scenes, evidence, cases, suspects]) if (r.error) throw new CaseAssetError('delete_failed', r.error.message)
  return (scenes.count ?? 0) + (evidence.count ?? 0) + (cases.count ?? 0) + (suspects.count ?? 0)
}

// ---------------------------------------------------------------------------------------------
// Cleanup queue (0043): an object whose delete failed is recorded, retried idempotently, and only
// forgotten when it is gone or turns out to still be referenced.
// ---------------------------------------------------------------------------------------------

type QueueClient = {
  from(table: 'detective_asset_cleanups'): {
    insert(row: Record<string, unknown>): Promise<{ error: { message: string; code?: string } | null }>
    select(columns: string): {
      order(column: string, options?: { ascending?: boolean }): { limit(n: number): Promise<{ data: unknown[] | null; error: { message: string } | null }> }
    }
    delete(): { eq(column: string, value: string): Promise<{ error: { message: string } | null }> }
    update(row: Record<string, unknown>): { eq(column: string, value: string): Promise<{ error: { message: string } | null }> }
  }
}
const queue = () => supabase as unknown as QueueClient

/** Best effort: recording a cleanup must never turn a successful replace into a failure. */
export async function queueCleanup(objectPath: string, caseId: string | null, message?: string): Promise<boolean> {
  if (!isSafeObjectKey(objectPath)) return false
  try {
    const { error } = await queue().from('detective_asset_cleanups').insert({
      object_path: objectPath, case_id: caseId, last_error: message?.slice(0, 500) ?? null
    })
    // 23505 = already queued: the retry is idempotent.
    return !error || error.code === '23505' || /duplicate key/i.test(error.message)
  } catch { return false }
}

export type CleanupResult = { removed: number; kept: number; failed: number; pending: number }

/**
 * Drains the queue. Safe to call on every Studio visit and safe to call twice: a missing object
 * counts as success, an object that is still referenced is dropped from the queue, and a real
 * failure only increments the attempt counter.
 */
export async function retryPendingCleanups(bucket: AssetBucketClient = caseAssetBucket()): Promise<CleanupResult> {
  const out: CleanupResult = { removed: 0, kept: 0, failed: 0, pending: 0 }
  const { data, error } = await queue().from('detective_asset_cleanups')
    .select('id,object_path').order('created_at', { ascending: true }).limit(50)
  if (error) return out
  for (const row of (data ?? []) as Array<{ id: string; object_path: string }>) {
    const result = await bucket.remove([row.object_path])
    if (!result.error) {
      await queue().from('detective_asset_cleanups').delete().eq('id', row.id)
      out.removed += 1
      continue
    }
    if (IN_USE_OBJECT.test(result.error.message)) {
      await queue().from('detective_asset_cleanups').delete().eq('id', row.id)
      out.kept += 1
      continue
    }
    await queue().from('detective_asset_cleanups').update({
      attempts: 1, last_error: result.error.message.slice(0, 500), last_attempt_at: new Date().toISOString()
    }).eq('id', row.id)
    out.failed += 1
  }
  const pending = await queue().from('detective_asset_cleanups')
    .select('id').order('created_at', { ascending: true }).limit(1)
  out.pending = Array.isArray(pending.data) ? pending.data.length : 0
  return out
}

/**
 * Delete one object, but only when it belongs to this case's namespace and nothing points at it any
 * more. A key that is still referenced is never deleted — that is what keeps images from breaking.
 * The database repeats the check in a trigger (0042), so a stale client cannot defeat it.
 */
export async function deleteCaseAssetObject(
  input: { caseId: string; reference: string },
  bucket: AssetBucketClient = caseAssetBucket()
): Promise<{ removed: boolean; path: string; inUse: boolean }> {
  const key = assetObjectPath(input.reference)
  if (!key) throw new CaseAssetError('invalid_reference')
  if (!isCaseAssetObjectPath(key, input.caseId)) throw new CaseAssetError('cross_case_path')
  if (await countAssetReferences(key, bucket) > 0) return { removed: false, path: key, inUse: true }
  const result = await bucket.remove([key])
  if (result.error) {
    if (IN_USE_OBJECT.test(result.error.message)) return { removed: false, path: key, inUse: true }
    throw new CaseAssetError('delete_failed', result.error.message)
  }
  return { removed: true, path: key, inUse: false }
}

/**
 * Upload a new image, persist the reference, then clean up the previous object. The order matters:
 * the row is updated before the old file is touched, and if persisting fails the freshly uploaded
 * object is removed so a failed replace leaves no orphan and no broken reference. A failed cleanup
 * is queued instead of failing the replace.
 */
export async function replaceCaseAsset(
  input: {
    caseId: string
    kind: CaseAssetKind
    file: File
    previous: string | null
    persist: (reference: string | null) => Promise<void>
    onStage?: (stage: AssetStage) => void
  },
  bucket: AssetBucketClient = caseAssetBucket(),
  uploader: AssetUploader = functionUploader()
): Promise<{ asset: UploadedAsset; previousRemoved: boolean }> {
  const asset = await uploadCaseAsset({ caseId: input.caseId, kind: input.kind, file: input.file, onStage: input.onStage }, uploader)

  input.onStage?.('saving')
  try {
    await input.persist(asset.url)
  } catch (e) {
    try { await bucket.remove([asset.path]) } catch { /* the row was never updated, so nothing references it */ }
    if (codeOf(e) === 'conflict') throw e
    throw new CaseAssetError('persist_failed', reason(e))
  }

  let previousRemoved = false
  const previousKey = assetObjectPath(input.previous)
  if (previousKey && previousKey !== asset.path && isCaseAssetObjectPath(previousKey, input.caseId)) {
    input.onStage?.('cleaning')
    try {
      previousRemoved = (await deleteCaseAssetObject({ caseId: input.caseId, reference: previousKey }, bucket)).removed
    } catch (e) {
      await queueCleanup(previousKey, input.caseId, reason(e))
    }
  }
  return { asset, previousRemoved }
}

/**
 * Clear the database reference first, then remove the object. If clearing fails nothing is deleted;
 * if the object is still referenced elsewhere (a duplicated URL, or a trigger refusal) it is kept.
 * A storage failure is recorded for a later retry and reported to the operator.
 */
export async function removeCaseAsset(
  input: { caseId: string; reference: string | null; persist: (reference: string | null) => Promise<void> },
  bucket: AssetBucketClient = caseAssetBucket()
): Promise<{ removed: boolean; inUse: boolean }> {
  const key = assetObjectPath(input.reference)
  if (key && !isCaseAssetObjectPath(key, input.caseId)) throw new CaseAssetError('cross_case_path')

  try {
    await input.persist(null)
  } catch (e) {
    if (codeOf(e) === 'conflict') throw e
    throw new CaseAssetError('persist_failed', reason(e))
  }

  if (!key) return { removed: false, inUse: false }
  try {
    const result = await deleteCaseAssetObject({ caseId: input.caseId, reference: key }, bucket)
    return { removed: result.removed, inUse: result.inUse }
  } catch (e) {
    await queueCleanup(key, input.caseId, reason(e))
    throw new CaseAssetError('delete_failed', reason(e))
  }
}

// ---------------------------------------------------------------------------------------------
// Optimistic reference writes (F-4): a write only lands if the column still holds the value the
// editor rendered. A concurrent remove or replace therefore loses the race loudly instead of
// silently overwriting the other operator's change.
// ---------------------------------------------------------------------------------------------

export type ReferenceTable = 'detective_cases' | 'detective_scenes' | 'detective_evidence'
type UpdateClient = {
  from(table: ReferenceTable): {
    update(row: Record<string, unknown>): {
      eq(column: string, value: unknown): {
        is(column: string, value: unknown): Query
        eq(column: string, value: unknown): Query
      }
    }
  }
}
type Query = { select(columns: string): Promise<{ data: unknown[] | null; error: { message: string } | null }> }

export async function persistReference(input: {
  table: ReferenceTable; id: string; column: string; expected: string | null; next: string | null
}): Promise<void> {
  const base = (supabase as unknown as UpdateClient).from(input.table)
    .update({ [input.column]: input.next }).eq('id', input.id)
  const query = input.expected === null ? base.is(input.column, null) : base.eq(input.column, input.expected)
  const { data, error } = await query.select('id')
  if (error) throw new CaseAssetError('persist_failed', error.message)
  const rows = Array.isArray(data) ? data.length : 0
  if (rows === 0) throw new CaseAssetError('conflict')
  if (rows > 1) throw new CaseAssetError('conflict')
}
