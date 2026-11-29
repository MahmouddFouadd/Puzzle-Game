import { describe, expect, it, vi } from 'vitest'
import {
  classifyDetectiveImageReference,
  immediateDetectiveImageUrl,
  resolveDetectiveImageUrl,
  type DetectiveImageStorageClient
} from './imageUrl'

const projectUrl = 'https://zrbvgtqspekxrnnzegwh.supabase.co'
const objectKey = 'cases/a3df48bb-ab3d-4725-8d9d-7dd58e10d0d5/scene/0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef.webp'

function storageMock(options: {
  publicUrl?: string
  signedUrl?: string
  signError?: { message: string } | null
  rejectSign?: boolean
} = {}) {
  const getPublicUrl = vi.fn((path: string) => ({ data: { publicUrl: options.publicUrl ?? `${projectUrl}/storage/v1/object/public/detective-case-assets/${path}` } }))
  const createSignedUrl = vi.fn(async (_path: string, _expiresIn?: number) => {
    if (options.rejectSign) throw new Error('network')
    return {
      data: options.signError ? null : { signedUrl: options.signedUrl ?? `${projectUrl}/storage/v1/object/sign/detective-case-assets/${objectKey}?token=fresh` },
      error: options.signError ?? null
    }
  })
  const from = vi.fn((_bucket: 'detective-case-assets') => ({ getPublicUrl, createSignedUrl }))
  return { client: { from } as unknown as DetectiveImageStorageClient, from, getPublicUrl, createSignedUrl }
}

describe('Detective image URL resolver', () => {
  it('preserves and root-anchors existing app-local Detective image paths', async () => {
    expect(classifyDetectiveImageReference('media/detective/case/cover.webp')).toEqual({
      kind: 'local', url: '/media/detective/case/cover.webp'
    })
    expect(classifyDetectiveImageReference('/demo/detective/room-307/scene-1.webp')).toEqual({
      kind: 'local', url: '/demo/detective/room-307/scene-1.webp'
    })
    expect(immediateDetectiveImageUrl('media/detective/case/cover.webp')).toBe('/media/detective/case/cover.webp')
    expect(await resolveDetectiveImageUrl('demo/detective/room-307/scene-1.webp')).toBe('/demo/detective/room-307/scene-1.webp')
  })

  it('keeps external HTTP(S) URLs unchanged and does not send them to Storage', async () => {
    const storage = storageMock()
    const external = 'https://images.example.test/case.webp?version=3'
    expect(classifyDetectiveImageReference(external, projectUrl)).toEqual({ kind: 'external', url: external })
    expect(await resolveDetectiveImageUrl(external, { supabaseUrl: projectUrl, storage: storage.client })).toBe(external)
    expect(storage.from).not.toHaveBeenCalled()
  })

  it('resolves a bucket-relative case key to its Public URL', async () => {
    const storage = storageMock()
    const actual = await resolveDetectiveImageUrl(objectKey, { supabaseUrl: projectUrl, storage: storage.client })
    expect(storage.from).toHaveBeenCalledWith('detective-case-assets')
    expect(storage.getPublicUrl).toHaveBeenCalledWith(objectKey)
    expect(storage.createSignedUrl).not.toHaveBeenCalled()
    expect(actual).toBe(`${projectUrl}/storage/v1/object/public/detective-case-assets/${objectKey}`)
  })

  it('provides a Public URL immediately while a storage reference is being refreshed', () => {
    const storage = storageMock()
    const signedUrl = `${projectUrl}/storage/v1/object/sign/detective-case-assets/${objectKey}?token=old`
    const expected = `${projectUrl}/storage/v1/object/public/detective-case-assets/${objectKey}`
    expect(immediateDetectiveImageUrl(objectKey, { supabaseUrl: projectUrl, storage: storage.client })).toBe(expected)
    expect(immediateDetectiveImageUrl(signedUrl, { supabaseUrl: projectUrl, storage: storage.client })).toBe(expected)
    expect(storage.createSignedUrl).not.toHaveBeenCalled()
  })

  it('preserves a same-project Public Storage URL without signing it', async () => {
    const storage = storageMock()
    const publicUrl = `${projectUrl}/storage/v1/object/public/detective-case-assets/${objectKey}`
    expect(classifyDetectiveImageReference(publicUrl, projectUrl)).toMatchObject({ kind: 'storage', access: 'public', path: objectKey })
    expect(await resolveDetectiveImageUrl(publicUrl, { supabaseUrl: projectUrl, storage: storage.client })).toBe(publicUrl)
    expect(storage.from).not.toHaveBeenCalled()
  })

  it('resolves a path-only Public Storage route to its bucket URL', async () => {
    const storage = storageMock()
    const publicPath = `/storage/v1/object/public/detective-case-assets/${objectKey}`
    expect(classifyDetectiveImageReference(publicPath, projectUrl)).toMatchObject({ kind: 'storage', access: 'public', path: objectKey })
    expect(await resolveDetectiveImageUrl(publicPath, { supabaseUrl: projectUrl, storage: storage.client }))
      .toBe(`${projectUrl}/storage/v1/object/public/detective-case-assets/${objectKey}`)
    expect(storage.getPublicUrl).toHaveBeenCalledWith(objectKey)
    expect(storage.createSignedUrl).not.toHaveBeenCalled()
  })

  it('refreshes same-project Signed Storage URLs instead of reusing an expiring token', async () => {
    const storage = storageMock({ signedUrl: `${projectUrl}/storage/v1/object/sign/detective-case-assets/${objectKey}?token=refreshed` })
    const signedUrl = `${projectUrl}/storage/v1/object/sign/detective-case-assets/${objectKey}?token=old`
    expect(classifyDetectiveImageReference(signedUrl, projectUrl)).toMatchObject({ kind: 'storage', access: 'signed', path: objectKey })
    const actual = await resolveDetectiveImageUrl(signedUrl, { supabaseUrl: projectUrl, storage: storage.client })
    expect(storage.createSignedUrl).toHaveBeenCalledWith(objectKey, 3600)
    expect(actual).toContain('token=refreshed')
  })

  it('refreshes same-project Authenticated Storage URLs as signed URLs', async () => {
    const storage = storageMock({ signedUrl: `${projectUrl}/fresh-signed-url` })
    const authenticatedUrl = `${projectUrl}/storage/v1/object/authenticated/detective-case-assets/${objectKey}`
    expect(classifyDetectiveImageReference(authenticatedUrl, projectUrl)).toMatchObject({ kind: 'storage', access: 'authenticated', path: objectKey })
    expect(await resolveDetectiveImageUrl(authenticatedUrl, { supabaseUrl: projectUrl, storage: storage.client })).toBe(`${projectUrl}/fresh-signed-url`)
  })

  it('falls back to the current public bucket URL if a signed URL cannot be refreshed', async () => {
    const publicUrl = `${projectUrl}/storage/v1/object/public/detective-case-assets/${objectKey}`
    const storage = storageMock({ publicUrl, signError: { message: 'expired token' } })
    const signedUrl = `${projectUrl}/storage/v1/object/sign/detective-case-assets/${objectKey}?token=expired`
    expect(await resolveDetectiveImageUrl(signedUrl, { supabaseUrl: projectUrl, storage: storage.client })).toBe(publicUrl)
  })

  it('does not sign URLs from another Supabase project or another Storage bucket', async () => {
    const storage = storageMock()
    const otherProjectUrl = 'https://other-project.supabase.co/storage/v1/object/sign/detective-case-assets/file.webp?token=x'
    const otherBucketUrl = `${projectUrl}/storage/v1/object/public/story-originals/file.webp`
    expect(classifyDetectiveImageReference(otherProjectUrl, projectUrl)).toEqual({ kind: 'external', url: otherProjectUrl })
    expect(classifyDetectiveImageReference(otherBucketUrl, projectUrl)).toEqual({ kind: 'external', url: otherBucketUrl })
    expect(storage.from).not.toHaveBeenCalled()
  })

  it('rejects unsafe bucket-relative object paths', () => {
    expect(() => classifyDetectiveImageReference('cases/../private.webp', projectUrl)).toThrow('invalid_storage_path')
  })
})
