import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'

// Counts per table, so "still referenced" can be varied per scenario.
const state = vi.hoisted(() => ({ counts: {} as Record<string, number> }))

vi.mock('../../src/lib/supabase', () => {
  const table = (name: string) => ({
    select: () => ({ in: () => Promise.resolve({ count: state.counts[name] ?? 0, error: null }) })
  })
  return { supabase: { from: (name: string) => table(name), storage: { from: () => ({}) } } }
})

import {
  CaseAssetError, assetErrorText, assetObjectPath, caseAssetPath, deleteCaseAssetObject, removeCaseAsset, replaceCaseAsset,
  uploadCaseAsset, validateCaseAssetFile, type AssetBucketClient
} from '../../src/detective/assets'

const PROJECT = 'https://audit.supabase.co'
const CASE = '11111111-1111-4111-8111-111111111111'
const OTHER = '22222222-2222-4222-8222-222222222222'

function file(text: string, type = 'image/png', name = 'x.png'): File {
  const data = new TextEncoder().encode(text)
  return { name, type, size: data.length, arrayBuffer: async () => data.buffer } as unknown as File
}

type Harness = {
  bucket: AssetBucketClient
  store: Map<string, string>
  uploads: string[]
  removals: string[]
}

/** Storage double that enforces the real unique (bucket_id, name) behaviour: re-uploading a key 409s. */
function harness(initial: Record<string, string> = {}): Harness {
  const store = new Map(Object.entries(initial))
  const uploads: string[] = []
  const removals: string[] = []
  return {
    store,
    uploads,
    removals,
    bucket: {
      upload: vi.fn(async (path: string) => {
        uploads.push(path)
        if (store.has(path)) return { error: { message: 'The resource already exists', statusCode: '409' } }
        store.set(path, 'bytes')
        return { error: null }
      }),
      remove: vi.fn(async (paths: string[]) => {
        removalMode(paths, store, removals)
        return { error: null }
      }),
      getPublicUrl: (path: string) => ({ data: { publicUrl: `${PROJECT}/storage/v1/object/public/detective-case-assets/${path}` } })
    }
  }
}

let failRemove = false
function removalMode(paths: string[], store: Map<string, string>, removals: string[]) {
  if (failRemove) throw new Error('storage delete failed')
  for (const p of paths) { removals.push(p); store.delete(p) }
}

beforeEach(() => {
  state.counts = {}
  failRemove = false
  // assetObjectPath() reads the configured project URL, exactly as the app does in production.
  vi.stubEnv('VITE_SUPABASE_URL', PROJECT)
})
afterEach(() => { vi.unstubAllEnvs() })

describe('A. same file uploaded concurrently twice', () => {
  it('both attempts target the same content-addressed key and only one object exists', async () => {
    const h = harness()
    const f = file('identical bytes')
    const f2 = file('identical bytes')
    const [a, b] = await Promise.all([
      uploadCaseAsset({ caseId: CASE, kind: 'scene', file: f }, h.bucket),
      uploadCaseAsset({ caseId: CASE, kind: 'scene', file: f2 }, h.bucket)
    ])
    expect(a.path).toBe(b.path)
    expect(h.uploads).toEqual([a.path, a.path])
    expect(h.store.size).toBe(1)
    expect([a.duplicate, b.duplicate].filter(Boolean).length).toBe(1)
  })

  it('two different files with the same name never collide', async () => {
    const h = harness()
    const [a, b] = await Promise.all([
      uploadCaseAsset({ caseId: CASE, kind: 'cover', file: file('payload one', 'image/png', 'same-name.png') }, h.bucket),
      uploadCaseAsset({ caseId: CASE, kind: 'cover', file: file('payload two', 'image/png', 'same-name.png') }, h.bucket)
    ])
    expect(a.path).not.toBe(b.path)
    expect(h.store.size).toBe(2)
  })
})

describe('B. same file reused by multiple records', () => {
  it('removal keeps the object while another row still points at it', async () => {
    const key = caseAssetPath(CASE, 'scene', 'a'.repeat(64), 'png')
    const h = harness({ [key]: 'bytes' })
    // two scenes still reference it (the row being edited has already been cleared by persist)
    state.counts = { detective_scenes: 1, detective_evidence: 1 }
    const result = await removeCaseAsset({ caseId: CASE, reference: key, persist: async () => {} }, h.bucket)
    expect(result).toEqual({ removed: false, inUse: true })
    expect(h.removals).toEqual([])
    expect(h.store.has(key)).toBe(true)
  })

  it('removal proceeds once the last reference is gone', async () => {
    const key = caseAssetPath(CASE, 'scene', 'b'.repeat(64), 'png')
    const h = harness({ [key]: 'bytes' })
    state.counts = { detective_scenes: 0 }
    const result = await removeCaseAsset({ caseId: CASE, reference: key, persist: async () => {} }, h.bucket)
    expect(result).toEqual({ removed: true, inUse: false })
    expect(h.store.has(key)).toBe(false)
  })
})

describe('C. upload success followed by database persistence failure', () => {
  it('deletes the just-uploaded object and reports persist_failed', async () => {
    const h = harness()
    await expect(replaceCaseAsset({
      caseId: CASE, kind: 'cover', file: file('new'), previous: null,
      persist: async () => { throw new Error('permission denied for table detective_cases') }
    }, h.bucket)).rejects.toMatchObject({ code: 'persist_failed' })
    expect(h.uploads).toHaveLength(1)
    expect(h.removals).toEqual([h.uploads[0]])
    expect(h.store.size).toBe(0)          // no orphan
  })
})

describe('D. database update success followed by storage deletion failure', () => {
  it('keeps the new reference and reports success with an orphaned old object, never a broken row', async () => {
    const oldKey = caseAssetPath(CASE, 'scene', 'c'.repeat(64), 'png')
    const h = harness({ [oldKey]: 'old bytes' })
    let row: string | null = `${PROJECT}/storage/v1/object/public/detective-case-assets/${oldKey}`
    failRemove = true
    const result = await replaceCaseAsset({
      caseId: CASE, kind: 'scene', file: file('new bytes'), previous: row,
      persist: async (ref) => { row = ref }
    }, h.bucket)
    expect(row).toBe(result.asset.url)
    expect(result.previousRemoved).toBe(false)
    expect(h.store.has(oldKey)).toBe(true)   // orphan retained, not a dangling reference
    expect(h.store.has(result.asset.path)).toBe(true)
  })
})

describe('E. concurrent replacement and deletion (same field)', () => {
  it('interleaving 1: a remove that persists after a replace clears the row and orphans the new object', async () => {
    const oldKey = caseAssetPath(CASE, 'scene', 'd'.repeat(64), 'png')
    const h = harness({ [oldKey]: 'old bytes' })
    const oldRef = `${PROJECT}/storage/v1/object/public/detective-case-assets/${oldKey}`
    let row: string | null = oldRef

    // Pause the replace cleanup so the remove can land its own write first.
    let releaseCleanup!: () => void
    const cleanupGate = new Promise<void>((r) => { releaseCleanup = r })
    const gated: AssetBucketClient = {
      ...h.bucket,
      remove: async (paths: string[]) => {
        await cleanupGate
        removalMode(paths, h.store, h.removals)
        return { error: null }
      }
    }
    let persistedNew!: () => void
    const newPersisted = new Promise<void>((r) => { persistedNew = r })

    const replacing = replaceCaseAsset({
      caseId: CASE, kind: 'scene', file: file('replacement'), previous: oldRef,
      persist: async (ref) => { row = ref; persistedNew() }
    }, gated)
    await newPersisted                                              // new URL saved, cleanup blocked
    const removing = removeCaseAsset({ caseId: CASE, reference: oldRef, persist: async () => { row = null } }, h.bucket)
    await removing                                                   // remove wins the row
    releaseCleanup()
    const result = await replacing

    expect(row).toBeNull()                                           // the field is now empty
    expect(h.store.has(result.asset.path)).toBe(true)                // replacement object orphaned
    expect(h.store.has(oldKey)).toBe(false)                          // old object gone
    // Invariant that still holds: the row is not pointing at a deleted object.
    expect(row).toBeNull()
  })

  it('interleaving 2: a replace that persists last keeps a valid row and no broken reference', async () => {
    const oldKey = caseAssetPath(CASE, 'scene', 'e'.repeat(64), 'png')
    const h = harness({ [oldKey]: 'old bytes' })
    const oldRef = `${PROJECT}/storage/v1/object/public/detective-case-assets/${oldKey}`
    let row: string | null = oldRef

    await removeCaseAsset({ caseId: CASE, reference: oldRef, persist: async () => { row = null } }, h.bucket)
    const result = await replaceCaseAsset({
      caseId: CASE, kind: 'scene', file: file('replacement'), previous: oldRef,
      persist: async (ref) => { row = ref }
    }, h.bucket)

    expect(row).toBe(result.asset.url)
    expect(h.store.has(result.asset.path)).toBe(true)
    expect(h.store.has(oldKey)).toBe(false)
  })

  it('two concurrent replaces leave one row and at most one orphan', async () => {
    const firstKey = caseAssetPath(CASE, 'cover', 'f'.repeat(64), 'png')
    const h = harness({ [firstKey]: 'first' })
    const firstRef = `${PROJECT}/storage/v1/object/public/detective-case-assets/${firstKey}`
    let row: string | null = firstRef
    const [a, b] = await Promise.all([
      replaceCaseAsset({ caseId: CASE, kind: 'cover', file: file('A'), previous: firstRef, persist: async (r) => { row = r } }, h.bucket),
      replaceCaseAsset({ caseId: CASE, kind: 'cover', file: file('B'), previous: firstRef, persist: async (r) => { row = r } }, h.bucket)
    ])
    expect([a.asset.url, b.asset.url]).toContain(row)
    expect(h.store.has(firstKey)).toBe(false)
    expect(h.store.has(assetObjectPath(row, PROJECT)!)).toBe(true)   // the row never points at a deleted object
  })
})

describe('F. forged MIME types and payloads', () => {
  it('accepts a declared image/png regardless of the bytes (metadata-only validation)', async () => {
    // <svg onload=...>, <script>, PHP: all declared as image/png succeed the client gate,
    // because the client only sees File.type/File.size and never inspects content.
    for (const payload of ['<svg onload="alert(1)"></svg>', '<script>alert(1)</script>', '<?php echo 1; ?>']) {
      const f = { name: 'evil.png', type: 'image/png', size: payload.length, arrayBuffer: async () => new TextEncoder().encode(payload).buffer } as unknown as File
      expect(validateCaseAssetFile(f)).toMatchObject({ ext: 'png' })
    }
  })

  it('rejects the dangerous declared types outright', () => {
    for (const type of ['image/svg+xml', 'text/html', 'application/xhtml+xml', 'application/octet-stream', 'image/gif', '']) {
      expect(() => validateCaseAssetFile({ name: 'x', type, size: 10 })).toThrowError()
    }
  })

  it('an HTML file renamed .png is stored under a .png key (content type is what stops execution)', async () => {
    const h = harness()
    const result = await uploadCaseAsset({ caseId: CASE, kind: 'cover', file: file('<html><script>alert(1)</script></html>', 'image/png', 'x.html') }, h.bucket)
    expect(result.path.endsWith('.png')).toBe(true)
  })
})

describe('G. cross-case and external references', () => {
  it('refuses to delete another case object and an external URL', async () => {
    const h = harness()
    await expect(deleteCaseAssetObject({ caseId: CASE, reference: caseAssetPath(OTHER, 'cover', 'f'.repeat(64), 'png') }, h.bucket))
      .rejects.toMatchObject({ code: 'cross_case_path' })
    await expect(deleteCaseAssetObject({ caseId: CASE, reference: 'https://evil.example/a.png' }, h.bucket))
      .rejects.toMatchObject({ code: 'invalid_reference' })
    expect(h.removals).toEqual([])
  })

  it('clearing a manual / branded path never touches storage', async () => {
    const h = harness()
    expect(await removeCaseAsset({ caseId: CASE, reference: '/brand-assets/cover.png', persist: async () => {} }, h.bucket))
      .toEqual({ removed: false, inUse: false })
    expect(h.removals).toEqual([])
  })
})

describe('H. error copy (operator-facing precision)', () => {
  it('distinguishes every failure the audit exercised', () => {
    expect(assetErrorText(new CaseAssetError('cross_case_path'), false)).toContain('different case')
    expect(assetErrorText(new CaseAssetError('reference_in_use'), true)).toContain('مستخدمة')
    expect(assetErrorText(new CaseAssetError('upload_failed'), false)).toContain('upload failed')
    expect(assetErrorText(new Error('Failed to fetch'), false)).toContain('Connection lost')
  })
})
