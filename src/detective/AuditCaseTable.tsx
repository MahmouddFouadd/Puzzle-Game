import { completionPercent, summarizePlatform, type CaseAuditSummary } from './audit'

const STATUS_TEXT: Record<string, [string, string]> = {
  DRAFT: ['مسودة', 'Draft'],
  IN_REVIEW: ['تحت المراجعة', 'In review'],
  APPROVED: ['معتمدة', 'Approved'],
  PUBLISHED: ['منشورة', 'Published'],
  ARCHIVED: ['مؤرشفة', 'Archived']
}

export function statusText(status: string, ar: boolean): string {
  return STATUS_TEXT[status]?.[ar ? 0 : 1] ?? status
}

export function AuditSummaryCards({ rows, ar }: { rows: CaseAuditSummary[]; ar: boolean }) {
  const total = summarizePlatform(rows)
  const items: Array<[string, string, string]> = ar
    ? [
        ['القضايا', String(total.cases), 'كل الحالات بما فيها المسودات والمؤرشفة'],
        ['المشاهد', String(total.scenes), 'مشاهد فيها أدلة'],
        ['الأدلة', String(total.evidence), 'إجمالي بنود الأدلة'],
        ['اتراجعت', `${total.reviewed} (${total.completion}%)`, 'مراجعة بصرية مكتملة'],
        ['محتاجة مراجعة', String(total.needsReview), 'لسه محتاجة عين بشرية'],
        ['صحيحة', String(total.correct), 'الكائن موجود والمربع بيغطيه'],
        ['اتصححت', String(total.corrected), 'الإحداثيات اتصححت'],
        ['مش ظاهرة', String(total.notVisible), 'الكائن مش موجود في الصورة'],
        ['صور بديلة', String(total.imageReplacement), 'الصورة مش مناسبة'],
        ['مراجعة يدوية', String(total.manualReview), 'الكائن غامض'],
        ['صور ناقصة', String(total.missingImages), 'مشاهد بلا صورة'],
        ['مش بتحمّل', String(total.loadErrors), 'أخطاء تحميل حقيقية بعد الفحص']
      ]
    : [
        ['Cases', String(total.cases), 'Published, draft and archived'],
        ['Scenes', String(total.scenes), 'Scenes holding evidence'],
        ['Evidence', String(total.evidence), 'Total evidence items'],
        ['Reviewed', `${total.reviewed} (${total.completion}%)`, 'Completed visual reviews'],
        ['Needs review', String(total.needsReview), 'Still waiting for a human'],
        ['Correct', String(total.correct), 'Object found and covered'],
        ['Corrected', String(total.corrected), 'Coordinates were fixed'],
        ['Not visible', String(total.notVisible), 'Object absent from the image'],
        ['Image replace', String(total.imageReplacement), 'Image unsuitable'],
        ['Manual review', String(total.manualReview), 'Ambiguous object'],
        ['Missing images', String(total.missingImages), 'Scenes with no image'],
        ['Load errors', String(total.loadErrors), 'Measured image failures']
      ]
  return (
    <dl className="grid grid-cols-2 gap-2 sm:grid-cols-3 xl:grid-cols-5">
      {items.map(([label, value, note]) => (
        <div key={label} className="card p-3">
          <dt className="text-xs uppercase tracking-widest opacity-60">{label}</dt>
          <dd className="mt-1 text-2xl font-display">{value}</dd>
          <dd className="text-[11px] opacity-50">{note}</dd>
        </div>
      ))}
    </dl>
  )
}

export function AuditCaseTable({
  rows,
  ar,
  onOpen,
  loadErrors
}: {
  rows: CaseAuditSummary[]
  ar: boolean
  onOpen: (caseId: string) => void
  loadErrors?: Record<string, string[]>
}) {
  const headers = ar
    ? ['القضية', 'الحالة', 'المشاهد', 'الأدلة', 'مناطق سليمة', 'محتاجة مراجعة', 'مش ظاهرة', 'صور بديلة', 'مراجعة يدوية', 'صور ناقصة', 'صور مش بتحمّل', 'الإنجاز', '']
    : ['Case', 'Status', 'Scenes', 'Evidence', 'Valid regions', 'Needs review', 'Not visible', 'Image replace', 'Manual review', 'Missing images', 'Load errors', 'Completion', '']
  return (
    <div className="card overflow-x-auto p-0" dir={ar ? 'rtl' : 'ltr'}>
      <table className="w-full min-w-[68rem] border-collapse text-sm">
        <thead>
          <tr className="border-b border-parchment-200/15 text-start">
            {headers.map((h, i) => (
              <th key={`${h}-${i}`} scope="col" className="p-2 text-start text-xs font-medium uppercase tracking-wider opacity-60">{h}</th>
            ))}
          </tr>
        </thead>
        <tbody>
          {rows.map((row) => {
            const pct = completionPercent(row)
            const failed = loadErrors?.[row.case_id]?.length ?? 0
            return (
              <tr key={row.case_id} className="border-b border-parchment-200/10 align-top">
                <td className="p-2">
                  <button type="button" className="text-start font-medium text-gold-300 hover:underline" onClick={() => onOpen(row.case_id)}>
                    {ar ? row.title_ar || row.title : row.title || row.title_ar}
                  </button>
                  <p className="text-xs opacity-60" dir="ltr">{row.slug}</p>
                </td>
                <td className="p-2 text-xs">{statusText(row.status, ar)}</td>
                <td className="p-2">{row.scene_count}</td>
                <td className="p-2">{row.evidence_count}</td>
                <td className="p-2">{row.valid_regions}</td>
                <td className={`p-2 ${row.needs_review ? 'text-amber-300' : 'text-teal-300'}`}>{row.needs_review}</td>
                <td className={`p-2 ${row.not_visible ? 'text-[#ff8b8e]' : ''}`}>{row.not_visible}</td>
                <td className={`p-2 ${row.image_replacement ? 'text-[#c4b5fd]' : ''}`}>{row.image_replacement}</td>
                <td className={`p-2 ${row.manual_review ? 'text-amber-300' : ''}`}>{row.manual_review}</td>
                <td className={`p-2 ${row.missing_images ? 'text-danger' : ''}`}>{row.missing_images}</td>
                <td className={`p-2 ${failed ? 'text-danger' : ''}`}>{failed}</td>
                <td className="p-2">
                  <div className="flex items-center gap-2">
                    <span className="h-1.5 w-20 overflow-hidden rounded-full bg-white/10" aria-hidden="true">
                      <span className="block h-full rounded-full bg-teal-400" style={{ width: `${Math.min(100, pct)}%` }} />
                    </span>
                    <span className="text-xs tabular-nums" dir="ltr">{pct}%</span>
                  </div>
                </td>
                <td className="p-2">
                  <button type="button" className="btn-ghost min-h-0 px-2 py-1 text-xs" onClick={() => onOpen(row.case_id)}>{ar ? 'افتح' : 'Open'}</button>
                </td>
              </tr>
            )
          })}
          {!rows.length && (
            <tr><td className="p-4 text-center opacity-60" colSpan={headers.length}>{ar ? 'مفيش قضايا مطابقة للفلتر.' : 'No cases match this filter.'}</td></tr>
          )}
        </tbody>
      </table>
    </div>
  )
}
