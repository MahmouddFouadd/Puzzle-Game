import { OVERLAP_SEVERITY_ORDER, type OverlapRisk, type OverlapSeverity } from './overlapAnalysis'

export type OverlapItem = { id: string; title: string; titleAr: string }

type Props = {
  risks: readonly OverlapRisk[]
  items: readonly OverlapItem[]
  selected: string | null
  ar: boolean
  onSelect: (id: string) => void
}

const SEVERITY: Record<OverlapSeverity, { en: string; ar: string; className: string }> = {
  critical: { en: 'Critical', ar: 'حرج', className: 'border-[#e5484d]/60 bg-[#e5484d]/15 text-[#ff8b8e]' },
  high: { en: 'High', ar: 'عالي', className: 'border-amber-400/60 bg-amber-400/10 text-amber-200' },
  medium: { en: 'Medium', ar: 'متوسط', className: 'border-gold-400/50 bg-gold-400/10 text-gold-200' },
  low: { en: 'Low', ar: 'منخفض', className: 'border-parchment-200/25 bg-white/5 opacity-80' }
}
const RANK = (s: OverlapSeverity) => OVERLAP_SEVERITY_ORDER.indexOf(s)

/**
 * Review queue for geometric overlaps in one scene. Selecting either name is the reliable way to
 * reach a hotspot that is hidden under another one. Severity is a review priority, not a verdict.
 */
export function OverlapRiskPanel({ risks, items, selected, ar, onSelect }: Props) {
  const byId = new Map(items.map((i) => [i.id, i]))
  const sorted = [...risks].sort((a, b) => RANK(a.severity) - RANK(b.severity) || b.overlapPercent - a.overlapPercent)
  const counts = new Map<OverlapSeverity, number>()
  for (const r of sorted) counts.set(r.severity, (counts.get(r.severity) ?? 0) + 1)

  return (
    <section className="card space-y-2" aria-label={ar ? 'تداخل المربعات' : 'Hotspot overlaps'}>
      <div className="flex items-start justify-between gap-2">
        <div>
          <h3 className="font-display text-lg">{ar ? 'تداخل المربعات' : 'Hotspot overlaps'}</h3>
          <p className="text-[11px] opacity-60">
            {ar ? 'نسبة تقاطع هندسية — أولوية مراجعة، مش حكم على الدليل.' : 'Geometric intersection — a review priority, not a verdict on the evidence.'}
          </p>
        </div>
        <span className="shrink-0 rounded-full border border-parchment-200/20 px-2 py-0.5 text-xs">{sorted.length}</span>
      </div>

      {sorted.length > 0 && (
        <div className="flex flex-wrap gap-1 text-[11px]">
          {OVERLAP_SEVERITY_ORDER.map((s) => (
            <span key={s} className={`rounded-full border px-2 py-0.5 ${SEVERITY[s].className}`}>
              {ar ? SEVERITY[s].ar : SEVERITY[s].en} {counts.get(s) ?? 0}
            </span>
          ))}
        </div>
      )}

      {sorted.length === 0 ? (
        <p className="text-sm opacity-60">{ar ? 'مفيش تداخل هندسي في المشهد ده.' : 'No geometric overlap in this scene.'}</p>
      ) : (
        <ul className="space-y-1">
          {sorted.map((r) => {
            const a = byId.get(r.aId)
            const b = byId.get(r.bId)
            return (
              <li key={`${r.aId}:${r.bId}`} className={`rounded-lg border p-2 text-xs ${SEVERITY[r.severity].className}`}>
                <div className="flex flex-wrap items-center justify-between gap-1">
                  <span className="rounded px-1 font-medium">{ar ? SEVERITY[r.severity].ar : SEVERITY[r.severity].en}</span>
                  <span className="font-mono" dir="ltr">{r.overlapPercent.toFixed(1)}% · IoU {r.iou.toFixed(2)}</span>
                </div>
                <div className="mt-1 flex flex-wrap gap-1">
                  {[a, b].map((item, index) => item ? (
                    <button key={item.id} type="button" onClick={() => onSelect(item.id)}
                      aria-pressed={selected === item.id}
                      className={`min-h-8 max-w-full truncate rounded border px-2 py-1 text-start ${selected === item.id ? 'border-gold-400 bg-gold-400/20' : 'border-parchment-200/20 bg-black/20 hover:bg-white/5'}`}>
                      {ar ? item.titleAr || item.title : item.title || item.titleAr}
                      <span className="ms-1 opacity-50">{index === 0 ? 'A' : 'B'}</span>
                    </button>
                  ) : null)}
                </div>
              </li>
            )
          })}
        </ul>
      )}
    </section>
  )
}

export default OverlapRiskPanel
