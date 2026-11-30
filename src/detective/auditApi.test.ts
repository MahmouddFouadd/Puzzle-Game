import { beforeEach, describe, expect, it, vi } from 'vitest'

const mocks = vi.hoisted(() => ({ rpc: vi.fn() }))
vi.mock('../lib/supabase', () => ({ supabase: { rpc: mocks.rpc, from: vi.fn() } }))

import { auditErrorText, commitSceneAudit, loadAuditOverview } from './auditApi'
import type { CommitItem } from './audit'

const BATCH = '11111111-1111-4111-8111-111111111111'
const item: CommitItem = {
  evidence_id: '22222222-2222-4222-8222-222222222222',
  old_x: 10, old_y: 10, old_width: 5, old_height: 5,
  x: 20, y: 20, width: 5, height: 5,
  status: 'CORRECTED', note: null, old_image_path: 'media/scene.webp'
}

describe('audit API', () => {
  beforeEach(() => mocks.rpc.mockReset())

  it('sends the whole scene in one RPC call with the batch id and image path', async () => {
    mocks.rpc.mockResolvedValue({ data: { duplicate: false, batch_id: BATCH, items: 1, updated: 1, image_changed: true }, error: null })
    const result = await commitSceneAudit({ caseId: 'case-1', sceneId: 'scene-1', batchId: BATCH, imagePath: 'media/new.webp', items: [item] })
    expect(mocks.rpc).toHaveBeenCalledTimes(1)
    expect(mocks.rpc).toHaveBeenCalledWith('detective_audit_commit', {
      p_case: 'case-1', p_scene: 'scene-1', p_batch: BATCH, p_image_path: 'media/new.webp', p_items: [item]
    })
    expect(result.image_changed).toBe(true)
  })

  it('passes a duplicate batch result through instead of pretending it applied twice', async () => {
    mocks.rpc.mockResolvedValue({ data: { duplicate: true, batch_id: BATCH }, error: null })
    const result = await commitSceneAudit({ caseId: 'c', sceneId: 's', batchId: BATCH, imagePath: null, items: [item] })
    expect(result.duplicate).toBe(true)
  })

  it('surfaces a failed atomic commit as a thrown error (nothing is reported as saved)', async () => {
    mocks.rpc.mockResolvedValue({ data: null, error: { message: 'audit_stale' } })
    await expect(commitSceneAudit({ caseId: 'c', sceneId: 's', batchId: BATCH, imagePath: null, items: [item] })).rejects.toThrow('audit_stale')
  })

  it('translates server error codes bilingually', () => {
    expect(auditErrorText(new Error('audit_stale'), false)).toContain('Someone else changed')
    expect(auditErrorText(new Error('audit_stale'), true)).toContain('حد تاني عدّل')
    expect(auditErrorText(new Error('audit_note_required'), false)).toContain('written note')
    expect(auditErrorText(new Error('boom'), false)).toBe('boom')
  })

  it('loads the overview through the security-definer RPC', async () => {
    mocks.rpc.mockResolvedValue({ data: [{ case_id: '1' }], error: null })
    await expect(loadAuditOverview()).resolves.toEqual([{ case_id: '1' }])
    expect(mocks.rpc).toHaveBeenCalledWith('detective_audit_overview')
  })
})
