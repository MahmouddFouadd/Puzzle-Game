/**
 * Detective case-asset upload endpoint.
 *
 * Why this exists: the Storage bucket policies alone cannot inspect a file's bytes, and a
 * `story.manage` client could otherwise POST any payload straight to `storage.objects` with a
 * raster-looking name. Migration `0044` therefore removes the client INSERT policy; the only writer
 * left is this function, which validates the bytes server-side and uploads with the service role.
 *
 * Trust boundaries:
 *   - the caller is authenticated and holds `story.manage` (checked with the user's own JWT);
 *   - the request body is bounded before it is buffered;
 *   - the format comes from the bytes, never from the multipart content type or the file name;
 *   - the storage key is built here from a validated UUID, a known kind and the SHA-256 of the bytes,
 *     so the client cannot influence the path.
 */

import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'
import { readBytesLimited } from './request-body.ts'
import { ASSET_BUCKET, MAX_ASSET_BYTES, assetKey, isAssetKind, isUuid, validateAsset } from './validate.ts'

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, apikey, content-type, x-client-info',
  'Access-Control-Allow-Methods': 'POST, OPTIONS'
}

/** Room for the multipart envelope (boundaries, headers, the two small fields). */
const MAX_REQUEST_BYTES = MAX_ASSET_BYTES + 128 * 1024

function json(status: number, body: unknown) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, 'Content-Type': 'application/json', 'Cache-Control': 'no-store' }
  })
}

function toHex(buffer: ArrayBuffer): string {
  return Array.from(new Uint8Array(buffer), (b) => b.toString(16).padStart(2, '0')).join('')
}

async function sha256Hex(bytes: Uint8Array): Promise<string> {
  const digest = await crypto.subtle.digest('SHA-256', bytes)
  return toHex(digest)
}

Deno.serve(async (request) => {
  if (request.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders })
  if (request.method !== 'POST') return json(405, { error: 'method_not_allowed' })

  const authorization = request.headers.get('Authorization')
  if (!authorization?.startsWith('Bearer ')) return json(401, { error: 'unauthorized' })

  const supabaseUrl = Deno.env.get('SUPABASE_URL')
  const anonKey = Deno.env.get('SUPABASE_ANON_KEY')
  const serviceRoleKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
  if (!supabaseUrl || !anonKey || !serviceRoleKey) return json(500, { error: 'server_configuration_missing' })

  const userClient = createClient(supabaseUrl, anonKey, { global: { headers: { Authorization: authorization } } })
  const { data: userResult, error: authError } = await userClient.auth.getUser()
  if (authError || !userResult.user) return json(401, { error: 'unauthorized' })

  const { data: allowed, error: permissionError } = await userClient.rpc('has_permission', { p: 'story.manage' })
  if (permissionError) return json(500, { error: 'permission_check_failed' })
  if (allowed !== true) return json(403, { error: 'forbidden' })

  const contentType = request.headers.get('Content-Type') ?? ''
  if (!/^multipart\/form-data;.*boundary=/i.test(contentType)) return json(415, { error: 'unsupported_media_type' })

  const contentLength = request.headers.get('Content-Length')
  if (contentLength !== null && !/^\d+$/.test(contentLength)) return json(400, { error: 'invalid_content_length' })
  if (contentLength !== null && Number(contentLength) > MAX_REQUEST_BYTES) return json(413, { error: 'file_too_large' })

  let bytes: Uint8Array
  try {
    bytes = await readBytesLimited(request.body, MAX_REQUEST_BYTES)
  } catch (error) {
    if (error instanceof Error && error.message === 'request_too_large') return json(413, { error: 'file_too_large' })
    return json(400, { error: 'invalid_body' })
  }
  if (bytes.length === 0) return json(400, { error: 'empty_file' })

  let form: FormData
  try {
    form = await new Response(bytes, { headers: { 'Content-Type': contentType } }).formData()
  } catch {
    return json(400, { error: 'invalid_multipart' })
  }

  const caseId = String(form.get('case_id') ?? '')
  const kind = String(form.get('kind') ?? '')
  const file = form.get('file')
  if (!isUuid(caseId)) return json(400, { error: 'invalid_case_id' })
  if (!isAssetKind(kind)) return json(400, { error: 'invalid_kind' })
  if (!(file instanceof File)) return json(400, { error: 'missing_file' })

  const fileBytes = new Uint8Array(await file.arrayBuffer())
  const validation = validateAsset({
    bytes: fileBytes,
    declaredType: file.type,
    filename: file.name,
    caseId,
    kind
  })
  if (!validation.ok) {
    const status = validation.code === 'file_too_large' ? 413 : validation.code === 'invalid_case_id' || validation.code === 'invalid_kind' ? 400 : 415
    return json(status, { error: validation.code })
  }

  const admin = createClient(supabaseUrl, serviceRoleKey, { auth: { persistSession: false, autoRefreshToken: false } })

  // The case must exist; a valid-looking UUID alone is not enough to write into the bucket.
  const { data: existingCase, error: caseError } = await admin.from('detective_cases').select('id').eq('id', caseId).maybeSingle()
  if (caseError) return json(500, { error: 'case_lookup_failed' })
  if (!existingCase) return json(404, { error: 'case_not_found' })

  let key: string
  try {
    key = assetKey(caseId, kind, await sha256Hex(fileBytes), validation.format.ext)
  } catch {
    return json(400, { error: 'invalid_key' })
  }

  const { error: uploadError } = await admin.storage.from(ASSET_BUCKET).upload(key, fileBytes, {
    contentType: validation.format.mime,
    upsert: false,
    cacheControl: '31536000'
  })

  let duplicate = false
  if (uploadError) {
    const status = String(uploadError.statusCode ?? '')
    const message = String(uploadError.message ?? '')
    if (status === '409' || /already exists|duplicate|resource already exists/i.test(message)) {
      duplicate = true
    } else {
      return json(502, { error: 'upload_failed' })
    }
  }

  const { data: publicUrl } = admin.storage.from(ASSET_BUCKET).getPublicUrl(key)
  if (!publicUrl?.publicUrl) return json(500, { error: 'public_url_unavailable' })

  return json(200, {
    path: key,
    url: publicUrl.publicUrl,
    mime: validation.format.mime,
    bytes: validation.bytes,
    duplicate
  })
})
