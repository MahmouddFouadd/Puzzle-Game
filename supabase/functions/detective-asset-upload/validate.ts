/**
 * Server-side validation for Detective case-asset uploads.
 *
 * This module is deliberately free of Deno APIs so it can be executed by the repository's
 * Vitest suite (`validate.test.ts`) as well as imported by the Edge Function. The browser has a
 * mirror of these rules (`src/detective/imageSignature.ts`) for immediate feedback, but this copy
 * is the one that decides: the client never supplies a trusted content type, extension or name.
 */

export const ASSET_BUCKET = 'detective-case-assets'
export const MAX_ASSET_BYTES = 5 * 1024 * 1024
export const MAX_ASSET_EDGE = 8192
export const ASSET_KINDS = ['cover', 'scene', 'evidence', 'suspect'] as const

export type AssetKind = (typeof ASSET_KINDS)[number]
export type AssetExt = 'png' | 'jpg' | 'webp'

export type AssetFormat = {
  format: 'png' | 'jpeg' | 'webp'
  mime: 'image/png' | 'image/jpeg' | 'image/webp'
  ext: AssetExt
  width: number | null
  height: number | null
}

export type AssetErrorCode =
  | 'empty_file'
  | 'file_too_large'
  | 'unsafe_content'
  | 'unsupported_type'
  | 'image_too_large'
  | 'invalid_filename'
  | 'mime_mismatch'
  | 'invalid_case_id'
  | 'invalid_kind'

export type AssetValidation =
  | { ok: true; format: AssetFormat; bytes: number }
  | { ok: false; code: AssetErrorCode }

const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i
const SHA_RE = /^[0-9a-f]{64}$/
const PNG_SIGNATURE = [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]
/** A raster extension followed by something executable: x.png.php, x.jpg.svg, x.webp.html ... */
const DANGEROUS_SUFFIX = /\.(png|jpe?g|webp)\.[a-z0-9]{1,8}$/i

const startsWith = (bytes: Uint8Array, pattern: number[], at = 0): boolean =>
  pattern.every((value, i) => bytes[at + i] === value)

const ascii = (bytes: Uint8Array, at: number, length: number): string => {
  let out = ''
  for (let i = 0; i < length; i += 1) out += String.fromCharCode(bytes[at + i] ?? 0)
  return out
}

const u16be = (bytes: Uint8Array, at: number): number => ((bytes[at] ?? 0) << 8) | (bytes[at + 1] ?? 0)
const u32be = (bytes: Uint8Array, at: number): number =>
  (bytes[at] ?? 0) * 0x1000000 + (((bytes[at + 1] ?? 0) << 16) | ((bytes[at + 2] ?? 0) << 8) | (bytes[at + 3] ?? 0))
const u24le = (bytes: Uint8Array, at: number): number =>
  (bytes[at] ?? 0) | ((bytes[at + 1] ?? 0) << 8) | ((bytes[at + 2] ?? 0) << 16)

/** Markup or server-side script at the head of the file: never a raster image. */
export function isActiveContent(bytes: Uint8Array): boolean {
  const head = new TextDecoder('latin1').decode(bytes.slice(0, 1024)).trimStart().toLowerCase()
  if (
    head.startsWith('<!doctype') || head.startsWith('<html') || head.startsWith('<svg') ||
    head.startsWith('<?xml') || head.startsWith('<script') || head.startsWith('<?php') ||
    head.startsWith('<%') || head.startsWith('#!')
  ) return true
  return /<\?php|<script[\s>]|<svg[\s>]|<!doctype html/i.test(head)
}

function jpegSize(bytes: Uint8Array): { width: number | null; height: number | null } {
  let i = 2
  while (i + 9 < bytes.length) {
    if (bytes[i] !== 0xff) { i += 1; continue }
    let marker = bytes[i + 1]
    while (marker === 0xff) { i += 1; marker = bytes[i + 1] }
    if (marker === undefined) break
    if (marker === 0xd8 || marker === 0xd9 || (marker >= 0xd0 && marker <= 0xd7)) { i += 2; continue }
    const length = u16be(bytes, i + 2)
    if (length < 2) break
    const isFrame = marker >= 0xc0 && marker <= 0xcf && marker !== 0xc4 && marker !== 0xc8 && marker !== 0xcc
    if (isFrame) return { height: u16be(bytes, i + 5), width: u16be(bytes, i + 7) }
    i += 2 + length
  }
  return { width: null, height: null }
}

function webpSize(bytes: Uint8Array): { width: number | null; height: number | null } {
  const chunk = ascii(bytes, 12, 4)
  if (chunk === 'VP8 ') {
    return {
      width: (((bytes[27] ?? 0) << 8) | (bytes[26] ?? 0)) & 0x3fff,
      height: (((bytes[29] ?? 0) << 8) | (bytes[28] ?? 0)) & 0x3fff
    }
  }
  if (chunk === 'VP8L') {
    const b = [bytes[21] ?? 0, bytes[22] ?? 0, bytes[23] ?? 0, bytes[24] ?? 0]
    return {
      width: 1 + (((b[1] & 0x3f) << 8) | b[0]),
      height: 1 + (((b[3] & 0x0f) << 10) | (b[2] << 2) | ((b[1] & 0xc0) >> 6))
    }
  }
  if (chunk === 'VP8X') {
    return { width: 1 + u24le(bytes, 24), height: 1 + u24le(bytes, 27) }
  }
  return { width: null, height: null }
}

/** The real raster format from the bytes alone; null for anything else (SVG, HTML, PHP, GIF...). */
export function sniffRaster(bytes: Uint8Array): AssetFormat | null {
  if (!bytes || bytes.length < 12) return null

  if (startsWith(bytes, PNG_SIGNATURE) && ascii(bytes, 12, 4) === 'IHDR' && bytes.length >= 24) {
    return { format: 'png', mime: 'image/png', ext: 'png', width: u32be(bytes, 16), height: u32be(bytes, 20) }
  }

  if (bytes[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff) {
    return { format: 'jpeg', mime: 'image/jpeg', ext: 'jpg', ...jpegSize(bytes) }
  }

  if (ascii(bytes, 0, 4) === 'RIFF' && ascii(bytes, 8, 4) === 'WEBP' && bytes.length >= 16) {
    const chunk = ascii(bytes, 12, 4)
    if (chunk === 'VP8 ' || chunk === 'VP8L' || chunk === 'VP8X') {
      return { format: 'webp', mime: 'image/webp', ext: 'webp', ...webpSize(bytes) }
    }
  }

  return null
}

export function isUuid(value: string | null | undefined): boolean {
  return UUID_RE.test((value ?? '').trim())
}

export function isAssetKind(value: string | null | undefined): value is AssetKind {
  return (ASSET_KINDS as readonly string[]).includes((value ?? '').trim())
}

/** `cases/<case-uuid>/<kind>/<sha256>.<ext>`; every component is validated, never concatenated raw. */
export function assetKey(caseId: string, kind: AssetKind, sha256: string, ext: string): string {
  if (!isUuid(caseId)) throw new Error('invalid_case_id')
  if (!isAssetKind(kind)) throw new Error('invalid_kind')
  const hash = sha256.toLowerCase()
  if (!SHA_RE.test(hash)) throw new Error('invalid_sha256')
  if (ext !== 'png' && ext !== 'jpg' && ext !== 'webp') throw new Error('unsupported_type')
  return `cases/${caseId.toLowerCase()}/${kind}/${hash}.${ext}`
}

/**
 * The server-side gate. Decides the format from the bytes, enforces the byte and dimension limits,
 * rejects active content and double extensions, and refuses a declared content type that disagrees
 * with the real payload. A missing or generic (`application/octet-stream`) type is accepted because
 * the signature, not the header, is authoritative.
 */
export function validateAsset(input: {
  bytes: Uint8Array
  declaredType?: string | null
  filename?: string | null
  caseId?: string | null
  kind?: string | null
}): AssetValidation {
  if (input.caseId !== undefined && !isUuid(input.caseId)) return { ok: false, code: 'invalid_case_id' }
  if (input.kind !== undefined && !isAssetKind(input.kind)) return { ok: false, code: 'invalid_kind' }

  const bytes = input.bytes
  if (!bytes || bytes.length === 0) return { ok: false, code: 'empty_file' }
  if (bytes.length > MAX_ASSET_BYTES) return { ok: false, code: 'file_too_large' }

  const name = (input.filename ?? '').trim()
  if (name) {
    // eslint-disable-next-line no-control-regex
    if (/[\u0000-\u001f\u007f]/.test(name)) return { ok: false, code: 'invalid_filename' }
    if (DANGEROUS_SUFFIX.test(name)) return { ok: false, code: 'invalid_filename' }
    if (name.split('/').length > 1 || name.split('\\').length > 1 || name === '.' || name === '..') {
      return { ok: false, code: 'invalid_filename' }
    }
  }

  if (isActiveContent(bytes)) return { ok: false, code: 'unsafe_content' }

  const format = sniffRaster(bytes)
  if (!format) return { ok: false, code: 'unsupported_type' }
  if (format.width === 0 || format.height === 0) return { ok: false, code: 'unsupported_type' }
  if ((format.width !== null && format.width > MAX_ASSET_EDGE) || (format.height !== null && format.height > MAX_ASSET_EDGE)) {
    return { ok: false, code: 'image_too_large' }
  }

  const declared = (input.declaredType ?? '').toLowerCase().split(';')[0].trim()
  if (declared && declared !== 'application/octet-stream' && declared.startsWith('image/')) {
    const declaredExt =
      declared === 'image/jpeg' ? 'jpg' : declared === 'image/png' ? 'png' : declared === 'image/webp' ? 'webp' : null
    if (declaredExt && declaredExt !== format.ext) return { ok: false, code: 'mime_mismatch' }
  }

  if (name) {
    const ext = /\.([a-z0-9]+)$/i.exec(name)?.[1]?.toLowerCase()
    if (ext) {
      const normalised = ext === 'jpeg' ? 'jpg' : ext
      if (normalised !== 'png' && normalised !== 'jpg' && normalised !== 'webp') return { ok: false, code: 'invalid_filename' }
      if (normalised !== format.ext) return { ok: false, code: 'mime_mismatch' }
    }
  }

  return { ok: true, format, bytes: bytes.length }
}
