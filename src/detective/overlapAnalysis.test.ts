import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'
import {
  analyzeOverlaps, analyzePair, DEFAULT_OVERLAP_THRESHOLDS, risksFor, severityFor,
  type OverlapThresholds
} from './overlapAnalysis'

describe('overlap metrics', () => {
  it('computes intersection, smaller-area percentage and IoU', () => {
    const m = analyzePair(
      { x: 0, y: 0, width: 20, height: 20 },
      { x: 10, y: 10, width: 20, height: 20 }
    )
    expect(m.intersects).toBe(true)
    expect(m.intersectionWidth).toBe(10)
    expect(m.intersectionHeight).toBe(10)
    expect(m.intersectionArea).toBe(100)
    expect(m.smallerArea).toBe(400)
    expect(m.unionArea).toBe(700)
    expect(m.overlapPercent).toBe(25)
    expect(m.iou).toBeCloseTo(100 / 700, 4)
  })

  it('treats edge contact as no intersection', () => {
    const m = analyzePair(
      { x: 0, y: 0, width: 10, height: 10 },
      { x: 10, y: 0, width: 10, height: 10 }
    )
    expect(m.intersects).toBe(false)
    expect(m.intersectionArea).toBe(0)
    expect(m.overlapPercent).toBe(0)
    expect(m.iou).toBe(0)
  })

  it('uses the smaller rectangle as the denominator for containment', () => {
    const m = analyzePair(
      { x: 0, y: 0, width: 40, height: 40 },
      { x: 10, y: 10, width: 5, height: 5 }
    )
    expect(m.overlapPercent).toBe(100)
    expect(m.iou).toBeCloseTo(25 / 1600, 4)
  })

  it('does not divide by zero for a zero-size rectangle', () => {
    const m = analyzePair(
      { x: 5, y: 5, width: 0, height: 10 },
      { x: 4, y: 4, width: 10, height: 10 }
    )
    expect(m.intersects).toBe(false)
    expect(m.overlapPercent).toBe(0)
    expect(Number.isFinite(m.iou)).toBe(true)
  })
})

describe('overlap review priorities', () => {
  it('honours the documented inclusive boundaries', () => {
    expect(severityFor(30)).toBe('critical')
    expect(severityFor(29.99)).toBe('high')
    expect(severityFor(20)).toBe('high')
    expect(severityFor(19.99)).toBe('medium')
    expect(severityFor(10)).toBe('medium')
    expect(severityFor(9.99)).toBe('low')
    expect(severityFor(0)).toBe('low')
  })

  it('accepts configurable thresholds without changing the geometry', () => {
    const strict: OverlapThresholds = { critical: 50, high: 40, medium: 25 }
    expect(severityFor(44.11, strict)).toBe('high')
    expect(severityFor(50, strict)).toBe('critical')
    expect(DEFAULT_OVERLAP_THRESHOLDS).toEqual({ critical: 30, high: 20, medium: 10 })
  })

  it('orders by severity then percentage and keys pairs by evidence id', () => {
    const risks = analyzeOverlaps([
      { id: 'id-a', x: 0, y: 0, width: 10, height: 10 },
      { id: 'id-b', x: 5, y: 0, width: 10, height: 10 },
      { id: 'id-c', x: 8, y: 0, width: 10, height: 10 }
    ])
    expect(risks.map((r) => [r.aId, r.bId])).toEqual([
      ['id-b', 'id-c'], ['id-a', 'id-b'], ['id-a', 'id-c']
    ])
    expect(risks[0].severity).toBe('critical')
    expect(risks.every((r) => r.aId !== r.bId)).toBe(true)
    expect(risksFor(risks, 'id-b').length).toBe(2)
    expect(risksFor(risks, null)).toEqual([])
  })

  it('leaves coincident and non-intersecting boxes alone when they only touch', () => {
    const risks = analyzeOverlaps([
      { id: 'one', x: 0, y: 0, width: 10, height: 10 },
      { id: 'two', x: 10, y: 0, width: 10, height: 10 }
    ])
    expect(risks).toEqual([])
  })
})

describe('known production overlap register', () => {
  const register = JSON.parse(readFileSync(new URL('../../docs/release/detective-overlap-register.json', import.meta.url), 'utf8')) as {
    thresholds: OverlapThresholds
    pairs: Array<{ case: string; scene: string; aKey: string; bKey: string; overlapPercent: number; severity: string }>
  }

  it('accounts for all 14 reported pairs exactly once', () => {
    expect(register.pairs).toHaveLength(14)
    const keys = register.pairs.map((p) => `${p.case}|${p.scene}|${p.aKey}|${p.bKey}`)
    expect(new Set(keys).size).toBe(14)
    expect(register.thresholds).toEqual(DEFAULT_OVERLAP_THRESHOLDS)
  })

  it('derives every register severity from the shared threshold policy', () => {
    for (const pair of register.pairs) {
      expect(severityFor(pair.overlapPercent, register.thresholds), `${pair.aKey} / ${pair.bKey}`).toBe(pair.severity)
    }
    // The brief called 23.57% and 20.11% critical; the documented thresholds put both at High.
    expect(register.pairs.filter((p) => p.severity === 'critical')).toHaveLength(2)
    expect(register.pairs.filter((p) => p.severity === 'high')).toHaveLength(2)
  })
})
