import { supabase } from '../lib/supabase'

/**
 * Detective Studio case assets.
 *
 * The bucket, its size limit and its allowed MIME types come from migration 0035; the write
 * namespace (`cases/<case-uuid>/<kind>/<file>`) and the admin SELECT policy come from 0041.
 *
 * Everything here treats the uploaded file as untrusted:
 *   * the extension is derived from the MIME type, never from the (client-controlled) file name,
 *     so the stored key always ends in .png/.jpg/.webp;
 *   * the file name never reaches the storage key, so no path traversal is possible;
 *   * the key is content-addressed (`<sha256>.<ext>`), so two different files can never collide and
 *     a retried upload of the same bytes lands on the same key instead of creating a duplicate;
 *   * replace/delete refuse to touch any key outside this case's own namespace.
 */

export const CASE_ASSET_BUCKET = 'detective-case-assets'
export const CASE_ASSET_MAX_BYTES = 5 * 1024 * 1024
export const CASE_ASSET_ACCEPT = 'image/png,image/jpeg,image/webp'
export const CASE_ASSET_KINDS = ['cover', 'scene', 'evidence', 'suspect'] as const
export type CaseAssetKind = (typeof CASE_ASSET_KINDS)[number]

const MIME_EXT: Record<string, string> = { 'image/jpeg': 'jpg', 'image/jpg': 'jpg', 'image/png': 'png', 'image/webp': 'webp' }
const EXT_MIME: Record<string, string> = { jpg: 'image/jpeg', png: 'image/png', webp: 'image/webp' }
const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
const SHA_RE = /^[0-9a-f]{64}$/
const OBJECT_ROUTE = /^\/storage\/v1\/object\/(?:public|sign|authenticated)\/([^/]+)\/(.+)$/

export type CaseAssetErrorCode =
  | 'unsupported_type' | 'file_too_large' | 'empty_file'
  | 'invalid_case_id' | 'invalid_kind' | 'invalid_reference' | 'cross_case_path'
  | 'not_authenticated' | 'upload_failed' | 'persist_failed' | 'delete_failed' | 'reference_in_use'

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
    invalid_case_id: ['القضية مش معروفة.', 'This case could not be identified.'],
    invalid_kind: ['نوع الصورة غلط.', 'Unsupported asset kind.'],
    invalid_reference: ['مسار الصورة غلط.', 'The image reference is invalid.'],
    cross_case_path: ['الصورة دي مش تابعة للقضية دي.', 'That image belongs to a different case.'],
    not_authenticated: ['لازم تسجّل دخول الأول.', 'Sign in first.'],
    upload_failed: ['الرفع فشل. اتأكد من الاتصال وجرّب تاني.', 'The upload failed. Check the connection and try again.'],
    persist_failed: ['الصورة اترفعت بس الحفظ فشل. جرّب تاني — مش هيتكرر.', 'The image uploaded but saving failed. Retry — it will not duplicate.'],
    delete_failed: ['مش قادرين نشيل الصورة دلوقتي. جرّب تاني.', 'The image could not be removed. Try again.'],
    reference_in_use: ['الصورة دي مستخدمة في مكان تاني، فمش هتتشال.', 'This image is still used elsewhere, so it was kept.']
  }
  if (code) return ar ? text[code][0] : text[code][1]
  if (/fetch|network|timeout|abort/i.test(reason(e))) return ar ? 'الاتصال انقطع… جرّب تاني.' : 'Connection lost… please retry.'
  return ar ? 'حصلت مشكلة غير متوقعة. جرّب تاني.' : 'Something went wrong. Please try again.'
}

export type ValidatedAssetFile = { mime: string; ext: string; bytes: number }

/** Client-side gate: runs before any byte leaves the browser and mirrors the bucket configuration. */
export function validateCaseAssetFile(file: { name?: string; type: string; size: number }): ValidatedAssetFile {
  if (!file || typeof file.size !== 'number' || file.size <= 0) throw new CaseAssetError('empty_file')
  if (file.size > CASE_ASSET_MAX_BYTES) throw new CaseAssetError('file_too_large')
  const mime = (file.type || '').toLowerCase().split(';')[0].trim()
  const ext = MIME_EXT[mime]
  if (!ext) throw new CaseAssetError('unsupported_type')
  return { mime: mime === 'image/jpg' ? 'image/jpeg' : mime, ext, bytes: file.size }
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

const DUPLICATE_OBJECT = /already exists|duplicate|resource already exists/i

export async function uploadCaseAsset(
  input: { caseId: string; kind: CaseAssetKind; file: File; onStage?: (stage: AssetStage) => void },
  bucket: AssetBucketClient = caseAssetBucket()
): Promise<UploadedAsset> {
  input.onStage?.('validating')
  if (!UUID_RE.test(input.caseId || '')) throw new CaseAssetError('invalid_case_id')
  const { mime, ext } = validateCaseAssetFile(input.file)

  input.onStage?.('hashing')
  const hash = await sha256Hex(await input.file.arrayBuffer())
  const path = caseAssetPath(input.caseId, input.kind, hash, ext)

  input.onStage?.('uploading')
  // upsert:false + a content-addressed key gives idempotent retries: the second attempt of the same
  // bytes is reported as a duplicate instead of silently overwriting or making a second copy.
  const result = await bucket.upload(path, input.file, { contentType: mime, upsert: false, cacheControl: '31536000' })
  let duplicate = false
  if (result.error) {
    const status = String(result.error.statusCode ?? '')
    if (DUPLICATE_OBJECT.test(result.error.message) || status === '409') duplicate = true
    else throw new CaseAssetError('upload_failed', result.error.message)
  }

  const url = bucket.getPublicUrl(path).data?.publicUrl
  if (!url) throw new CaseAssetError('upload_failed', 'public_url_unavailable')
  input.onStage?.('done')
  return { path, url, duplicate }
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

/**
 * Delete one object, but only when it belongs to this case's namespace and nothing points at it any
 * more. A key that is still referenced is never deleted — that is what keeps images from breaking.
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
  if (result.error) throw new CaseAssetError('delete_failed', result.error.message)
  return { removed: true, path: key, inUse: false }
}

/**
 * Upload a new image, persist the reference, then clean up the previous object. The order matters:
 * the row is updated before the old file is touched, and if persisting fails the freshly uploaded
 * object is removed so a failed replace leaves no orphan and no broken reference.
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
  bucket: AssetBucketClient = caseAssetBucket()
): Promise<{ asset: UploadedAsset; previousRemoved: boolean }> {
  const asset = await uploadCaseAsset({ caseId: input.caseId, kind: input.kind, file: input.file, onStage: input.onStage }, bucket)

  input.onStage?.('saving')
  try {
    await input.persist(asset.url)
  } catch (e) {
    try { await bucket.remove([asset.path]) } catch { /* the row was never updated, so nothing references it */ }
    throw new CaseAssetError('persist_failed', reason(e))
  }

  let previousRemoved = false
  const previousKey = assetObjectPath(input.previous)
  if (previousKey && previousKey !== asset.path && isCaseAssetObjectPath(previousKey, input.caseId)) {
    input.onStage?.('cleaning')
    try {
      previousRemoved = (await deleteCaseAssetObject({ caseId: input.caseId, reference: previousKey }, bucket)).removed
    } catch { /* the new image is already saved; a stale object is not worth failing the replace */ }
  }
  return { asset, previousRemoved }
}

/**
 * Clear the database reference first, then remove the object. If clearing fails nothing is deleted;
 * if the object is still referenced elsewhere (a duplicated URL) it is kept.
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
    throw new CaseAssetError('persist_failed', reason(e))
  }

  if (!key) return { removed: false, inUse: false }
  const result = await deleteCaseAssetObject({ caseId: input.caseId, reference: key }, bucket)
  return { removed: result.removed, inUse: result.inUse }
}
