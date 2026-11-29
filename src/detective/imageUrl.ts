import { supabase } from '../lib/supabase'

export const DETECTIVE_IMAGE_BUCKET = 'detective-case-assets'
export const DETECTIVE_IMAGE_URL_TTL_SECONDS = 60 * 60

export type DetectiveImageReference =
  | { kind: 'empty' }
  | { kind: 'local'; url: string }
  | { kind: 'external'; url: string }
  | {
      kind: 'storage'
      bucket: typeof DETECTIVE_IMAGE_BUCKET
      path: string
      access: 'key' | 'public' | 'signed' | 'authenticated'
      url?: string
    }

type StorageObjectRoute = 'public' | 'sign' | 'authenticated'
const STORAGE_OBJECT_ROUTE = /^\/storage\/v1\/object\/(public|sign|authenticated)\/([^/]+)\/(.+)$/

export type DetectiveImageStorageClient = {
  from: (bucket: typeof DETECTIVE_IMAGE_BUCKET) => {
    getPublicUrl: (path: string) => { data: { publicUrl: string } }
    createSignedUrl: (path: string, expiresIn?: number) => Promise<{
      data: { signedUrl?: string } | null
      error: { message: string } | null
    }>
  }
}

export type ResolveDetectiveImageOptions = {
  supabaseUrl?: string
  storage?: DetectiveImageStorageClient
  expiresInSeconds?: number
}

function isSafeObjectPath(path: string): boolean {
  return Boolean(path) && !path.startsWith('/') && !path.includes('\\') &&
    !/[\u0000-\u001f\u007f?#]/.test(path) &&
    path.split('/').every((segment) => segment !== '' && segment !== '.' && segment !== '..')
}

function decodeStorageReference(route: RegExpExecArray, originalUrl?: string): DetectiveImageReference | null {
  let bucket: string
  let path: string
  try {
    bucket = decodeURIComponent(route[2])
    path = decodeURIComponent(route[3])
  } catch {
    throw new Error('invalid_image_reference')
  }
  if (bucket !== DETECTIVE_IMAGE_BUCKET) return null
  if (!isSafeObjectPath(path)) throw new Error('invalid_storage_path')

  const access = route[1] as StorageObjectRoute
  return {
    kind: 'storage',
    bucket: DETECTIVE_IMAGE_BUCKET,
    path,
    access: access === 'sign' ? 'signed' : access,
    ...(originalUrl ? { url: originalUrl } : {})
  }
}

/** Classify a persisted Detective image reference without making a network request. */
export function classifyDetectiveImageReference(
  reference: string | null | undefined,
  supabaseUrl = import.meta.env.VITE_SUPABASE_URL ?? ''
): DetectiveImageReference {
  const value = (reference ?? '').trim()
  if (!value) return { kind: 'empty' }

  if (/^https?:\/\//i.test(value)) {
    let url: URL
    try {
      url = new URL(value)
    } catch {
      throw new Error('invalid_image_reference')
    }
    if (url.username || url.password || !['http:', 'https:'].includes(url.protocol)) {
      throw new Error('invalid_image_reference')
    }

    let configuredOrigin = ''
    try { configuredOrigin = new URL(supabaseUrl).origin } catch { /* Supabase is not configured. */ }
    if (configuredOrigin && url.origin === configuredOrigin) {
      const route = STORAGE_OBJECT_ROUTE.exec(url.pathname)
      if (route) return decodeStorageReference(route, value) ?? { kind: 'external', url: value }
    }
    return { kind: 'external', url: value }
  }

  if (value.startsWith('//') || /^[a-z][a-z\d+.-]*:/i.test(value)) {
    throw new Error('invalid_image_reference')
  }

  // Also accept a same-origin Storage route when the database contains only its path.
  const routePath = value.startsWith('/') ? value : `/${value}`
  const route = STORAGE_OBJECT_ROUTE.exec(routePath)
  if (route) {
    const storageReference = decodeStorageReference(route)
    if (storageReference) return storageReference
  }

  // The uploader persists this exact namespace as bucket-relative object keys.
  const objectPath = value.replace(/^\/+/, '')
  if (objectPath.startsWith('cases/')) {
    if (!isSafeObjectPath(objectPath)) throw new Error('invalid_storage_path')
    return { kind: 'storage', bucket: DETECTIVE_IMAGE_BUCKET, path: objectPath, access: 'key' }
  }

  // Existing Detective media is served by the app itself, e.g. media/detective/... or demo/detective/...
  const localPath = value.split(/[?#]/, 1)[0].replace(/^\/+/, '')
  if (!isSafeObjectPath(localPath)) throw new Error('invalid_image_reference')
  return { kind: 'local', url: value.startsWith('/') ? value : `/${value}` }
}

/** A synchronous display value; Storage references use this bucket's public URL during refresh. */
export function immediateDetectiveImageUrl(
  reference: string | null | undefined,
  options: ResolveDetectiveImageOptions = {}
): string {
  try {
    const classified = classifyDetectiveImageReference(reference, options.supabaseUrl)
    if (classified.kind === 'local' || classified.kind === 'external') return classified.url
    if (classified.kind === 'storage') {
      if (classified.access === 'public' && classified.url) return classified.url
      const storage = options.storage ?? (supabase.storage as unknown as DetectiveImageStorageClient)
      return storage.from(classified.bucket).getPublicUrl(classified.path).data?.publicUrl ?? ''
    }
    return ''
  } catch {
    return ''
  }
}

/**
 * Resolve a Detective reference for display. Local and external URLs stay unchanged. Bucket-relative
 * keys use the bucket's public URL. Signed/authenticated references get a fresh signed URL; if that
 * cannot be minted, the current production bucket's public URL remains a valid fallback.
 */
export async function resolveDetectiveImageUrl(
  reference: string | null | undefined,
  options: ResolveDetectiveImageOptions = {}
): Promise<string> {
  const classified = classifyDetectiveImageReference(reference, options.supabaseUrl)
  if (classified.kind === 'empty') return ''
  if (classified.kind === 'local' || classified.kind === 'external') return classified.url
  if (classified.access === 'public' && classified.url) return classified.url

  const storage = options.storage ?? (supabase.storage as unknown as DetectiveImageStorageClient)
  const bucket = storage.from(classified.bucket)
  const publicUrl = bucket.getPublicUrl(classified.path).data?.publicUrl ?? ''
  if (classified.access === 'public') return classified.url ?? publicUrl
  if (classified.access === 'key') {
    if (!publicUrl) throw new Error('image_public_url_unavailable')
    return publicUrl
  }

  try {
    const { data, error } = await bucket.createSignedUrl(
      classified.path,
      options.expiresInSeconds ?? DETECTIVE_IMAGE_URL_TTL_SECONDS
    )
    if (!error && data?.signedUrl) return data.signedUrl
  } catch {
    // Continue to the public URL fallback for this public bucket.
  }

  if (publicUrl) return publicUrl
  throw new Error('image_sign_failed')
}
