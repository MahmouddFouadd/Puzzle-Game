import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'

type QueueRow = { id: string; object_path: string }
const db = vi.hoisted(() => ({
  counts: {} as Record<string, number>,
  errors: {} as Record<string, string>,
  queueRows: [] as QueueRow[],
  queued: [] as Array<Record<string, unknown>>,
  deletedQueue: [] as string[],
  updates: [] as Array<{ table: string; patch: Record<string, unknown>; id: string }>,
  affected: 1,
  updateError: null as string | null,
  insertError: null as { message: string; code?: string } | null,
  queueListError: null as string | null
}))

vi.mock('../lib/supabase', () => {
  const table = (name: string) => ({
    select: (_cols: string, opts?: { count?: string }) => {
      if (opts?.count) {
        return { in: async () => ({ count: db.counts[name] ?? 0, error: db.errors[name] ? { message: db.errors[name] } : null }) }
      }
      return { order: () => ({ limit: async () => ({ data: db.queueRows, error: db.queueListError ? { message: db.queueListError } : null }) }) }
    },
    insert: async (row: Record<string, unknown>) => { db.queued.push(row); return { error: db.insertError } },
    delete: () => ({
      eq: async (_column: string, value: string) => {
        db.deletedQueue.push(value)
        db.queueRows = db.queueRows.filter((r) => r.id !== value)
        return { error: null }
      }
    }),
    update: (patch: Record<string, unknown>) => ({
      eq: (_column: string, value: string) => {
        db.updates.push({ table: name, patch, id: value })
        const finish = () => ({
          select: async () => ({
            data: Array.from({ length: db.affected }, () => ({ id: value })),
            error: db.updateError ? { message: db.updateError } : null
          })
        })
        return { is: finish, eq: finish }
      }
    })
  })
  return { supabase: { from: (name: string) => table(name), storage: { from: () => ({}) } } }
})

import {
  CASE_ASSET_KINDS, CASE_ASSET_MAX_BYTES, CaseAssetError, assetErrorText, assetObjectPath, caseAssetPath,
  countAssetReferences, deleteCaseAssetObject, isCaseAssetObjectPath, persistReference, queueCleanup,
  removeCaseAsset, replaceCaseAsset, retryPendingCleanups, sanitizeAssetFilename, sha256Hex,
  functionUploader, uploadCaseAsset, validateCaseAssetFile, validateCaseAssetMetadata,
  type AssetBucketClient, type AssetUploader
} from './assets'

const CASE = '11111111-1111-4111-8111-111111111111'
const OTHER_CASE = '22222222-2222-4222-8222-222222222222'
const PROJECT = 'https://proj.supabase.co'
const url = (key: string) => `${PROJECT}/storage/v1/object/public/detective-case-assets/${key}`

// ---- real headers, so the signature gate is actually exercised -------------------------------
function pngBytes(width = 64, height = 64): Uint8Array {
  const bytes = new Uint8Array(33)
  bytes.set([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a], 0)
  const view = new DataView(bytes.buffer)
  view.setUint32(8, 13); bytes.set([0x49, 0x48, 0x44, 0x52], 12)
  view.setUint32(16, width); view.setUint32(20, height)
  return bytes
}
function jpegBytes(width = 64, height = 64): Uint8Array {
  const bytes = new Uint8Array(20)
  bytes.set([0xff, 0xd8, 0xff, 0xe0, 0x00, 0x04, 0x00, 0x00], 0)
  bytes.set([0xff, 0xc0, 0x00, 0x11, 0x08], 8)
  bytes[13] = height >> 8; bytes[14] = height & 0xff
  bytes[15] = width >> 8; bytes[16] = width & 0xff
  bytes[17] = 0x03; bytes[18] = 0xff; bytes[19] = 0xd9
  return bytes
}
function webpBytes(width = 64, height = 64): Uint8Array {
  const bytes = new Uint8Array(30)
  const view = new DataView(bytes.buffer)
  bytes.set([0x52, 0x49, 0x46, 0x46], 0); view.setUint32(4, 22, true)
  bytes.set([0x57, 0x45, 0x42, 0x50], 8); bytes.set([0x56, 0x50, 0x38, 0x58], 12)
  view.setUint32(16, 10, true)
  const w = width - 1; const h = height - 1
  bytes[24] = w & 0xff; bytes[25] = (w >> 8) & 0xff; bytes[26] = (w >> 16) & 0xff
  bytes[27] = h & 0xff; bytes[28] = (h >> 8) & 0xff; bytes[29] = (h >> 16) & 0xff
  return bytes
}
const text = (value: string) => new TextEncoder().encode(value)

function fileOf(bytes: Uint8Array, type = 'image/png', name = 'photo.png'): File {
  const copy = bytes.slice()
  return { name, type, size: copy.length, arrayBuffer: async () => copy.buffer } as unknown as File
}
const png = (name = 'photo.png', type = 'image/png') => fileOf(pngBytes(), type, name)

function huge(size: number, name = 'huge.png', type = 'image/png'): File {
  return { name, type, size, arrayBuffer: async () => new ArrayBuffer(size) } as unknown as File
}

type FakeBucket = AssetBucketClient & { uploads: string[]; removals: string[]; options: Array<Record<string, unknown> | undefined> }
function fakeBucket(overrides: { uploadError?: { message: string; statusCode?: string }; removeError?: { message: string } } = {}): FakeBucket {
  const uploads: string[] = []
  const removals: string[] = []
  const options: Array<Record<string, unknown> | undefined> = []
  return {
    uploads, removals, options,
    upload: vi.fn(async (path: string, _file: File, opts?: Record<string, unknown>) => {
      uploads.push(path); options.push(opts)
      return { error: overrides.uploadError ?? null }
    }),
    remove: vi.fn(async (paths: string[]) => {
      removals.push(...paths)
      return { error: overrides.removeError ?? null }
    }),
    getPublicUrl: (path: string) => ({ data: { publicUrl: url(path) } })
  }
}

beforeEach(() => {
  db.counts = {}; db.errors = {}; db.queueRows = []; db.queued = []; db.deletedQueue = []
  db.updates = []; db.affected = 1; db.updateError = null; db.insertError = null; db.queueListError = null
  vi.stubEnv('VITE_SUPABASE_URL', PROJECT)
})
afterEach(() => { vi.unstubAllEnvs() })

describe('bucket contract', () => {
  it('matches the limits and kinds that 0035/0041/0042 enforce', () => {
    expect(CASE_ASSET_MAX_BYTES).toBe(5242880)
    expect(CASE_ASSET_KINDS).toEqual(['cover', 'scene', 'evidence', 'suspect'])
  })
})

describe('byte validation (F-6, F-7)', () => {
  it('accepts real PNG, JPEG and WebP payloads and never trusts the declared type', async () => {
    expect(await validateCaseAssetFile(png())).toMatchObject({ mime: 'image/png', ext: 'png' })
    expect(await validateCaseAssetFile(fileOf(jpegBytes(), 'image/jpeg', 'a.jpg'))).toMatchObject({ mime: 'image/jpeg', ext: 'jpg' })
    expect(await validateCaseAssetFile(fileOf(webpBytes(), 'image/webp', 'a.webp'))).toMatchObject({ mime: 'image/webp', ext: 'webp' })
    // no declared type at all: the signature still decides
    expect(await validateCaseAssetFile(fileOf(pngBytes(), '', 'no-extension'))).toMatchObject({ mime: 'image/png' })
  })

  it('rejects SVG, HTML and PHP payloads even when declared image/png', async () => {
    const cases: Array<[string, string]> = [
      ['<svg xmlns="http://www.w3.org/2000/svg" onload="alert(1)"/>', 'image/png'],
      ['<!doctype html><html><script>alert(1)</script></html>', 'image/png'],
      ['<?php system($_GET["c"]); ?>', 'image/png'],
      ['<html></html>', 'image/jpeg']
    ]
    for (const [payload, type] of cases) {
      await expect(validateCaseAssetFile(fileOf(text(payload), type, 'evil.png'))).rejects.toMatchObject({ code: 'unsafe_content' })
    }
  })

  it('rejects a declared SVG or text type before reading bytes', () => {
    expect(() => validateCaseAssetMetadata({ name: 'x.png', type: 'image/svg+xml', size: 10 })).toThrowError('unsafe_content')
    expect(() => validateCaseAssetMetadata({ name: 'x.png', type: 'text/html', size: 10 })).toThrowError('unsafe_content')
    expect(() => validateCaseAssetMetadata({ name: 'x.png', type: 'application/xhtml+xml', size: 10 })).toThrowError('unsafe_content')
  })

  it('rejects binary payloads that are not a supported raster', async () => {
    await expect(validateCaseAssetFile(fileOf(new Uint8Array([1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12]), 'image/png', 'x.png')))
      .rejects.toMatchObject({ code: 'unsupported_type' })
    await expect(validateCaseAssetFile(fileOf(text('GIF89a......'), 'image/png', 'x.png')))
      .rejects.toMatchObject({ code: 'unsupported_type' })
  })

  it('rejects a declared type that contradicts the payload', async () => {
    await expect(validateCaseAssetFile(fileOf(jpegBytes(), 'image/png', 'a.png'))).rejects.toMatchObject({ code: 'mime_mismatch' })
    await expect(validateCaseAssetFile(fileOf(pngBytes(), 'image/webp', 'a.webp'))).rejects.toMatchObject({ code: 'mime_mismatch' })
  })

  it('rejects double extensions and dangerous names', async () => {
    for (const name of ['x.png.php', 'x.png.svg', 'x.png.html', 'x.png.exe', 'x.png.sh', 'x.png.jsp']) {
      await expect(validateCaseAssetFile(fileOf(pngBytes(), 'image/png', name))).rejects.toMatchObject({ code: 'invalid_filename' })
    }
    await expect(validateCaseAssetFile(fileOf(pngBytes(), 'image/png', 'x.exe'))).rejects.toMatchObject({ code: 'invalid_filename' })
  })

  it('normalises .jpeg and accepts an uppercase extension', async () => {
    expect(await validateCaseAssetFile(fileOf(jpegBytes(), 'image/jpeg', 'a.jpeg'))).toMatchObject({ ext: 'jpg' })
    expect(await validateCaseAssetFile(fileOf(pngBytes(), 'image/png', 'a.PNG'))).toMatchObject({ ext: 'png' })
  })

  it('enforces the documented size and a dimension cap', async () => {
    expect(() => validateCaseAssetMetadata(huge(CASE_ASSET_MAX_BYTES + 1))).toThrowError('file_too_large')
    expect(() => validateCaseAssetMetadata(huge(0))).toThrowError('empty_file')
    await expect(validateCaseAssetFile(fileOf(pngBytes(9000, 9000), 'image/png', 'big.png'))).rejects.toMatchObject({ code: 'image_too_large' })
    // bytes larger than the declared size are still caught
    await expect(validateCaseAssetFile(huge(CASE_ASSET_MAX_BYTES + 1))).rejects.toMatchObject({ code: 'file_too_large' })
  })
})

describe('storage keys', () => {
  it('builds a case-scoped, content-addressed key from the sniffed extension', async () => {
    const hash = await sha256Hex(pngBytes().slice().buffer as ArrayBuffer)
    const key = caseAssetPath(CASE, 'scene', hash, 'png')
    expect(key).toBe(`cases/${CASE}/scene/${hash}.png`)
    expect(caseAssetPath(CASE, 'scene', hash, 'png')).toBe(key)
    expect(() => caseAssetPath(CASE, 'scene', hash, 'svg')).toThrowError('unsupported_type')
    expect(() => caseAssetPath('not-a-uuid', 'scene', hash, 'png')).toThrowError('invalid_case_id')
    expect(() => caseAssetPath(CASE, 'avatar' as never, hash, 'png')).toThrowError('invalid_kind')
    expect(() => caseAssetPath(CASE, 'scene', '../..', 'png')).toThrowError('invalid_reference')
  })

  it('accepts only this case’s own namespace', async () => {
    const hash = await sha256Hex(pngBytes().slice().buffer as ArrayBuffer)
    expect(isCaseAssetObjectPath(caseAssetPath(CASE, 'cover', hash, 'jpg'), CASE)).toBe(true)
    expect(isCaseAssetObjectPath(caseAssetPath(CASE, 'cover', hash, 'jpg'), OTHER_CASE)).toBe(false)
    expect(isCaseAssetObjectPath(`cases/${CASE}/scene/../../other/${hash}.png`, CASE)).toBe(false)
    expect(isCaseAssetObjectPath(`cases/${CASE}/scene/${hash}.svg`, CASE)).toBe(false)
    expect(isCaseAssetObjectPath(`legacy/${hash}.png`, CASE)).toBe(false)
  })

  it('extracts the key from a public URL of this bucket only', async () => {
    const key = caseAssetPath(CASE, 'evidence', 'b'.repeat(64), 'webp')
    expect(assetObjectPath(url(key), PROJECT)).toBe(key)
    expect(assetObjectPath(key, PROJECT)).toBe(key)
    expect(assetObjectPath(url(key).replace('detective-case-assets', 'story-originals'), PROJECT)).toBeNull()
    expect(assetObjectPath(`https://evil.example/detective-case-assets/${key}`, PROJECT)).toBeNull()
    expect(assetObjectPath('/brand-assets/cover.png', PROJECT)).toBeNull()
    expect(assetObjectPath('', PROJECT)).toBeNull()
  })

  it('never trusts a hostile file name for display either', () => {
    expect(sanitizeAssetFilename('../../etc/passwd')).toBe('etc-passwd')
    expect(sanitizeAssetFilename('a\u0000b/../c.png')).toBe('ab-..-c.png')
  })
})

/** Stand-in for the Edge Function: keyed the way the endpoint keys it, recorded on the fake bucket. */
function fakeUploader(bucket: FakeBucket, overrides: { error?: CaseAssetError; duplicate?: boolean } = {}): AssetUploader {
  return async ({ caseId, kind, file }) => {
    if (overrides.error) throw overrides.error
    const data = await file.arrayBuffer()
    const info = await validateCaseAssetFile({ ...file, size: data.byteLength, arrayBuffer: async () => data })
    const path = caseAssetPath(caseId, kind, await sha256Hex(data), info.ext)
    await bucket.upload(path, file, { contentType: info.mime, upsert: false })
    return { path, url: url(path), duplicate: overrides.duplicate ?? false }
  }
}

describe('uploadCaseAsset', () => {
  it('validates locally, then hands the file to the server endpoint', async () => {
    const bucket = fakeBucket()
    const stages: string[] = []
    const result = await uploadCaseAsset({ caseId: CASE, kind: 'cover', file: png('cover.png'), onStage: (s) => stages.push(s) }, fakeUploader(bucket))
    expect(bucket.uploads).toHaveLength(1)
    expect(bucket.uploads[0]).toMatch(new RegExp(`^cases/${CASE}/cover/[0-9a-f]{64}\\.png$`))
    expect(result.url).toBe(url(result.path))
    expect(result.duplicate).toBe(false)
    expect(stages).toEqual(['validating', 'uploading', 'done'])
  })

  it('rejects an invalid file before any request is made', async () => {
    const bucket = fakeBucket()
    const uploader = fakeUploader(bucket)
    await expect(uploadCaseAsset({ caseId: CASE, kind: 'scene', file: huge(CASE_ASSET_MAX_BYTES + 1) }, uploader)).rejects.toMatchObject({ code: 'file_too_large' })
    await expect(uploadCaseAsset({ caseId: CASE, kind: 'scene', file: fileOf(text('<svg/>'), 'image/png', 'x.png') }, uploader)).rejects.toMatchObject({ code: 'unsafe_content' })
    await expect(uploadCaseAsset({ caseId: CASE, kind: 'avatar', file: png() }, uploader)).rejects.toMatchObject({ code: 'invalid_kind' })
    await expect(uploadCaseAsset({ caseId: 'nope', kind: 'scene', file: png() }, uploader)).rejects.toMatchObject({ code: 'invalid_case_id' })
    expect(bucket.uploads).toHaveLength(0)
  })

  it('passes the duplicate flag through for an identical retry', async () => {
    const result = await uploadCaseAsset({ caseId: CASE, kind: 'scene', file: png('same.png') }, fakeUploader(fakeBucket(), { duplicate: true }))
    expect(result.duplicate).toBe(true)
  })

  it('reports an uploader failure as upload_failed rather than claiming success', async () => {
    await expect(uploadCaseAsset({ caseId: CASE, kind: 'scene', file: png() }, fakeUploader(fakeBucket(), { error: new CaseAssetError('upload_failed') })))
      .rejects.toMatchObject({ code: 'upload_failed' })
  })
})

describe('functionUploader', () => {
  function invoker(result: { data?: unknown; error?: { message: string; context?: Response } | null }) {
    const calls: Array<{ name: string; body: FormData }> = []
    return {
      calls,
      invoke: async (name: string, options: { body: FormData }) => {
        calls.push({ name, body: options.body })
        return { data: result.data ?? null, error: result.error ?? null }
      }
    }
  }
  const okPath = `cases/${CASE}/scene/${'b'.repeat(64)}.png`
  const realFile = () => new File([pngBytes().slice().buffer as ArrayBuffer], 'photo.png', { type: 'image/png' })

  it('posts case_id, kind and the file to the upload endpoint', async () => {
    const fake = invoker({ data: { path: okPath, url: url(okPath), duplicate: false } })
    const result = await functionUploader(fake)({ caseId: CASE, kind: 'scene', file: realFile() })
    expect(fake.calls).toHaveLength(1)
    expect(fake.calls[0].name).toBe('detective-asset-upload')
    expect(fake.calls[0].body.get('case_id')).toBe(CASE)
    expect(fake.calls[0].body.get('kind')).toBe('scene')
    expect(fake.calls[0].body.get('file')).toBeInstanceOf(Blob)
    expect(result).toEqual({ path: okPath, url: url(okPath), duplicate: false })
  })

  it('refuses a key outside the case namespace, whatever the server says', async () => {
    const outside = `cases/${OTHER_CASE}/scene/${'c'.repeat(64)}.png`
    await expect(functionUploader(invoker({ data: { path: outside, url: url(outside) } }))({ caseId: CASE, kind: 'scene', file: realFile() }))
      .rejects.toMatchObject({ code: 'upload_failed' })
    await expect(functionUploader(invoker({ data: {} }))({ caseId: CASE, kind: 'scene', file: realFile() }))
      .rejects.toMatchObject({ code: 'upload_failed' })
  })

  it.each([
    [401, undefined, 'not_authenticated'],
    [403, 'forbidden', 'forbidden'],
    [413, 'file_too_large', 'file_too_large'],
    [415, 'unsafe_content', 'unsafe_content'],
    [415, 'unsupported_type', 'unsupported_type'],
    [415, 'image_too_large', 'image_too_large'],
    [404, 'case_not_found', 'invalid_case_id'],
    [502, 'upload_failed', 'upload_failed']
  ])('maps HTTP %s (%s) to %s', async (status, serverCode, expected) => {
    const body = JSON.stringify({ error: serverCode ?? 'unauthorized' })
    const error = { message: 'edge function returned a non-2xx status code', context: new Response(body, { status, headers: { 'Content-Type': 'application/json' } }) }
    await expect(functionUploader(invoker({ error }))({ caseId: CASE, kind: 'scene', file: realFile() }))
      .rejects.toMatchObject({ code: expected })
  })

  it('reports an undeployed endpoint instead of a generic upload failure', async () => {
    const error = { message: 'Failed to send a request to the Edge Function' }
    await expect(functionUploader(invoker({ error }))({ caseId: CASE, kind: 'scene', file: realFile() }))
      .rejects.toMatchObject({ code: 'uploader_unavailable' })
  })
})

describe('replaceCaseAsset', () => {
  const previousKey = caseAssetPath(CASE, 'scene', 'a'.repeat(64), 'png')

  it('saves the new reference, then removes the previous object', async () => {
    const bucket = fakeBucket()
    const persisted: Array<string | null> = []
    const result = await replaceCaseAsset({ caseId: CASE, kind: 'scene', file: png('new.png'), previous: url(previousKey), persist: async (ref) => { persisted.push(ref) } }, bucket, fakeUploader(bucket))
    expect(persisted).toEqual([result.asset.url])
    expect(result.previousRemoved).toBe(true)
    expect(bucket.removals).toEqual([previousKey])
  })

  it('leaves another case’s object, a legacy path and a manual path alone', async () => {
    const bucket = fakeBucket()
    const foreign = url(caseAssetPath(OTHER_CASE, 'scene', 'b'.repeat(64), 'png'))
    for (const previous of [foreign, '/brand-assets/legacy.jpg', 'legacy/cover.png']) {
      expect((await replaceCaseAsset({ caseId: CASE, kind: 'scene', file: png(), previous, persist: async () => {} }, bucket, fakeUploader(bucket))).previousRemoved).toBe(false)
    }
    expect(bucket.removals).toEqual([])
  })

  it('deletes the new object when the database write fails (no orphan, no broken row)', async () => {
    const bucket = fakeBucket()
    await expect(replaceCaseAsset({ caseId: CASE, kind: 'cover', file: png(), previous: null, persist: async () => { throw new Error('permission denied') } }, bucket, fakeUploader(bucket)))
      .rejects.toMatchObject({ code: 'persist_failed' })
    expect(bucket.removals).toEqual([bucket.uploads[0]])
    expect(db.queued).toEqual([])
  })

  it('propagates a lost optimistic race as a conflict', async () => {
    const bucket = fakeBucket()
    await expect(replaceCaseAsset({ caseId: CASE, kind: 'cover', file: png(), previous: null, persist: async () => { throw new CaseAssetError('conflict') } }, bucket, fakeUploader(bucket)))
      .rejects.toMatchObject({ code: 'conflict' })
    expect(bucket.removals).toEqual([bucket.uploads[0]])
  })

  it('records a failed cleanup in the durable queue instead of failing the replace', async () => {
    const bucket = fakeBucket({ removeError: { message: 'storage exploded' } })
    const result = await replaceCaseAsset({ caseId: CASE, kind: 'scene', file: png(), previous: url(previousKey), persist: async () => {} }, bucket, fakeUploader(bucket))
    expect(result.previousRemoved).toBe(false)
    expect(db.queued).toEqual([{ object_path: previousKey, case_id: CASE, last_error: 'storage exploded' }])
  })
})

describe('removal', () => {
  const key = caseAssetPath(CASE, 'evidence', 'c'.repeat(64), 'png')

  it('clears the row first and then deletes the object', async () => {
    const bucket = fakeBucket()
    const persisted: Array<string | null> = []
    expect(await removeCaseAsset({ caseId: CASE, reference: key, persist: async (ref) => { persisted.push(ref) } }, bucket))
      .toEqual({ removed: true, inUse: false })
    expect(persisted).toEqual([null])
    expect(bucket.removals).toEqual([key])
  })

  it('keeps an object that another row still points at, and one the database refuses to delete', async () => {
    db.counts.detective_evidence = 1
    const bucket = fakeBucket()
    expect(await removeCaseAsset({ caseId: CASE, reference: key, persist: async () => {} }, bucket)).toEqual({ removed: false, inUse: true })
    db.counts.detective_evidence = 0

    const guard = fakeBucket({ removeError: { message: 'detective_asset_in_use: cases/... (2 references)' } })
    expect(await deleteCaseAssetObject({ caseId: CASE, reference: key }, guard)).toEqual({ removed: false, path: key, inUse: true })
    expect(db.queued).toEqual([])
  })

  it('never deletes when the row could not be cleared', async () => {
    const bucket = fakeBucket()
    await expect(removeCaseAsset({ caseId: CASE, reference: key, persist: async () => { throw new Error('denied') } }, bucket)).rejects.toMatchObject({ code: 'persist_failed' })
    expect(bucket.removals).toEqual([])
  })

  it('refuses cross-case keys, legacy keys and external URLs', async () => {
    const bucket = fakeBucket()
    await expect(deleteCaseAssetObject({ caseId: CASE, reference: caseAssetPath(OTHER_CASE, 'cover', 'd'.repeat(64), 'png') }, bucket)).rejects.toMatchObject({ code: 'cross_case_path' })
    await expect(deleteCaseAssetObject({ caseId: CASE, reference: 'https://evil.example/x.png' }, bucket)).rejects.toMatchObject({ code: 'invalid_reference' })
    await expect(deleteCaseAssetObject({ caseId: CASE, reference: 'legacy/cover.png' }, bucket)).rejects.toMatchObject({ code: 'cross_case_path' })
    expect(bucket.removals).toEqual([])
  })

  it('clears a manual or missing reference without touching storage', async () => {
    const bucket = fakeBucket()
    expect(await removeCaseAsset({ caseId: CASE, reference: '/legacy/x.png', persist: async () => {} }, bucket)).toEqual({ removed: false, inUse: false })
    expect(await removeCaseAsset({ caseId: CASE, reference: null, persist: async () => {} }, bucket)).toEqual({ removed: false, inUse: false })
    expect(bucket.removals).toEqual([])
  })

  it('queues a storage delete failure and reports it', async () => {
    const bucket = fakeBucket({ removeError: { message: 'network error' } })
    await expect(deleteCaseAssetObject({ caseId: CASE, reference: key }, bucket)).rejects.toMatchObject({ code: 'delete_failed' })
    await expect(removeCaseAsset({ caseId: CASE, reference: key, persist: async () => {} }, bucket)).rejects.toMatchObject({ code: 'delete_failed' })
    expect(db.queued).toEqual([{ object_path: key, case_id: CASE, last_error: 'network error' }])
  })
})

describe('cleanup queue (F-4)', () => {
  const key = caseAssetPath(CASE, 'scene', 'e'.repeat(64), 'png')

  it('is idempotent and tolerant of a duplicate queue entry', async () => {
    expect(await queueCleanup(key, CASE, 'boom')).toBe(true)
    db.insertError = { message: 'duplicate key value violates unique constraint', code: '23505' }
    expect(await queueCleanup(key, CASE, 'boom')).toBe(true)
    expect(await queueCleanup('../../etc/passwd', CASE)).toBe(false)
  })

  it('retries idempotently: success and "still in use" both clear the entry, real failures stay', async () => {
    db.queueRows = [{ id: '1', object_path: key }, { id: '2', object_path: caseAssetPath(CASE, 'cover', 'f'.repeat(64), 'png') }]
    const bucket = fakeBucket()
    const once = await retryPendingCleanups(bucket)
    expect(once.removed).toBe(2)
    expect(db.deletedQueue).toEqual(['1', '2'])
    expect(once.pending).toBe(0)

    db.queueRows = [{ id: '3', object_path: key }]
    const failing = await retryPendingCleanups(fakeBucket({ removeError: { message: 'in use (2 references)' } }))
    expect(failing.kept).toBe(1)

    db.queueRows = [{ id: '4', object_path: key }]
    const broken = await retryPendingCleanups(fakeBucket({ removeError: { message: 'network down' } }))
    expect(broken.failed).toBe(1)
    expect(db.updates[db.updates.length - 1]).toMatchObject({ table: 'detective_asset_cleanups' })
  })
})

describe('persistReference (optimistic write)', () => {
  it('filters on the rendered value so a concurrent change cannot be overwritten', async () => {
    await persistReference({ table: 'detective_cases', id: 'case-1', column: 'cover_image_path', expected: null, next: 'x' })
    expect(db.updates[db.updates.length - 1]).toMatchObject({ table: 'detective_cases', patch: { cover_image_path: 'x' } })

    await persistReference({ table: 'detective_scenes', id: 'scene-1', column: 'image_path', expected: 'old', next: 'new' })
    expect(db.updates[db.updates.length - 1]).toMatchObject({ patch: { image_path: 'new' } })
  })

  it('reports a lost race as conflict and a database error as persist_failed', async () => {
    db.affected = 0
    await expect(persistReference({ table: 'detective_cases', id: 'c', column: 'cover_image_path', expected: 'a', next: 'b' }))
      .rejects.toMatchObject({ code: 'conflict' })
    db.affected = 1; db.updateError = 'permission denied'
    await expect(persistReference({ table: 'detective_cases', id: 'c', column: 'cover_image_path', expected: 'a', next: 'b' }))
      .rejects.toMatchObject({ code: 'persist_failed' })
  })
})

describe('countAssetReferences', () => {
  it('sums every table that can hold an asset reference', async () => {
    db.counts = { detective_scenes: 1, detective_evidence: 2, detective_cases: 0, detective_suspects: 3 }
    expect(await countAssetReferences(caseAssetPath(CASE, 'cover', 'f'.repeat(64), 'png'), fakeBucket())).toBe(6)
  })

  it('reports a query failure instead of assuming the object is unreferenced', async () => {
    db.errors.detective_scenes = 'permission denied'
    await expect(countAssetReferences(caseAssetPath(CASE, 'cover', 'f'.repeat(64), 'png'), fakeBucket())).rejects.toMatchObject({ code: 'delete_failed' })
  })
})

describe('assetErrorText', () => {
  it('is bilingual for every code the remediation added', () => {
    expect(assetErrorText(new CaseAssetError('file_too_large'), true)).toContain('5 ميجابايت')
    expect(assetErrorText(new CaseAssetError('unsafe_content'), false)).toContain('not a real image')
    expect(assetErrorText(new CaseAssetError('invalid_filename'), false)).toContain('double')
    expect(assetErrorText(new CaseAssetError('mime_mismatch'), false)).toContain('do not match')
    expect(assetErrorText(new CaseAssetError('image_too_large'), true)).toContain('8192')
    expect(assetErrorText(new CaseAssetError('conflict'), false)).toContain('Someone else changed')
    expect(assetErrorText(new CaseAssetError('cross_case_path'), true)).toContain('قضية')
  })

  it('recognises network failures and falls back for anything else', () => {
    expect(assetErrorText(new Error('TypeError: Failed to fetch'), false)).toContain('Connection lost')
    expect(assetErrorText(new Error('boom'), false)).toContain('Something went wrong')
  })
})
