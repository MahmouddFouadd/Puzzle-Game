/**
 * Geometry-only overlap analysis for Detective evidence hotspots.
 *
 * These numbers describe rectangle intersection, not whether an evidence object is wrong. An
 * overlap is a review priority: two clues can legitimately sit on the same object, and a hotspot
 * must never be shrunk just to lower a percentage. Hotspots are image-relative percentages
 * (0–100), so the same stored values produce the same result at every screen size.
 */
import type { Rect } from './hotspotGeometry'

export type OverlapSeverity = 'critical' | 'high' | 'medium' | 'low'

export type OverlapThresholds = {
  /** inclusive lower bound for critical */
  critical: number
  /** inclusive lower bound for high */
  high: number
  /** inclusive lower bound for medium */
  medium: number
}

/** Initial review thresholds. They are priorities, not publish errors. */
export const DEFAULT_OVERLAP_THRESHOLDS: OverlapThresholds = { critical: 30, high: 20, medium: 10 }

export const OVERLAP_SEVERITY_ORDER: readonly OverlapSeverity[] = ['critical', 'high', 'medium', 'low']

export type OverlapMetrics = {
  intersects: boolean
  intersectionWidth: number
  intersectionHeight: number
  intersectionArea: number
  smallerArea: number
  unionArea: number
  /** Intersection area as a percentage of the smaller rectangle. 0 when it does not intersect. */
  overlapPercent: number
  /** Intersection over union, 0–1. */
  iou: number
}

export type OverlapRisk = OverlapMetrics & {
  aId: string
  bId: string
  severity: OverlapSeverity
}

const round = (n: number, digits: number) => {
  const f = 10 ** digits
  return Math.round(n * f) / f
}

export function severityFor(percent: number, thresholds: OverlapThresholds = DEFAULT_OVERLAP_THRESHOLDS): OverlapSeverity {
  if (percent >= thresholds.critical) return 'critical'
  if (percent >= thresholds.high) return 'high'
  if (percent >= thresholds.medium) return 'medium'
  return 'low'
}

/** Metrics for one pair. Touching edges share no area and are not an intersection. */
export function analyzePair(a: Rect, b: Rect): OverlapMetrics {
  const left = Math.max(a.x, b.x)
  const top = Math.max(a.y, b.y)
  const right = Math.min(a.x + a.width, b.x + b.width)
  const bottom = Math.min(a.y + a.height, b.y + b.height)
  const intersectionWidth = Math.max(0, right - left)
  const intersectionHeight = Math.max(0, bottom - top)
  const intersectionArea = intersectionWidth * intersectionHeight
  const areaA = Math.max(0, a.width) * Math.max(0, a.height)
  const areaB = Math.max(0, b.width) * Math.max(0, b.height)
  const smallerArea = Math.min(areaA, areaB)
  const unionArea = areaA + areaB - intersectionArea
  const intersects = intersectionWidth > 0 && intersectionHeight > 0
  return {
    intersects,
    intersectionWidth: round(intersectionWidth, 3),
    intersectionHeight: round(intersectionHeight, 3),
    intersectionArea: round(intersectionArea, 3),
    smallerArea: round(smallerArea, 3),
    unionArea: round(unionArea, 3),
    overlapPercent: intersects && smallerArea > 0 ? round((intersectionArea / smallerArea) * 100, 2) : 0,
    iou: intersects && unionArea > 0 ? round(intersectionArea / unionArea, 4) : 0
  }
}

const rank = (severity: OverlapSeverity) => OVERLAP_SEVERITY_ORDER.indexOf(severity)

/**
 * Every intersecting pair in one scene, ordered by review urgency. Pairs are keyed by evidence id
 * (never by evidence_key) so two records with similar keys cannot be merged accidentally.
 */
export function analyzeOverlaps<T extends Rect & { id: string }>(
  boxes: readonly T[],
  thresholds: OverlapThresholds = DEFAULT_OVERLAP_THRESHOLDS
): OverlapRisk[] {
  const out: OverlapRisk[] = []
  for (let i = 0; i < boxes.length; i++) {
    for (let j = i + 1; j < boxes.length; j++) {
      const a = boxes[i]
      const b = boxes[j]
      const metrics = analyzePair(a, b)
      if (!metrics.intersects) continue
      out.push({ ...metrics, aId: a.id, bId: b.id, severity: severityFor(metrics.overlapPercent, thresholds) })
    }
  }
  return out.sort((x, y) =>
    rank(x.severity) - rank(y.severity) ||
    y.overlapPercent - x.overlapPercent ||
    x.aId.localeCompare(y.aId) ||
    x.bId.localeCompare(y.bId)
  )
}

/** Risks that involve one evidence item, for the selected-item sidebar. */
export function risksFor(risks: readonly OverlapRisk[], id: string | null | undefined): OverlapRisk[] {
  if (!id) return []
  return risks.filter((r) => r.aId === id || r.bId === id)
}
