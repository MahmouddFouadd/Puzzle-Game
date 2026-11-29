/**
 * Byte-level image inspection for Detective Studio uploads.
 *
 * The browser's File.type is attacker-controlled, so nothing here trusts it: the format is decided
 * from the file signature, dimensions are read from the container header, and payloads that start
 * with markup or a server-side script are rejected before they can be stored under an image name.
 *
 * This is a client-side gate. It stops operators from accidentally uploading the wrong file and it
 * keeps script payloads out of the normal path, but a hostile client can bypass it entirely — real
 * enforcement has to happen server-side (see PHASE_0_9_1_B_SECURITY_REMEDIATION.md, F-6).
 */

export type RasterFormat = 'png' | 'jpeg' | 'webp'

export type SniffedImage = {
  format: RasterFormat
  mime: 'image/png' | 'image/jpeg' | 'image/webp'
  ext: 'png' | 'jpg' | 'webp'
  width: number | null
  height: number | null
}

/** Largest accepted edge. Blocks decompression bombs that fit inside the byte limit. */
export const MAX_IMAGE_EDGE = 8192

const PNG_SIGNATURE = [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]

const startsWith = (bytes: Uint8Array, pattern: number[], at = 0): boolean =>
  pattern.every((value, i) => bytes[at + i] === value)

const ascii = (bytes: Uint8Array, at: number, length: number): string => {
  let out = ''
  for (let i = 0; i < length; i += 1) out += String.fromCharCode(bytes[at + i] ?? 0)
  return out
}

const u16be = (bytes: Uint8Array, at: number): number => ((bytes[at] ?? 0) << 8) | (bytes[at + 1] ?? 0)
const u32be = (bytes: Uint8Array, at: number): number =>
  ((bytes[at] ?? 0) * 0x1000000) + (((bytes[at + 1] ?? 0) << 16) | ((bytes[at + 2] ?? 0) << 8) | (bytes[at + 3] ?? 0))
const u24le = (bytes: Uint8Array, at: number): number =>
  (bytes[at] ?? 0) | ((bytes[at + 1] ?? 0) << 8) | ((bytes[at + 2] ?? 0) << 16)

/**
 * Markup / server-side script at the head of the file. A real raster starts with binary magic, so
 * this is a cheap extra reject for the "disguised as an image" case and gives a clearer error than
 * a generic signature mismatch.
 */
export function looksLikeActiveContent(bytes: Uint8Array): boolean {
  const head = new TextDecoder('latin1').decode(bytes.slice(0, 1024)).trimStart().toLowerCase()
  if (head.startsWith('<!doctype') || head.startsWith('<html') || head.startsWith('<svg')
    || head.startsWith('<?xml') || head.startsWith('<script') || head.startsWith('<?php')
    || head.startsWith('<%') || head.startsWith('#!')) return true
  // A short prefix of whitespace or a comment can hide the real payload; scan the head as well.
  return /<\?php|<script[\s>]|<svg[\s>]|<!doctype html/i.test(head)
}

/** JPEG frame header scan (SOF0..SOF15 except DHT/JPG/DAC) for width/height. */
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
      width: ((bytes[27] ?? 0) << 8 | (bytes[26] ?? 0)) & 0x3fff,
      height: ((bytes[29] ?? 0) << 8 | (bytes[28] ?? 0)) & 0x3fff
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

/** Returns the real raster format, or null when the bytes are not PNG/JPEG/WebP. */
export function sniffRasterImage(bytes: Uint8Array): SniffedImage | null {
  if (!bytes || bytes.length < 12) return null

  if (startsWith(bytes, PNG_SIGNATURE) && ascii(bytes, 12, 4) === 'IHDR' && bytes.length >= 24) {
    return {
      format: 'png', mime: 'image/png', ext: 'png',
      width: u32be(bytes, 16), height: u32be(bytes, 20)
    }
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
