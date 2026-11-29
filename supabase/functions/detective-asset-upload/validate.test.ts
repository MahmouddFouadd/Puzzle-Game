import { describe, expect, it } from 'vitest'
import {
  MAX_ASSET_BYTES,
  assetKey,
  isActiveContent,
  isAssetKind,
  isUuid,
  sniffRaster,
  validateAsset
} from './validate'

const pad = (bytes: number[], total = 64): Uint8Array => {
  const out = new Uint8Array(Math.max(total, bytes.length))
  out.set(bytes)
  return out
}

function pngBytes(width = 32, height = 32): Uint8Array {
  const head = [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0x00, 0x00, 0x00, 0x0d,
    0x49, 0x48, 0x44, 0x52]
  const dims = [(width >>> 24) & 0xff, (width >>> 16) & 0xff, (width >>> 8) & 0xff, width & 0xff,
    (height >>> 24) & 0xff, (height >>> 16) & 0xff, (height >>> 8) & 0xff, height & 0xff]
  return pad([...head, ...dims])
}

function jpegBytes(width = 40, height = 30): Uint8Array {
  return pad([0xff, 0xd8, 0xff, 0xc0, 0x00, 0x11, 0x08,
    (height >> 8) & 0xff, height & 0xff, (width >> 8) & 0xff, width & 0xff, 0x03, 0x01, 0x11, 0x00])
}

function webpBytes(width = 24, height = 16): Uint8Array {
  const bytes = new Uint8Array(64)
  const ascii = (at: number, text: string) => { for (let i = 0; i < text.length; i += 1) bytes[at + i] = text.charCodeAt(i) }
  ascii(0, 'RIFF'); ascii(8, 'WEBP'); ascii(12, 'VP8 ')
  bytes[26] = width & 0xff; bytes[27] = (width >> 8) & 0x7f
  bytes[28] = height & 0xff; bytes[29] = (height >> 8) & 0x7f
  return bytes
}

const text = (value: string): Uint8Array => new TextEncoder().encode(value)
const CASE = '11111111-1111-4111-8111-111111111111'

describe('sniffRaster', () => {
  it('accepts real PNG, JPEG and WebP signatures and reads their dimensions', () => {
    expect(sniffRaster(pngBytes(100, 50))).toMatchObject({ format: 'png', ext: 'png', width: 100, height: 50 })
    expect(sniffRaster(jpegBytes(64, 48))).toMatchObject({ format: 'jpeg', ext: 'jpg', width: 64, height: 48 })
    expect(sniffRaster(webpBytes(20, 10))).toMatchObject({ format: 'webp', ext: 'webp' })
  })

  it('refuses formats that are not explicitly supported', () => {
    expect(sniffRaster(text('GIF89a'))).toBeNull()
    expect(sniffRaster(text('<svg xmlns="http://www.w3.org/2000/svg"></svg>'))).toBeNull()
    expect(sniffRaster(new Uint8Array([0x25, 0x50, 0x44, 0x46]))).toBeNull()
  })

  it('refuses a PNG signature without a real IHDR chunk', () => {
    const fake = pngBytes()
    fake[12] = 0x00
    expect(sniffRaster(fake)).toBeNull()
  })
})

describe('isActiveContent', () => {
  it.each([
    '<!doctype html><html></html>',
    '<svg onload="alert(1)"></svg>',
    '<?php system($_GET["c"]); ?>',
    '<?xml version="1.0"?>',
    '<script>alert(1)</script>',
    '#!/bin/sh\nrm -rf /',
    '<% Runtime.getRuntime().exec("id") %>'
  ])('flags %s', (payload) => {
    expect(isActiveContent(text(payload))).toBe(true)
  })

  it('does not flag binary raster bytes', () => {
    expect(isActiveContent(pngBytes())).toBe(false)
    expect(isActiveContent(jpegBytes())).toBe(false)
  })
})

describe('validateAsset', () => {
  it('accepts each supported raster format', () => {
    expect(validateAsset({ bytes: pngBytes(), declaredType: 'image/png', filename: 'a.png', caseId: CASE, kind: 'cover' }))
      .toMatchObject({ ok: true, format: { mime: 'image/png', ext: 'png' } })
    expect(validateAsset({ bytes: jpegBytes(), declaredType: 'image/jpeg', filename: 'a.jpeg', caseId: CASE, kind: 'scene' }))
      .toMatchObject({ ok: true, format: { ext: 'jpg' } })
    expect(validateAsset({ bytes: webpBytes(), declaredType: 'image/webp', filename: 'a.webp', caseId: CASE, kind: 'evidence' }))
      .toMatchObject({ ok: true, format: { ext: 'webp' } })
  })

  it('accepts a generic content type because the signature decides', () => {
    expect(validateAsset({ bytes: pngBytes(), declaredType: 'application/octet-stream', filename: 'blob' }))
      .toMatchObject({ ok: true })
  })

  it('rejects HTML disguised as PNG', () => {
    expect(validateAsset({ bytes: text('<!doctype html><script>alert(1)</script>'), declaredType: 'image/png', filename: 'x.png' }))
      .toMatchObject({ ok: false, code: 'unsafe_content' })
  })

  it('rejects SVG disguised as PNG', () => {
    expect(validateAsset({ bytes: text('<svg xmlns="http://www.w3.org/2000/svg"><script>alert(1)</script></svg>'), declaredType: 'image/png', filename: 'x.png' }))
      .toMatchObject({ ok: false, code: 'unsafe_content' })
  })

  it('rejects PHP disguised as PNG', () => {
    expect(validateAsset({ bytes: text('<?php echo 1; ?>'), declaredType: 'image/png', filename: 'x.png' }))
      .toMatchObject({ ok: false, code: 'unsafe_content' })
  })

  it('rejects a raster payload whose declared type disagrees with its bytes', () => {
    expect(validateAsset({ bytes: jpegBytes(), declaredType: 'image/png', filename: 'a.png' }))
      .toMatchObject({ ok: false, code: 'mime_mismatch' })
  })

  it('rejects double extensions and mismatched names', () => {
    for (const filename of ['x.png.php', 'x.png.svg', 'x.jpg.html', 'x.webp.exe', 'x.png.sh']) {
      expect(validateAsset({ bytes: pngBytes(), declaredType: 'image/png', filename }))
        .toMatchObject({ ok: false, code: 'invalid_filename' })
    }
    expect(validateAsset({ bytes: pngBytes(), filename: '../cover.png' })).toMatchObject({ ok: false, code: 'invalid_filename' })
    expect(validateAsset({ bytes: jpegBytes(), filename: 'x.png' })).toMatchObject({ ok: false, code: 'mime_mismatch' })
  })

  it('enforces the documented size limit', () => {
    const big = new Uint8Array(MAX_ASSET_BYTES + 1)
    big.set(pngBytes(), 0)
    expect(validateAsset({ bytes: big })).toMatchObject({ ok: false, code: 'file_too_large' })
  })

  it('rejects empty input and decompression bombs', () => {
    expect(validateAsset({ bytes: new Uint8Array(0) })).toMatchObject({ ok: false, code: 'empty_file' })
    expect(validateAsset({ bytes: pngBytes(9000, 32) })).toMatchObject({ ok: false, code: 'image_too_large' })
    expect(validateAsset({ bytes: pngBytes(0, 0) })).toMatchObject({ ok: false, code: 'unsupported_type' })
  })

  it('rejects an invalid case id or asset kind before anything else', () => {
    expect(validateAsset({ bytes: pngBytes(), caseId: 'not-a-uuid' })).toMatchObject({ ok: false, code: 'invalid_case_id' })
    expect(validateAsset({ bytes: pngBytes(), caseId: CASE, kind: 'avatar' })).toMatchObject({ ok: false, code: 'invalid_kind' })
  })
})

describe('key building', () => {
  it('builds cases/<uuid>/<kind>/<sha256>.<ext>', () => {
    const hash = 'a'.repeat(64)
    expect(assetKey(CASE, 'scene', hash, 'png')).toBe(`cases/${CASE}/scene/${hash}.png`)
  })

  it('refuses path tricks instead of sanitising them', () => {
    expect(() => assetKey('../evil', 'scene', 'a'.repeat(64), 'png')).toThrow('invalid_case_id')
    expect(() => assetKey(CASE, 'avatar' as never, 'a'.repeat(64), 'png')).toThrow('invalid_kind')
    expect(() => assetKey(CASE, 'scene', 'not-a-hash', 'png')).toThrow('invalid_sha256')
    expect(() => assetKey(CASE, 'scene', 'a'.repeat(64), 'svg')).toThrow('unsupported_type')
  })

  it('validates ids and kinds', () => {
    expect(isUuid(CASE)).toBe(true)
    expect(isUuid('  ')).toBe(false)
    expect(isAssetKind('suspect')).toBe(true)
    expect(isAssetKind('__proto__')).toBe(false)
  })
})
