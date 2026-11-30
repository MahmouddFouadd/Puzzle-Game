import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'
import { analyzePair } from './overlapAnalysis'

type Box = { key: string; x: number; y: number; width: number; height: number }
const pack = JSON.parse(readFileSync(new URL('../../supabase/seed/packs/room-307.json', import.meta.url), 'utf8')) as {
  scenes: Array<{ position: number; title: string; evidence: Box[] }>
}
const scene = pack.scenes.find((s) => s.position === 3)!

describe('Room 307 CCTV hotspot', () => {
  it('covers the full monitor bank at the top-left of the verified Production image', () => {
    const cctv = scene.evidence.find((e) => e.key === 'cctv')!
    // The served image (sha256 b4270c38…) has its right monitor column ending near 72% and the
    // bottom bezel near 44%; the old 65.5x42 box clipped both.
    expect(cctv).toMatchObject({ x: 0, y: 0, width: 72, height: 44 })
    expect(cctv.x + cctv.width).toBeLessThanOrEqual(100)
    expect(cctv.y + cctv.height).toBeLessThanOrEqual(100)
    expect(cctv.width).toBeGreaterThanOrEqual(2)
    expect(cctv.height).toBeGreaterThanOrEqual(2)
  })

  it('does not swallow the scene evidence below the monitor desk', () => {
    const cctv = scene.evidence.find((e) => e.key === 'cctv')!
    for (const other of scene.evidence.filter((e) => e.key !== 'cctv')) {
      expect(analyzePair(cctv, other).intersects, `${other.key} must stay selectable`).toBe(false)
    }
  })

  it('keeps the two bottom edge-touching clues inside the image', () => {
    for (const key of ['knife-bag', 'access-log']) {
      const box = scene.evidence.find((e) => e.key === key)
      if (!box) continue // knife-bag is on scene 1; access-log on this scene
      expect(box.x).toBeGreaterThanOrEqual(0)
      expect(box.y).toBeGreaterThanOrEqual(0)
      expect(box.x + box.width).toBeLessThanOrEqual(100)
      expect(box.y + box.height).toBeLessThanOrEqual(100)
    }
    expect(scene.evidence.some((e) => e.key === 'access-log')).toBe(true)
  })
})
