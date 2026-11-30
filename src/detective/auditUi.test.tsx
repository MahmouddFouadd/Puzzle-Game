import { describe, expect, it } from 'vitest'
import { renderToString } from 'react-dom/server'
import { AuditCaseTable, AuditSummaryCards } from './AuditCaseTable'
import type { CaseAuditSummary } from './audit'
import { OverlapRiskPanel } from './OverlapRiskPanel'
import { analyzeOverlaps } from './overlapAnalysis'

const rows: CaseAuditSummary[] = [
  {
    case_id: 'c1', slug: 'the-sealed-manor', title: 'The Sealed Manor', title_ar: 'المنزل المغلق', status: 'PUBLISHED',
    scene_count: 3, evidence_count: 9, valid_regions: 9, reviewed: 6, correct: 4, corrected: 2,
    not_visible: 0, image_replacement: 0, manual_review: 0, needs_review: 3, missing_images: 0, images: [], load_errors: 1
  },
  {
    case_id: 'c2', slug: 'the-locked-room', title: 'The Locked Room', title_ar: 'الغرفة المقفولة', status: 'DRAFT',
    scene_count: 4, evidence_count: 7, valid_regions: 6, reviewed: 0, correct: 0, corrected: 0,
    not_visible: 1, image_replacement: 1, manual_review: 1, needs_review: 7, missing_images: 0, images: [], load_errors: 0
  }
]

const overlapItems = [
  { id: 'a1', title: 'Wet trail', titleAr: 'أثر مبلل' },
  { id: 'b1', title: 'Copied key trace', titleAr: 'أثر نسخة مفتاح' }
]
const overlapRisks = analyzeOverlaps([
  { id: 'a1', x: 10, y: 10, width: 20, height: 20 },
  { id: 'b1', x: 20, y: 20, width: 20, height: 20 }
])

describe('overlap risk panel', () => {
  it('names both sides of a pair and shows the geometric percentage in English', () => {
    const html = renderToString(<OverlapRiskPanel risks={overlapRisks} items={overlapItems} selected="a1" ar={false} onSelect={() => {}} />)
    expect(html).toContain('Hotspot overlaps')
    expect(html).toContain('Geometric intersection')
    expect(html).toContain('Wet trail')
    expect(html).toContain('Copied key trace')
    expect(html).toContain('25.0')
    expect(html).toContain('IoU')
    expect(html).toContain('aria-pressed="true"')
  })

  it('renders Arabic labels and keeps the severity queue', () => {
    const html = renderToString(<OverlapRiskPanel risks={overlapRisks} items={overlapItems} selected={null} ar onSelect={() => {}} />)
    expect(html).toContain('تداخل المربعات')
    expect(html).toContain('أثر مبلل')
    expect(html).toContain('أثر نسخة مفتاح')
    expect(html).toContain('حرج')
  })

  it('says so when a scene has no overlap', () => {
    const html = renderToString(<OverlapRiskPanel risks={[]} items={overlapItems} selected={null} ar={false} onSelect={() => {}} />)
    expect(html).toContain('No geometric overlap in this scene.')
  })
})

describe('audit table', () => {
  it('renders an LTR English table with status, counts and measured load errors', () => {
    const html = renderToString(<AuditCaseTable rows={rows} ar={false} onOpen={() => {}} loadErrors={{ c1: ['media/scene.webp'] }} />)
    expect(html).toContain('dir="ltr"')
    expect(html).toContain('Evidence')
    expect(html).toContain('Completion')
    expect(html).toContain('Missing images')
    expect(html).toContain('The Sealed Manor')
    expect(html).toContain('Draft')
    expect(html).toContain('66.7')
    expect(html).toContain('0%')
  })

  it('renders an RTL Arabic table and keeps the same numbers', () => {
    const html = renderToString(<AuditCaseTable rows={rows} ar onOpen={() => {}} loadErrors={{ c1: ['media/scene.webp'] }} />)
    expect(html).toContain('dir="rtl"')
    expect(html).toContain('القضية')
    expect(html).toContain('محتاجة مراجعة')
    expect(html).toContain('المنزل المغلق')
    expect(html).toContain('مسودة')
    expect(html).toContain('66.7')
  })

  it('summarizes the platform bilingually with the correct and corrected totals', () => {
    const en = renderToString(<AuditSummaryCards rows={rows} ar={false} />)
    expect(en).toContain('Needs review')
    expect(en).toContain('Load errors')
    expect(en).toContain('>Correct<')
    expect(en).toContain('>Corrected<')
    const ar = renderToString(<AuditSummaryCards rows={rows} ar />)
    expect(ar).toContain('محتاجة مراجعة')
    expect(ar).toContain('مش بتحمّل')
    expect(ar).toContain('صحيحة')
    expect(ar).toContain('اتصححت')
  })
})
