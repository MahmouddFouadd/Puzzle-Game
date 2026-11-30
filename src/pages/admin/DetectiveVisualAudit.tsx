import { useCallback, useEffect, useMemo, useState } from 'react'
import { Link, useNavigate } from 'react-router-dom'
import { useI18n } from '../../lib/i18n'
import { buildAuditReport, type CaseAuditSummary } from '../../detective/audit'
import { loadAuditOverview, probeImages } from '../../detective/auditApi'
import { AuditCaseTable, AuditSummaryCards, statusText } from '../../detective/AuditCaseTable'

type ReviewFilter = 'ALL' | 'NEEDS' | 'CLEAN' | 'ISSUES'

export default function DetectiveVisualAudit() {
  const { lang } = useI18n()
  const ar = lang === 'ar'
  const navigate = useNavigate()
  const [rows, setRows] = useState<CaseAuditSummary[] | null>(null)
  const [error, setError] = useState('')
  const [status, setStatus] = useState('ALL')
  const [review, setReview] = useState<ReviewFilter>('ALL')
  const [query, setQuery] = useState('')
  const [loadErrors, setLoadErrors] = useState<Record<string, string[]>>({})
  const [scanning, setScanning] = useState(false)
  const [scanned, setScanned] = useState(false)

  const scan = useCallback(async (list: CaseAuditSummary[]) => {
    setScanning(true)
    try {
      const { failed } = await probeImages(list.flatMap((r) => r.images ?? []))
      const map: Record<string, string[]> = {}
      for (const row of list) map[row.case_id] = (row.images ?? []).filter((path) => failed.includes(path))
      setLoadErrors(map)
      setScanned(true)
    } catch {
      setScanned(false)
    } finally {
      setScanning(false)
    }
  }, [])

  const load = useCallback(async () => {
    setError('')
    try {
      const data = await loadAuditOverview()
      setRows(data)
      void scan(data)
    } catch (e) {
      setError((e as Error).message)
    }
  }, [scan])

  useEffect(() => { void load() }, [load])

  const withErrors = useMemo(
    () => (rows ?? []).map((r) => ({ ...r, load_errors: loadErrors[r.case_id]?.length ?? 0 })),
    [rows, loadErrors]
  )

  const statuses = useMemo(() => [...new Set((rows ?? []).map((r) => r.status))].sort(), [rows])
  const filtered = useMemo(() => withErrors.filter((r) => {
    if (status !== 'ALL' && r.status !== status) return false
    const issues = r.not_visible + r.image_replacement + r.manual_review + r.missing_images + (r.load_errors ?? 0)
    if (review === 'NEEDS' && r.needs_review === 0) return false
    if (review === 'CLEAN' && (r.needs_review > 0 || issues > 0)) return false
    if (review === 'ISSUES' && issues === 0) return false
    const text = `${r.title} ${r.title_ar} ${r.slug}`.toLowerCase()
    return !query.trim() || text.includes(query.trim().toLowerCase())
  }), [withErrors, status, review, query])

  const download = () => {
    const markdown = buildAuditReport(withErrors, {
      ar,
      generatedAt: new Date().toISOString(),
      source: ar ? 'قاعدة البيانات الحية — Detective ← المراجعة البصرية للأدلة' : 'Live database — Detective → Evidence Visual Audit'
    })
    const blob = new Blob([markdown], { type: 'text/markdown;charset=utf-8' })
    const url = URL.createObjectURL(blob)
    const a = document.createElement('a')
    a.href = url
    a.download = `detective-visual-audit-${new Date().toISOString().slice(0, 10)}.md`
    document.body.appendChild(a); a.click(); a.remove()
    URL.revokeObjectURL(url)
  }

  return (
    <div className="space-y-5" dir={ar ? 'rtl' : 'ltr'}>
      <header className="flex flex-wrap items-end justify-between gap-3">
        <div>
          <p className="text-xs uppercase tracking-[.25em] text-gold-400">Detective</p>
          <h1 className="font-display text-3xl">{ar ? 'المراجعة البصرية للأدلة' : 'Evidence Visual Audit'}</h1>
          <p className="mt-2 max-w-3xl text-sm opacity-75">
            {ar
              ? 'كل القضايا — منشورة ومسودة ومؤرشفة. راجع صورة كل مشهد، تأكد إن كل دليل ظاهر فعلًا وإن المربع بيغطيه، وصحّح الإحداثيات بأمان. مفيش حاجة بتتنشر من هنا.'
              : 'Every investigation — published, draft and archived. Check each scene image, confirm every evidence object is really visible and covered by its hotspot, and correct the percentages safely. Nothing is published from here.'}
          </p>
        </div>
        <div className="flex flex-wrap gap-2">
          <Link className="btn-ghost" to="/admin/detective">{ar ? '← استوديو المحقق' : '← Detective Studio'}</Link>
          <button type="button" className="btn-ghost" onClick={() => void scan(withErrors)} disabled={scanning}>
            {scanning ? (ar ? 'بنفحص الصور…' : 'Scanning images…') : (ar ? 'إعادة فحص الصور' : 'Rescan images')}
          </button>
          <button type="button" className="btn-primary" onClick={download} disabled={!rows?.length}>
            {ar ? 'تصدير التقرير' : 'Export report'}
          </button>
        </div>
      </header>

      {error && <p className="text-danger" role="alert">{error}</p>}
      {rows === null && !error && <p role="status">{ar ? 'بنحمّل القضايا…' : 'Loading investigations…'}</p>}

      {rows && (
        <>
          <AuditSummaryCards rows={withErrors} ar={ar} />

          <div className="card space-y-3">
            <div className="flex flex-wrap items-end gap-2">
              <label className="text-sm">
                {ar ? 'الحالة' : 'Status'}
                <select className="input mt-1 min-w-40" value={status} onChange={(e) => setStatus(e.target.value)}>
                  <option value="ALL">{ar ? 'كل الحالات' : 'All statuses'}</option>
                  {statuses.map((s) => <option key={s} value={s}>{statusText(s, ar)}</option>)}
                </select>
              </label>
              <label className="text-sm">
                {ar ? 'حالة المراجعة' : 'Review state'}
                <select className="input mt-1 min-w-44" value={review} onChange={(e) => setReview(e.target.value as ReviewFilter)}>
                  <option value="ALL">{ar ? 'الكل' : 'All'}</option>
                  <option value="NEEDS">{ar ? 'محتاجة مراجعة' : 'Needs review'}</option>
                  <option value="ISSUES">{ar ? 'فيها مشاكل بصرية' : 'With visual issues'}</option>
                  <option value="CLEAN">{ar ? 'مكتملة ونظيفة' : 'Clean & complete'}</option>
                </select>
              </label>
              <label className="min-w-52 flex-1 text-sm">
                {ar ? 'بحث' : 'Search'}
                <input className="input mt-1" value={query} onChange={(e) => setQuery(e.target.value)} placeholder={ar ? 'اسم القضية أو المعرّف' : 'Case title or slug'} />
              </label>
              <span className="text-xs opacity-60">
                {scanning ? (ar ? 'بنفحص صور المشاهد…' : 'Checking scene images…')
                  : scanned ? (ar ? 'اتفحصت صور المشاهد فعليًا ✓' : 'Scene images actually fetched ✓')
                    : (ar ? 'لسه ما افحصتش الصور' : 'Images not scanned yet')}
              </span>
            </div>

            <AuditCaseTable rows={filtered} ar={ar} loadErrors={loadErrors} onOpen={(id) => navigate(`/admin/detective/audit/${id}`)} />

            <p className="text-xs opacity-60">
              {ar
                ? '«مناطق سليمة» = إحداثيات داخل حدود الصورة. «اتراجعت» = مراجعة بشرية حديثة على نفس الصورة. مفيش رقم هنا معناه إن التحقيق ده اتأكد بصريًا.'
                : '“Valid regions” means in-bounds coordinates. “Reviewed” means a recent human review against the same image. No number here declares an investigation visually verified by itself.'}
            </p>
          </div>
        </>
      )}
    </div>
  )
}
