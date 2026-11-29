import { describe, expect, it } from 'vitest'
import { MAX_IMAGE_EDGE, looksLikeActiveContent, sniffRasterImage } from './imageSignature'

/** Minimal but structurally real headers: signature + the fields the parser reads. */
export function pngBytes(width = 64, height = 64): Uint8Array {
  const bytes = new Uint8Array(33)
  bytes.set([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a], 0)
  const view = new DataView(bytes.buffer)
  view.setUint32(8, 13)
  bytes.set([0x49, 0x48, 0x44, 0x52], 12)
  view.setUint32(16, width)
  view.setUint32(20, height)
  return bytes
}

export function jpegBytes(width = 64, height = 64): Uint8Array {
  const bytes = new Uint8Array(20)
  bytes.set([0xff, 0xd8, 0xff, 0xe0, 0x00, 0x04, 0x00, 0x00], 0)
  bytes.set([0xff, 0xc0, 0x00, 0x11, 0x08], 8)
  bytes[13] = height >> 8; bytes[14] = height & 0xff
  bytes[15] = width >> 8; bytes[16] = width & 0xff
  bytes[17] = 0x03; bytes[18] = 0xff; bytes[19] = 0xd9
  return bytes
}

export function webpBytes(width = 64, height = 64): Uint8Array {
  const bytes = new Uint8Array(30)
  const view = new DataView(bytes.buffer)
  bytes.set([0x52, 0x49, 0x46, 0x46], 0)
  view.setUint32(4, 22, true)
  bytes.set([0x57, 0x45, 0x42, 0x50], 8)
  bytes.set([0x56, 0x50, 0x38, 0x58], 12)
  view.setUint32(16, 10, true)
  const w = width - 1; const h = height - 1
  bytes[24] = w & 0xff; bytes[25] = (w >> 8) & 0xff; bytes[26] = (w >> 16) & 0xff
  bytes[27] = h & 0xff; bytes[28] = (h >> 8) & 0xff; bytes[29] = (h >> 16) & 0xff
  return bytes
}

const text = (value: string) => new TextEncoder().encode(value)

describe('sniffRasterImage', () => {
  it('reads PNG, JPEG and WebP signatures and dimensions', () => {
    expect(sniffRasterImage(pngBytes(320, 200))).toMatchObject({ format: 'png', ext: 'png', mime: 'image/png', width: 320, height: 200 })
    expect(sniffRasterImage(jpegBytes(800, 600))).toMatchObject({ format: 'jpeg', ext: 'jpg', mime: 'image/jpeg', width: 800, height: 600 })
    expect(sniffRasterImage(webpBytes(1024, 768))).toMatchObject({ format: 'webp', ext: 'webp', mime: 'image/webp', width: 1024, height: 768 })
  })

  it('returns null for HTML, SVG, PHP, plain text and truncated data', () => {
    for (const payload of ['<!doctype html><h1>x</h1>', '<svg xmlns="http://www.w3.org/2000/svg"/>', '<?php echo 1; ?>', 'hello world, not an image', '']) {
      expect(sniffRasterImage(text(payload))).toBeNull()
    }
    expect(sniffRasterImage(new Uint8Array([0x89, 0x50, 0x4e]))).toBeNull()
    expect(sniffRasterImage(pngBytes().slice(0, 16))).toBeNull()
  })

  it('does not accept a file just because it starts with a PNG prefix in the wrong place', () => {
    const prefixed = new Uint8Array(40)
    prefixed.set(text('<html>'))
    expect(sniffRasterImage(prefixed)).toBeNull()
  })

  it('documents an edge limit that blocks decompression bombs', () => {
    expect(MAX_IMAGE_EDGE).toBe(8192)
    expect(sniffRasterImage(pngBytes(MAX_IMAGE_EDGE + 1, 10))?.width).toBe(MAX_IMAGE_EDGE + 1)
  })
})

describe('looksLikeActiveContent', () => {
  it('flags markup and server-side script at the head of the file', () => {
    for (const payload of [
      '<!DOCTYPE html><script>alert(1)</script>', '  <html><body>', '<svg onload=alert(1)>',
      '<?php system($_GET[1]); ?>', '<script>alert(1)</script>', '<% evil %>', '#!/bin/sh\nrm -rf /'
    ]) expect(looksLikeActiveContent(text(payload))).toBe(true)
  })

  it('flags a payload hidden behind a benign prefix', () => {
    expect(looksLikeActiveContent(text('GIF89a\n<?php echo 1; ?>'))).toBe(true)
  })

  it('does not flag real raster bytes', () => {
    expect(looksLikeActiveContent(pngBytes())).toBe(false)
    expect(looksLikeActiveContent(jpegBytes())).toBe(false)
    expect(looksLikeActiveContent(webpBytes())).toBe(false)
  })
})
