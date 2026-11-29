import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'

const state = vi.hoisted(() => ({ counts: {} as Record<string, number>, errors: {} as Record<string, string> }))

vi.mock('../lib/supabase', () => {
  const table = (name: string) => ({
    select: () => ({
      in: () => Promise.resolve({ count: state.counts[name] ?? 0, error: state.errors[name] ? { message: state.errors[name] } : null })
    })
  })
  return { supabase: { from: (name: string) => table(name), storage: { from: () => ({}) } } }
})

import {
  CASE_ASSET_KINDS, CASE_ASSET_MAX_BYTES, CaseAssetError, assetErrorText, assetObjectPath, caseAssetPath, countAssetReferences,
  deleteCaseAssetObject, isCaseAssetObjectPath, removeCaseAsset, replaceCaseAsset,
  sanitizeAssetFilename, sha256Hex, uploadCaseAsset, validateCaseAssetFile, type AssetBucketClient
} from './assets'

const CASE = '11111111-1111-4111-8111-111111111111'
const OTHER_CASE = '22222222-2222-4222-8222-222222222222'
const PROJECT = 'https://proj.supabase.co'

function bytes(text: string): Uint8Array { return new TextEncoder().encode(text) }

function file(type: string, text: string, name = 'crime scene.png'): File {
  const data = bytes(text)
  return { name, type, size: data.length, arrayBuffer: async () => data.buffer } as unknown as File
}

function oversized(type = 'image/png'): File {
  return { name: 'huge.png', type, size: 6 * 1024 * 1024 } as unknown as File
}

type FakeBucket = AssetBucketClient & { uploads: string[]; removals: string[]; stages: string[] }

function fakeBucket(overrides: { uploadError?: { message: string; statusCode?: string }; removeError?: boolean } = {}): FakeBucket {
  const uploads: string[] = []
  const removals: string[] = []
  return {
    uploads,
    removals,
    stages: [],
    upload: vi.fn(async (path: string) => {
      uploads.push(path)
      return { error: overrides.uploadError ?? null }
    }),
    remove: vi.fn(async (paths: string[]) => {
      removals.push(...paths)
      return { error: overrides.removeError ? { message: 'storage exploded' } : null }
    }),
    getPublicUrl: (path: string) => ({ data: { publicUrl: `${PROJECT}/storage/v1/object/public/detective-case-assets/${path}` } })
  }
}

beforeEach(() => {
  state.counts = {}
  state.errors = {}
  // The default argument of assetObjectPath() reads the configured project URL, exactly as the app does.
  vi.stubEnv('VITE_SUPABASE_URL', PROJECT)
})

afterEach(() => { vi.unstubAllEnvs() })

describe('bucket contract', () => {
  it('matches the limits and kinds that migrations 0035/0041 enforce', () => {
    expect(CASE_ASSET_MAX_BYTES).toBe(5242880)
    expect(CASE_ASSET_KINDS).toEqual(['cover', 'scene', 'evidence', 'suspect'])
  })
})

describe('validateCaseAssetFile', () => {
  it('accepts the three bucket MIME types and normalises image/jpg', () => {
    expect(validateCaseAssetFile(file('image/png', 'x'))).toEqual({ mime: 'image/png', ext: 'png', bytes: 1 })
    expect(validateCaseAssetFile(file('image/webp', 'x')).ext).toBe('webp')
    expect(validateCaseAssetFile(file('image/jpeg; charset=binary', 'x'))).toEqual({ mime: 'image/jpeg', ext: 'jpg', bytes: 1 })
    expect(validateCaseAssetFile(file('image/jpg', 'x')).mime).toBe('image/jpeg')
  })

  it('rejects SVG, other types, empty files and anything over the bucket limit', () => {
    expect(() => validateCaseAssetFile(file('image/svg+xml', '<svg/>'))).toThrowError(CaseAssetError)
    expect(() => validateCaseAssetFile(file('application/pdf', '%PDF'))).toThrowError('unsupported_type')
    expect(() => validateCaseAssetFile(file('', 'x'))).toThrowError('unsupported_type')
    expect(() => validateCaseAssetFile({ name: 'e.png', type: 'image/png', size: 0 })).toThrowError('empty_file')
    expect(() => validateCaseAssetFile(oversized())).toThrowError('file_too_large')
    // A 5 MB file is still allowed: the bucket limit is inclusive.
    expect(() => validateCaseAssetFile({ name: 'a.png', type: 'image/png', size: 5 * 1024 * 1024 })).not.toThrow()
  })

  it('never trusts a hostile file name', () => {
    expect(sanitizeAssetFilename('../../etc/passwd')).toBe('etc-passwd')
    expect(sanitizeAssetFilename('a\u0000b/../c.png')).toBe('ab-..-c.png')
  })
})

describe('storage keys', () => {
  it('builds a case-scoped, content-addressed key and derives the extension from the MIME type', async () => {
    const hash = await sha256Hex(bytes('evidence').buffer as ArrayBuffer)
    const key = caseAssetPath(CASE, 'scene', hash, 'png')
    expect(key).toBe(`cases/${CASE}/scene/${hash}.png`)
    // Retrying the same bytes produces the same key: that is the duplicate guard.
    expect(caseAssetPath(CASE, 'scene', hash, 'png')).toBe(key)
    const other = await sha256Hex(bytes('evidence 2').buffer as ArrayBuffer)
    expect(caseAssetPath(CASE, 'scene', other, 'png')).not.toBe(key)
  })

  it('refuses a bad case id, unknown kind or unknown extension', () => {
    const hash = 'a'.repeat(64)
    expect(() => caseAssetPath('not-a-uuid', 'scene', hash, 'png')).toThrowError('invalid_case_id')
    expect(() => caseAssetPath(CASE, 'avatar' as never, hash, 'png')).toThrowError('invalid_kind')
    expect(() => caseAssetPath(CASE, 'scene', hash, 'svg')).toThrowError('unsupported_type')
    expect(() => caseAssetPath(CASE, 'scene', '../..', 'png')).toThrowError('invalid_reference')
  })

  it('accepts only this case’s own namespace', async () => {
    const hash = await sha256Hex(bytes('x').buffer as ArrayBuffer)
    expect(isCaseAssetObjectPath(caseAssetPath(CASE, 'cover', hash, 'jpg'), CASE)).toBe(true)
    expect(isCaseAssetObjectPath(caseAssetPath(CASE, 'cover', hash, 'jpg'), OTHER_CASE)).toBe(false)
    expect(isCaseAssetObjectPath(`cases/${CASE}/scene/../../other/${hash}.png`, CASE)).toBe(false)
    expect(isCaseAssetObjectPath(`cases/${CASE}/scene/${hash}.svg`, CASE)).toBe(false)
    expect(isCaseAssetObjectPath(`stories/${CASE}/scene/${hash}.png`, CASE)).toBe(false)
    expect(isCaseAssetObjectPath('', CASE)).toBe(false)
  })

  it('extracts the key from a public URL of this bucket only', async () => {
    const hash = await sha256Hex(bytes('y').buffer as ArrayBuffer)
    const key = caseAssetPath(CASE, 'evidence', hash, 'webp')
    expect(assetObjectPath(`${PROJECT}/storage/v1/object/public/detective-case-assets/${key}`, PROJECT)).toBe(key)
    expect(assetObjectPath(key, PROJECT)).toBe(key)
    expect(assetObjectPath(`${PROJECT}/storage/v1/object/public/story-originals/${key}`, PROJECT)).toBeNull()
    expect(assetObjectPath(`https://evil.example/detective-case-assets/${key}`, PROJECT)).toBeNull()
    expect(assetObjectPath(`//evil.example/${key}`, PROJECT)).toBeNull()
    expect(assetObjectPath('javascript:alert(1)', PROJECT)).toBeNull()
    expect(assetObjectPath('cases/x/../../y.png', PROJECT)).toBeNull()
    expect(assetObjectPath('', PROJECT)).toBeNull()
    expect(assetObjectPath(null, PROJECT)).toBeNull()
  })
})

describe('uploadCaseAsset', () => {
  it('uploads once, reports stages in order and returns the public URL', async () => {
    const bucket = fakeBucket()
    const stages: string[] = []
    const result = await uploadCaseAsset({ caseId: CASE, kind: 'cover', file: file('image/png', 'cover'), onStage: (s) => stages.push(s) }, bucket)
    expect(bucket.uploads).toHaveLength(1)
    expect(bucket.uploads[0]).toMatch(new RegExp(`^cases/${CASE}/cover/[0-9a-f]{64}\\.png$`))
    expect(result.path).toBe(bucket.uploads[0])
    expect(result.url).toBe(`${PROJECT}/storage/v1/object/public/detective-case-assets/${result.path}`)
    expect(result.duplicate).toBe(false)
    expect(stages).toEqual(['validating', 'hashing', 'uploading', 'done'])
  })

  it('treats "already exists" as a successful duplicate retry instead of an error', async () => {
    const bucket = fakeBucket({ uploadError: { message: 'The resource already exists', statusCode: '409' } })
    const result = await uploadCaseAsset({ caseId: CASE, kind: 'scene', file: file('image/png', 'same') }, bucket)
    expect(result.duplicate).toBe(true)
    expect(result.path).toContain(`cases/${CASE}/scene/`)
  })

  it('surfaces a real storage failure as upload_failed', async () => {
    const bucket = fakeBucket({ uploadError: { message: 'new row violates row-level security policy', statusCode: '403' } })
    await expect(uploadCaseAsset({ caseId: CASE, kind: 'scene', file: file('image/png', 'nope') }, bucket)).rejects.toMatchObject({ code: 'upload_failed' })
  })

  it('does not upload an invalid file at all', async () => {
    const bucket = fakeBucket()
    await expect(uploadCaseAsset({ caseId: CASE, kind: 'scene', file: oversized() }, bucket)).rejects.toMatchObject({ code: 'file_too_large' })
    await expect(uploadCaseAsset({ caseId: CASE, kind: 'scene', file: file('image/gif', 'gif') }, bucket)).rejects.toMatchObject({ code: 'unsupported_type' })
    expect(bucket.uploads).toHaveLength(0)
  })
})

describe('replaceCaseAsset', () => {
  it('saves the new reference, then removes the previous object', async () => {
    const bucket = fakeBucket()
    const hash = await sha256Hex(bytes('old').buffer as ArrayBuffer)
    const previous = `${PROJECT}/storage/v1/object/public/detective-case-assets/cases/${CASE}/scene/${hash}.png`
    const persisted: Array<string | null> = []
    const result = await replaceCaseAsset({ caseId: CASE, kind: 'scene', file: file('image/png', 'new image'), previous, persist: async (ref) => { persisted.push(ref) } }, bucket)
    expect(persisted).toEqual([result.asset.url])
    expect(result.previousRemoved).toBe(true)
    expect(bucket.removals).toEqual([`cases/${CASE}/scene/${hash}.png`])
  })

  it('leaves an image from another case, or a manual URL, alone', async () => {
    const bucket = fakeBucket()
    const foreign = `${PROJECT}/storage/v1/object/public/detective-case-assets/cases/${OTHER_CASE}/scene/${'b'.repeat(64)}.png`
    const manual = '/brand-assets/legacy-cover.jpg'
    expect((await replaceCaseAsset({ caseId: CASE, kind: 'scene', file: file('image/png', 'one'), previous: foreign, persist: async () => {} }, bucket)).previousRemoved).toBe(false)
    expect((await replaceCaseAsset({ caseId: CASE, kind: 'scene', file: file('image/png', 'two'), previous: manual, persist: async () => {} }, bucket)).previousRemoved).toBe(false)
    expect(bucket.removals).toEqual([])
  })

  it('uploads a compensating delete when the database write fails, so no orphan or broken row remains', async () => {
    const bucket = fakeBucket()
    await expect(replaceCaseAsset({ caseId: CASE, kind: 'cover', file: file('image/png', 'x'), previous: null, persist: async () => { throw new Error('permission denied') } }, bucket))
      .rejects.toMatchObject({ code: 'persist_failed' })
    expect(bucket.removals).toEqual([bucket.uploads[0]])
  })
})

describe('removal', () => {
  it('clears the row first and then deletes the object', async () => {
    const bucket = fakeBucket()
    const hash = await sha256Hex(bytes('remove me').buffer as ArrayBuffer)
    const key = caseAssetPath(CASE, 'evidence', hash, 'png')
    const persisted: Array<string | null> = []
    const result = await removeCaseAsset({ caseId: CASE, reference: key, persist: async (ref) => { persisted.push(ref) } }, bucket)
    expect(persisted).toEqual([null])
    expect(result).toEqual({ removed: true, inUse: false })
    expect(bucket.removals).toEqual([key])
  })

  it('keeps an object that another row still points at', async () => {
    const bucket = fakeBucket()
    state.counts.detective_evidence = 1
    const hash = await sha256Hex(bytes('shared').buffer as ArrayBuffer)
    const key = caseAssetPath(CASE, 'evidence', hash, 'png')
    const result = await removeCaseAsset({ caseId: CASE, reference: key, persist: async () => {} }, bucket)
    expect(result).toEqual({ removed: false, inUse: true })
    expect(bucket.removals).toEqual([])
  })

  it('never deletes when the row could not be cleared', async () => {
    const bucket = fakeBucket()
    const key = caseAssetPath(CASE, 'cover', 'c'.repeat(64), 'jpg')
    await expect(removeCaseAsset({ caseId: CASE, reference: key, persist: async () => { throw new Error('denied') } }, bucket)).rejects.toMatchObject({ code: 'persist_failed' })
    expect(bucket.removals).toEqual([])
  })

  it('refuses a key that belongs to another case', async () => {
    const bucket = fakeBucket()
    await expect(deleteCaseAssetObject({ caseId: CASE, reference: caseAssetPath(OTHER_CASE, 'cover', 'd'.repeat(64), 'png') }, bucket))
      .rejects.toMatchObject({ code: 'cross_case_path' })
    await expect(deleteCaseAssetObject({ caseId: CASE, reference: 'https://evil.example/x.png' }, bucket))
      .rejects.toMatchObject({ code: 'invalid_reference' })
    expect(bucket.removals).toEqual([])
  })

  it('clears a manual or missing reference without touching storage', async () => {
    const bucket = fakeBucket()
    expect(await removeCaseAsset({ caseId: CASE, reference: '/legacy/x.png', persist: async () => {} }, bucket)).toEqual({ removed: false, inUse: false })
    expect(await removeCaseAsset({ caseId: CASE, reference: null, persist: async () => {} }, bucket)).toEqual({ removed: false, inUse: false })
    expect(bucket.removals).toEqual([])
  })

  it('reports a storage delete failure', async () => {
    const bucket = fakeBucket({ removeError: true })
    const key = caseAssetPath(CASE, 'scene', 'e'.repeat(64), 'webp')
    await expect(deleteCaseAssetObject({ caseId: CASE, reference: key }, bucket)).rejects.toMatchObject({ code: 'delete_failed' })
  })
})

describe('countAssetReferences', () => {
  it('sums every table that can hold an asset reference', async () => {
    state.counts = { detective_scenes: 1, detective_evidence: 2, detective_cases: 0, detective_suspects: 3 }
    expect(await countAssetReferences(caseAssetPath(CASE, 'cover', 'f'.repeat(64), 'png'), fakeBucket())).toBe(6)
  })

  it('reports a query failure instead of assuming the object is unreferenced', async () => {
    state.errors.detective_scenes = 'permission denied'
    await expect(countAssetReferences(caseAssetPath(CASE, 'cover', 'f'.repeat(64), 'png'), fakeBucket())).rejects.toMatchObject({ code: 'delete_failed' })
  })
})

describe('assetErrorText', () => {
  it('is bilingual for known codes', () => {
    expect(assetErrorText(new CaseAssetError('file_too_large'), true)).toContain('5 ميجابايت')
    expect(assetErrorText(new CaseAssetError('file_too_large'), false)).toContain('5 MB')
    expect(assetErrorText(new CaseAssetError('unsupported_type'), false)).toContain('PNG')
    expect(assetErrorText(new CaseAssetError('cross_case_path'), true)).toContain('قضية')
  })

  it('recognises network failures and falls back for anything else', () => {
    expect(assetErrorText(new Error('TypeError: Failed to fetch'), false)).toContain('Connection lost')
    expect(assetErrorText(new Error('boom'), false)).toContain('Something went wrong')
    expect(assetErrorText(new Error('boom'), true)).toContain('مشكلة')
  })
})
