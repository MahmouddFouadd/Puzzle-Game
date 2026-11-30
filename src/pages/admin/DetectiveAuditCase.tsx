import { useCallback, useEffect, useMemo, useState } from 'react'
import { Link, useParams } from 'react-router-dom'
import { useI18n } from '../../lib/i18n'
import { auditScene, reviewLabel } from '../../detective/audit'
import { loadAuditCase, loadAuditLog, type AuditCaseDetail, type AuditLogRow } from '../../detective/auditApi'
import { EvidenceAuditEditor } from '../../detective/EvidenceAuditEditor'
import { statusText } from '../../detective/AuditCaseTable'

export default function DetectiveAuditCase() {
  const { id } = useParams<{ id: string }>()
  const caseId = id ?? ''
  const { lang } = useI18n()
  const ar = lang === 'ar'
  const [detail, setDetail] = useState<AuditCaseDetail | null>(null)
  const [error, setError] = useState('')
  const [active, setActive] = useState<string | null>(null)
  const [log, setLog] = useState<AuditLogRow[]>([])
  const [showLog, setShowLog] = useState(false)

  const load = useCallback(async () => {
    if (!caseId) return
    setError('')
    try {
      const data = await loadAuditCase(caseId)
      setDetail(data)
      setActive((current) => (current && data.scenes.some((s) => s.id === current) ? current : data.scenes[0]?.id ?? null))
      setLog(await loadAuditLog(caseId).catch(() => []))
    } catch (e) {
      setError((e as Error).message)
    }
  }, [caseId])
  useEffect(() => { setDetail(null); setActive(null); setError(''); void load() }, [load])

  const scenes = useMemo(() => (detail?.scenes ?? []).map((scene) => ({
    scene,
    audit: auditScene({
      sceneId: scene.id,
      imagePath: scene.image_path,
      evidence: detail?.evidence.filter((e) => e.scene_id === scene.id) ?? []
    })
  })), [detail])
  const current = scenes.find((s) => s.scene.id === active) ?? null
  const currentEvidence = useMemo(
    () => (detail && current ? detail.evidence.filter((e) => e.scene_id === current.scene.id) : []),
    [detail, current?.scene.id]
  )
  const totals = useMemo(() => scenes.reduce((acc, s) => ({
    evidence: acc.evidence + s.audit.evidenceCount,
    reviewed: acc.reviewed + s.audit.reviewed,
    needs: acc.needs + s.audit.needsReview,
    correct: acc.correct + s.audit.correct,
    corrected: acc.corrected + s.audit.corrected,
    notVisible: acc.notVisible + s.audit.notVisible,
    replacement: acc.replacement + s.audit.imageReplacement,
    manual: acc.manual + s.audit.manualReview
  }), { evidence: 0, reviewed: 0, needs: 0, correct: 0, corrected: 0, notVisible: 0, replacement: 0, manual: 0 }), [scenes])

  return (
    <div className="space-y-5" dir={ar ? 'rtl' : 'ltr'}>
      <header className="space-y-2">
        <Link className="text-sm text-gold-400" to="/admin/detective/audit">← {ar ? 'كل التحقيقات' : 'All investigations'}</Link>
        {detail && (
          <div className="flex flex-wrap items-end justify-between gap-3">
            <div>
              <p className="text-xs uppercase tracking-widest text-gold-400">
                {statusText(detail.case.status, ar)}{detail.version ? ` · v${detail.version.version_number}` : ''} · {detail.scenes.length} {ar ? 'مشاهد' : 'scenes'} · {totals.evidence} {ar ? 'دليل' : 'evidence'}
              </p>
              <h1 className="font-display text-3xl">{ar ? detail.case.title_ar : detail.case.title}</h1>
              <p className="opacity-70">{ar ? detail.case.title : detail.case.title_ar}</p>
            </div>
            <div className="flex flex-wrap gap-2">
              <Link className="btn-ghost" to={`/admin/detective/${detail.case.id}`}>{ar ? 'محرر القضية' : 'Case editor'}</Link>
              <button type="button" className="btn-ghost" onClick={() => setShowLog((v) => !v)}>
                {ar ? `سجل المراجعة (${log.length})` : `Audit history (${log.length})`}
              </button>
            </div>
          </div>
        )}
      </header>

      {error && <p className="text-danger" role="alert">{error}</p>}
      {!detail && !error && <p role="status">{ar ? 'بنحمّل المشاهد…' : 'Loading scenes…'}</p>}

      {detail && !detail.version && <p className="card">{ar ? 'القضية دي مالها نسخة محتوى.' : 'This case has no content version.'}</p>}

      {detail && detail.version && (
        <>
          <div className="grid grid-cols-2 gap-2 text-sm sm:grid-cols-4 lg:grid-cols-8">
            {[
              [ar ? 'الأدلة' : 'Evidence', totals.evidence],
              [ar ? 'اتراجعت' : 'Reviewed', totals.reviewed],
              [ar ? 'محتاجة مراجعة' : 'Needs review', totals.needs],
              [ar ? 'صحيحة' : 'Correct', totals.correct],
              [ar ? 'اتصححت' : 'Corrected', totals.corrected],
              [ar ? 'مش ظاهرة' : 'Not visible', totals.notVisible],
              [ar ? 'صور بديلة' : 'Image replace', totals.replacement],
              [ar ? 'مراجعة يدوية' : 'Manual review', totals.manual]
            ].map(([label, value]) => (
              <div key={String(label)} className="card p-2">
                <p className="text-[11px] uppercase tracking-widest opacity-60">{label}</p>
                <p className="font-display text-2xl">{value}</p>
              </div>
            ))}
          </div>

          <div className="flex flex-wrap gap-2">
            {scenes.map(({ scene, audit }) => (
              <button key={scene.id} type="button" onClick={() => setActive(scene.id)}
                className={`rounded-xl border px-3 py-1.5 text-sm ${scene.id === active ? 'border-gold-400 bg-gold-400/15' : 'border-parchment-200/20'}`}>
                {scene.position}. {ar ? scene.title_ar : scene.title}
                <span className="ms-1 text-xs opacity-60">({audit.evidenceCount}{audit.needsReview ? ` · ${audit.needsReview} ⚠` : ' ✓'})</span>
              </button>
            ))}
          </div>

          {current ? (
            <section className="card space-y-3">
              {detail.case.status === 'PUBLISHED' && (
                <p className="rounded-xl border border-amber-400/40 bg-amber-400/10 p-2 text-sm">
                  {ar ? '⚠️ القضية دي منشورة. أي تصحيح مربع أو صورة جديدة بيوصل للاعبين بعد ما تأكّد الحفظ فقط.'
                    : '⚠️ This case is live. A hotspot or image change reaches players only after you confirm the commit.'}
                </p>
              )}
              <div className="flex flex-wrap items-center justify-between gap-2">
                <h2 className="font-display text-2xl">{current.scene.position}. {ar ? current.scene.title_ar : current.scene.title}</h2>
                <span className="text-xs opacity-60">
                  {ar ? 'الإنجاز' : 'Completion'}: {current.audit.completion}% · {ar ? 'مناطق سليمة' : 'valid regions'}: {current.audit.validRegions}/{current.audit.evidenceCount}
                </span>
              </div>
              {!current.scene.image_path && (
                <p className="rounded-xl border border-danger/40 bg-danger/10 p-2 text-sm">
                  {ar ? 'المشهد مالوش صورة — ارفع صورة بديلة قبل أي مراجعة.' : 'This scene has no image — upload a replacement before reviewing.'}
                </p>
              )}
              <EvidenceAuditEditor
                key={`${current.scene.id}:${current.scene.image_path}`}
                caseId={detail.case.id}
                caseTitle={detail.case.title}
                caseTitleAr={detail.case.title_ar}
                scene={current.scene}
                evidence={currentEvidence}
                ar={ar}
                published={detail.case.status === 'PUBLISHED'}
                onCommitted={load}
              />
            </section>
          ) : <p className="card opacity-70">{ar ? 'المشهد ده مالوش أدلة.' : 'This scene has no evidence.'}</p>}

          {showLog && (
            <section className="card space-y-2">
              <h2 className="font-display text-xl">{ar ? 'سجل المراجعة (قراءة فقط)' : 'Audit history (read-only)'}</h2>
              <p className="text-xs opacity-60">{ar
                ? 'كل صف فيه هوية المسؤول والوقت والقضية والمشهد والدليل والإحداثيات القديمة والجديدة وحالة المراجعة.'
                : 'Every row records the administrator, timestamp, case, scene, evidence, old/new coordinates and review status.'}</p>
              <div className="max-h-80 overflow-auto">
                <table className="w-full min-w-[46rem] text-xs">
                  <thead className="sticky top-0 bg-ink-900 text-start">
                    <tr>
                      {[ar ? 'الوقت' : 'When', ar ? 'الدليل' : 'Evidence', ar ? 'قديم' : 'Old', ar ? 'جديد' : 'New', ar ? 'الحالة' : 'Status', ar ? 'ملاحظة' : 'Note'].map((h) => (
                        <th key={h} className="p-2 text-start font-medium opacity-60">{h}</th>
                      ))}
                    </tr>
                  </thead>
                  <tbody>
                    {log.map((row) => {
                      const item = detail.evidence.find((e) => e.id === row.evidence_id)
                      return (
                        <tr key={row.id} className="border-t border-parchment-200/10 align-top">
                          <td className="p-2 whitespace-nowrap" dir="ltr">{new Date(row.committed_at).toLocaleString()}</td>
                          <td className="p-2">{item ? (ar ? item.public_title_ar : item.public_title) : row.evidence_id.slice(0, 8)}</td>
                          <td className="p-2 font-mono" dir="ltr">{row.old_x},{row.old_y} {row.old_width}×{row.old_height}</td>
                          <td className="p-2 font-mono" dir="ltr">{row.new_x},{row.new_y} {row.new_width}×{row.new_height}</td>
                          <td className="p-2">{reviewLabel(row.review_status, ar)}</td>
                          <td className="p-2 opacity-70">{row.note || '—'}</td>
                        </tr>
                      )
                    })}
                    {!log.length && <tr><td className="p-3 opacity-60" colSpan={6}>{ar ? 'لسه مفيش مراجعات محفوظة.' : 'No saved reviews yet.'}</td></tr>}
                  </tbody>
                </table>
              </div>
            </section>
          )}
        </>
      )}
    </div>
  )
}
