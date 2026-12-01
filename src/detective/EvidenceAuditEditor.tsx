import { useEffect, useMemo, useRef, useState } from 'react'
import { supabase } from '../lib/supabase'
import { uploadCaseAsset, validateCaseAssetFile, deleteCaseAssetObject, assetErrorText } from './assets'
import { sceneImageUrl, auditErrorText, commitSceneAudit } from './auditApi'
import {
  buildChanges, buildCommitItems, clampView, commitProblems, filterEvidence,
  issue, isValidRect, neighbourId, normalizeRect, pointerToPercent, pushHistory, redoHistory,
  resetReviewsForImage, reviewLabel, reviewRequiresNote, REVIEW_STATUSES, sameRect, toAuditDrafts, undoHistory, validateRect,
  IDENTITY, type AuditDraft, type AuditEvidenceInput, type AuditIssue, type History,
  type ReviewStatus, type ViewTransform
} from './audit'
import { moveRect, resizeRect, type Handle, type Rect } from './hotspotGeometry'
import { analyzeOverlaps } from './overlapAnalysis'
import { OverlapRiskPanel } from './OverlapRiskPanel'

type Scene = { id: string; position: number; title: string; title_ar: string; image_path: string }
type Props = {
  caseId: string
  caseTitle: string
  caseTitleAr: string
  scene: Scene
  evidence: AuditEvidenceInput[]
  ar: boolean
  /** True when the case is live: structural edits belong to the case editor, not the audit screen. */
  published?: boolean
  onCommitted: () => Promise<void> | void
}
type Gesture =
  | { mode: 'move' | 'resize'; id: string; handle?: Handle; start: { x: number; y: number }; orig: Rect; snapshot: AuditDraft[] }
  | { mode: 'pan'; start: { x: number; y: number }; base: ViewTransform }
  | { mode: 'pinch'; dist: number; mid: { x: number; y: number }; base: ViewTransform }

const STATUS_TONE: Record<ReviewStatus | 'UNREVIEWED', string> = {
  CORRECT: 'border-teal-300 bg-teal-300/10',
  CORRECTED: 'border-gold-400 bg-gold-400/15',
  NOT_VISIBLE_IN_IMAGE: 'border-[#e5484d] border-dashed bg-[#e5484d]/10',
  IMAGE_REPLACEMENT_REQUIRED: 'border-[#a78bfa] border-dashed bg-[#a78bfa]/10',
  MANUAL_REVIEW_REQUIRED: 'border-amber-400 border-dashed bg-amber-400/10',
  UNREVIEWED: 'border-[#2dd4bf] bg-[#2dd4bf]/10'
}
const STATUS_CHIP: Record<ReviewStatus | 'UNREVIEWED', string> = {
  CORRECT: 'text-teal-300',
  CORRECTED: 'text-gold-300',
  NOT_VISIBLE_IN_IMAGE: 'text-[#ff8b8e]',
  IMAGE_REPLACEMENT_REQUIRED: 'text-[#c4b5fd]',
  MANUAL_REVIEW_REQUIRED: 'text-amber-300',
  UNREVIEWED: 'text-[#7dd3fc]'
}
const fmt = (v: number) => (Number.isInteger(v) ? String(v) : v.toFixed(2).replace(/0+$/, '').replace(/\.$/, ''))
/** Full-screen-friendly scene auditor: zoom, pan, drag, resize, review and commit. */
export function EvidenceAuditEditor({ caseId, caseTitle, caseTitleAr, scene, evidence, ar, published = false, onCommitted }: Props) {
  const [history, setHistory] = useState<History<AuditDraft[]>>(() => ({ past: [], present: toAuditDrafts(evidence, scene.image_path), future: [] }))
  const [selected, setSelected] = useState<string | null>(null)
  const [query, setQuery] = useState('')
  const [view, setView] = useState<ViewTransform>(IDENTITY)
  const [ratio, setRatio] = useState(16 / 9)
  const [imageFailed, setImageFailed] = useState(false)
  const [pending, setPending] = useState<{ url: string; path: string; width: number; height: number; name: string } | null>(null)
  const [uploading, setUploading] = useState<string | null>(null)
  const [imgMsg, setImgMsg] = useState<{ ok: boolean; text: string } | null>(null)
  const [commitOpen, setCommitOpen] = useState(false)
  const [batchId, setBatchId] = useState('')
  const [committing, setCommitting] = useState(false)
  const [commitError, setCommitError] = useState('')
  const [commitResult, setCommitResult] = useState<string>('')
  const [addOpen, setAddOpen] = useState(false)
  const [newTitleAr, setNewTitleAr] = useState('')
  const [newTitle, setNewTitle] = useState('')
  const [newDescriptionAr, setNewDescriptionAr] = useState('')
  const [newDescription, setNewDescription] = useState('')
  const [adding, setAdding] = useState(false)

  const frame = useRef<HTMLDivElement>(null)
  const fileInput = useRef<HTMLInputElement>(null)
  const pointers = useRef(new Map<number, { x: number; y: number }>())
  const gesture = useRef<Gesture | null>(null)

  useEffect(() => {
    setHistory({ past: [], present: toAuditDrafts(evidence, scene.image_path), future: [] })
    setSelected(null)
    setView(IDENTITY)
    setPending(null)
    setImgMsg(null)
    setImageFailed(false)
    setCommitOpen(false)
    setCommitResult('')
    setCommitError('')
  }, [evidence, scene.id, scene.image_path])

  const drafts = history.present
  const visible = useMemo(() => filterEvidence(drafts, query), [drafts, query])
  const visibleIds = useMemo(() => visible.map((d) => d.id), [visible])
  const shownImage = pending?.url ?? sceneImageUrl(scene.image_path)
  const original = useMemo(() => new Map(evidence.map((e) => [e.id, e])), [evidence])
  const selectedDraft = drafts.find((d) => d.id === selected) ?? null
  const changes = useMemo(() => buildChanges(evidence, drafts), [evidence, drafts])
  const problems = useMemo(
    () => commitProblems(evidence, drafts, pending?.url ?? null, scene.image_path),
    [evidence, drafts, pending, scene.image_path]
  )
  const unreviewed = useMemo(() => drafts.filter((d) => d.status === 'UNREVIEWED').length, [drafts])
  const overlapRisks = useMemo(() => analyzeOverlaps(drafts), [drafts])
  const overlapItems = useMemo(
    () => drafts.map((d) => ({ id: d.id, title: d.public_title, titleAr: d.public_title_ar })),
    [drafts]
  )

  const commit = (next: AuditDraft[], record = true) => {
    setHistory((h) => (record ? pushHistory(h, next) : { ...h, present: next }))
  }
  const patch = (id: string, p: Partial<AuditDraft>, record = true) => {
    commit(drafts.map((d) => (d.id === id ? { ...d, ...p } : d)), record)
  }

  const closeCommit = () => {
    if (committing) return
    const done = Boolean(commitResult)
    setCommitOpen(false)
    setCommitError('')
    setCommitResult('')
    setBatchId('')
    if (done) {
      // The parent reload replaces the evidence list; this only clears local staging.
      setHistory({ past: [], present: toAuditDrafts(evidence, scene.image_path), future: [] })
      setView(IDENTITY)
      setSelected(null)
      setPending(null)
      setImgMsg(null)
      void onCommitted()
    }
  }

  // ---------- pointer maths: every screen position is converted back to percentages ----------
  const frameRect = () => frame.current!.getBoundingClientRect()
  const point = (clientX: number, clientY: number) => pointerToPercent(clientX, clientY, frameRect(), view)

  const beginHotspot = (e: React.PointerEvent, d: AuditDraft, handle?: Handle) => {
    e.stopPropagation(); e.preventDefault()
    frame.current?.setPointerCapture(e.pointerId)
    setSelected(d.id)
    gesture.current = {
      mode: handle ? 'resize' : 'move', id: d.id, handle, start: point(e.clientX, e.clientY),
      orig: { x: d.x, y: d.y, width: d.width, height: d.height }, snapshot: drafts
    }
  }

  const onDown = (e: React.PointerEvent) => {
    if ((e.target as HTMLElement).dataset.hotspot) return
    const el = frame.current
    if (!el) return
    el.setPointerCapture(e.pointerId)
    pointers.current.set(e.pointerId, { x: e.clientX, y: e.clientY })
    const all = [...pointers.current.values()]
    if (all.length === 2) {
      gesture.current = {
        mode: 'pinch', dist: Math.hypot(all[0].x - all[1].x, all[0].y - all[1].y),
        mid: { x: (all[0].x + all[1].x) / 2, y: (all[0].y + all[1].y) / 2 }, base: view
      }
    } else if (all.length === 1) {
      gesture.current = view.scale > 1 ? { mode: 'pan', start: { x: e.clientX, y: e.clientY }, base: view } : null
      if (view.scale === 1) setSelected(null)
    }
  }

  const onMove = (e: React.PointerEvent) => {
    const g = gesture.current
    if (!g) return
    if (pointers.current.has(e.pointerId)) pointers.current.set(e.pointerId, { x: e.clientX, y: e.clientY })
    if (g.mode === 'pinch') {
      const all = [...pointers.current.values()]
      if (all.length < 2) return
      const dist = Math.hypot(all[0].x - all[1].x, all[0].y - all[1].y)
      const mid = { x: (all[0].x + all[1].x) / 2, y: (all[0].y + all[1].y) / 2 }
      const next = clampView({
        scale: g.base.scale * (dist / Math.max(1, g.dist)),
        offsetX: g.base.offsetX + (mid.x - g.mid.x),
        offsetY: g.base.offsetY + (mid.y - g.mid.y)
      }, { width: frameRect().width, height: frameRect().height })
      setView(next)
      return
    }
    if (g.mode === 'pan') {
      const rect = frameRect()
      setView(clampView({
        scale: g.base.scale,
        offsetX: g.base.offsetX + e.clientX - g.start.x,
        offsetY: g.base.offsetY + e.clientY - g.start.y
      }, { width: rect.width, height: rect.height }))
      return
    }
    const p = point(e.clientX, e.clientY)
    const next = g.mode === 'move'
      ? moveRect(g.orig, p.x - g.start.x, p.y - g.start.y)
      : resizeRect(g.orig, g.handle as Handle, p)
    const nextDrafts = drafts.map((d) => (d.id === g.id ? { ...d, ...normalizeRect(next) } : d))
    setHistory((h) => ({ ...h, present: nextDrafts }))
  }

  const onUp = (e: React.PointerEvent) => {
    const g = gesture.current
    pointers.current.delete(e.pointerId)
    if (g && (g.mode === 'move' || g.mode === 'resize')) {
      // Compare against the latest state inside the updater: a pointerup can arrive before the
      // last pointermove has been rendered, and the drag must still be undoable.
      setHistory((h) => {
        const before = g.snapshot.find((d) => d.id === g.id)
        const after = h.present.find((d) => d.id === g.id)
        if (!before || !after || sameRect(before, after)) return h
        return { past: [...h.past, g.snapshot].slice(-60), present: h.present, future: [] }
      })
    }
    if (pointers.current.size === 0) gesture.current = null
  }

  const onWheel = (e: React.WheelEvent) => {
    // Only take the wheel when zooming is what the user asked for; otherwise the page keeps
    // scrolling over a big scene image.
    if (!(e.ctrlKey || e.metaKey || view.scale > 1)) return
    e.preventDefault()
    const rect = frameRect()
    const factor = e.deltaY < 0 ? 1.15 : 1 / 1.15
    const pointer = { x: e.clientX - rect.left, y: e.clientY - rect.top }
    const center = { x: rect.width / 2, y: rect.height / 2 }
    const nextScale = Math.min(6, Math.max(1, view.scale * factor))
    const applied = nextScale / view.scale
    setView(clampView({
      scale: nextScale,
      offsetX: (view.offsetX + center.x - pointer.x) * applied - center.x + pointer.x,
      offsetY: (view.offsetY + center.y - pointer.y) * applied - center.y + pointer.y
    }, { width: rect.width, height: rect.height }))
  }

  const zoom = (factor: number) => {
    const rect = frame?.current?.getBoundingClientRect()
    setView(clampView({
      scale: view.scale * factor,
      offsetX: view.scale * factor <= 1 ? 0 : view.offsetX,
      offsetY: view.scale * factor <= 1 ? 0 : view.offsetY
    }, { width: rect?.width ?? 1, height: rect?.height ?? 1 }))
  }

  const nudge = (e: React.KeyboardEvent) => {
    if ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === 'z') {
      e.preventDefault()
      setHistory((h) => (e.shiftKey ? redoHistory(h) : undoHistory(h)))
      return
    }
    if (!selectedDraft) return
    const step = e.shiftKey ? 2 : 0.5
    const delta: Record<string, [number, number]> = {
      ArrowLeft: [-step, 0], ArrowRight: [step, 0], ArrowUp: [0, -step], ArrowDown: [0, step]
    }
    const d = delta[e.key]
    if (!d) return
    e.preventDefault()
    patch(selectedDraft.id, normalizeRect(moveRect(selectedDraft, d[0], d[1])))
  }

  const resetScene = () => {
    if (!window.confirm(ar ? 'ترجّع كل المربعات والحالات لآخر حفظ؟' : 'Reset every hotspot and review state to the last saved version?')) return
    setHistory({ past: [], present: toAuditDrafts(evidence, scene.image_path), future: [] })
    setSelected(null)
    setView(IDENTITY)
    if (pending) void discardReplacement()
  }

  // ---------- image replacement: upload now, persist only on commit ----------
  const readSize = (file: File) => new Promise<{ width: number; height: number }>((resolve, reject) => {
    const url = URL.createObjectURL(file)
    const img = new Image()
    img.onload = () => { URL.revokeObjectURL(url); resolve({ width: img.naturalWidth, height: img.naturalHeight }) }
    img.onerror = () => { URL.revokeObjectURL(url); reject(new Error('image_unreadable')) }
    img.src = url
  })

  const pickImage = async (file: File | null) => {
    if (!file) return
    setImgMsg(null)
    try {
      validateCaseAssetFile(file)
      const size = await readSize(file)
      if (size.width < 640 || size.height < 360) throw new Error(`image_too_small:${size.width}x${size.height}`)
      if (size.width > 8000 || size.height > 8000) throw new Error('image_too_large_pixels')
      const aspect = size.width / size.height
      if (aspect > 3.2 || aspect < 0.3125) throw new Error('image_aspect_extreme')
      setUploading(ar ? 'بنرفع الصورة…' : 'Uploading the image…')
      const asset = await uploadCaseAsset({ caseId, kind: 'scene', file })
      setPending({ url: asset.url, path: asset.path, width: size.width, height: size.height, name: file.name })
      // The new picture has not been looked at yet, so every earlier decision is void.
      setHistory((h) => ({ past: [], present: resetReviewsForImage(h.present), future: [] }))
      setUploading(null)
      setImgMsg({ ok: true, text: ar ? 'الصورة جاهزة للمعاينة. اتلغت كل نتائج المراجعة القديمة — راجع كل دليل على الصورة الجديدة. مش هيتحفظ غير بعد التأكيد.' : 'Preview ready. Every earlier review decision was cleared — re-verify every evidence item on the new image. Nothing is saved until you commit.' })
    } catch (e) {
      setUploading(null)
      const message = e instanceof Error ? e.message : ''
      const text = message.startsWith('image_too_small')
        ? (ar ? 'الصورة صغيرة جدًا. الحد الأدنى 640×360.' : 'The image is too small. Minimum 640×360.')
        : message === 'image_too_large_pixels'
          ? (ar ? 'الصورة أكبر من 8000 بكسل في أي اتجاه.' : 'The image exceeds 8000 pixels on a side.')
          : message === 'image_aspect_extreme'
            ? (ar ? 'أبعاد الصورة غير مناسبة للمشهد (الحد الأقصى 3.2:1).' : 'The aspect ratio is unsuitable for a scene (max 3.2:1).')
            : assetErrorText(e, ar)
      setImgMsg({ ok: false, text })
    }
  }

  const discardReplacement = async () => {
    if (!pending) return
    setImgMsg(null)
    try { await deleteCaseAssetObject({ caseId, reference: pending.url }) } catch { /* orphan is harmless */ }
    setPending(null)
    if (fileInput.current) fileInput.current.value = ''
  }

  const addEvidence = async () => {
    if (!newTitleAr.trim() && !newTitle.trim()) { setImgMsg({ ok: false, text: ar ? 'اكتب اسم الدليل.' : 'Give the evidence a name.' }); return }
    setAdding(true)
    const title = newTitle.trim() || newTitleAr.trim()
    const result = await supabase.from('detective_evidence').insert({
      scene_id: scene.id,
      evidence_key: `audit_${Date.now().toString(36)}`,
      internal_title: title,
      public_title: title,
      public_title_ar: newTitleAr.trim() || title,
      public_description: newDescription.trim() || newDescriptionAr.trim() || null,
      public_description_ar: newDescriptionAr.trim() || null,
      classification: 'OBSERVATION',
      importance: 3,
      x: 45, y: 45, width: 10, height: 10
    }).select('id').single()
    setAdding(false)
    if (result.error) { setImgMsg({ ok: false, text: result.error.message }); return }
    setAddOpen(false); setNewTitle(''); setNewTitleAr(''); setNewDescription(''); setNewDescriptionAr('')
    await onCommitted()
    setSelected(result.data.id)
    setImgMsg({ ok: true, text: ar ? 'اتضاف دليل جديد. حدّد مكانه على الصورة.' : 'Evidence added. Place its hotspot on the image.' })
  }

  const removeEvidence = async (d: AuditDraft) => {
    if (!window.confirm(ar ? `تحذف «${d.public_title_ar || d.public_title}» نهائيًا؟` : `Delete “${d.public_title_ar || d.public_title}” permanently?`)) return
    const r = await supabase.from('detective_evidence').delete().eq('id', d.id)
    if (r.error) {
      setImgMsg({
        ok: false,
        text: /foreign key/i.test(r.error.message)
          ? (ar ? 'الدليل مستخدم في أسئلة أو روابط. شيله منها الأول.' : 'This evidence is used by questions or links. Remove those first.')
          : r.error.message
      })
      return
    }
    setSelected(null)
    await onCommitted()
  }

  const openCommit = () => {
    setCommitError(''); setCommitResult('')
    setBatchId(crypto.randomUUID())
    setCommitOpen(true)
  }

  const doCommit = async () => {
    if (committing || problems.length) return
    if (!batchId) return
    setCommitting(true); setCommitError(''); setCommitResult('')
    try {
      const result = await commitSceneAudit({
        caseId, sceneId: scene.id, batchId,
        imagePath: pending ? pending.url : null,
        items: buildCommitItems(evidence, drafts, scene.image_path)
      })
      if (result.duplicate) {
        setCommitResult(ar ? 'التغييرات دي كانت اتحفظت قبل كده — مفيش حاجة اتكررت.' : 'These changes were already committed — nothing was duplicated.')
      } else {
        const updated = result.updated ?? 0
        setCommitResult(ar
          ? `اتحفظ ✓ — ${result.items ?? 0} دليل اتراجع، ${updated} مربع اتصحح${result.image_changed ? '، والصورة اتغيرت' : ''}. رقم الدفعة ${result.batch_id.slice(0, 8)}.`
          : `Saved ✓ — ${result.items ?? 0} evidence items reviewed, ${updated} hotspots updated${result.image_changed ? ', image replaced' : ''}. Batch ${result.batch_id.slice(0, 8)}.`)
        if (result.image_changed && scene.image_path) {
          try { await deleteCaseAssetObject({ caseId, reference: scene.image_path }) } catch { /* keep the old object if it is still in use */ }
        }
        setPending(null)
        await onCommitted()
      }
    } catch (e) {
      setCommitError(auditErrorText(e, ar))
    } finally {
      setCommitting(false)
    }
  }

  const goTo = (delta: 1 | -1) => {
    const next = neighbourId(visibleIds, selected, delta)
    if (next) setSelected(next)
  }

  const selectedIssues = selectedDraft ? issuesOf(selectedDraft) : []
  const dirty = changes.length > 0 || Boolean(pending)

  return (
    <div className="space-y-3">
      <div className="flex flex-wrap items-center gap-2 text-sm">
        <span className="rounded-xl border border-parchment-200/20 px-2 py-1 text-xs opacity-80">
          {ar ? 'اسحب المربع لتحريكه · اسحب الركن لتغيير الحجم · عجلة الماوس للتقريب' : 'Drag a box to move · drag a corner to resize · wheel to zoom'}
        </span>
        <button type="button" className="btn-ghost min-h-0 px-2 py-1 text-sm" onClick={() => zoom(1.4)} aria-label={ar ? 'تكبير' : 'Zoom in'}>＋</button>
        <button type="button" className="btn-ghost min-h-0 px-2 py-1 text-sm" onClick={() => zoom(1 / 1.4)} aria-label={ar ? 'تصغير' : 'Zoom out'}>－</button>
        <button type="button" className="btn-ghost min-h-0 px-2 py-1 text-sm" onClick={() => setView(IDENTITY)}>{ar ? 'ضبط العرض' : 'Fit'}</button>
        <span className="font-mono text-xs opacity-60" dir="ltr">×{view.scale.toFixed(1)}</span>
        <span className="mx-1 h-5 w-px bg-parchment-200/20" aria-hidden="true" />
        <button type="button" className="btn-ghost min-h-0 px-2 py-1 text-sm" disabled={!history.past.length} onClick={() => setHistory(undoHistory)} aria-label={ar ? 'تراجع' : 'Undo'}>↶ {ar ? 'تراجع' : 'Undo'}</button>
        <button type="button" className="btn-ghost min-h-0 px-2 py-1 text-sm" disabled={!history.future.length} onClick={() => setHistory(redoHistory)} aria-label={ar ? 'إعادة' : 'Redo'}>↷ {ar ? 'إعادة' : 'Redo'}</button>
        <button type="button" className="btn-ghost min-h-0 px-2 py-1 text-sm" onClick={resetScene} disabled={!dirty}>{ar ? 'رجوع للأصل' : 'Reset'}</button>
      </div>

      {pending && (
        <div className="rounded-xl border border-[#a78bfa]/50 bg-[#a78bfa]/10 p-2 text-sm" role="status">
          <p className="font-medium">{ar ? 'صورة بديلة جاهزة (لسه ما اتحفظتش)' : 'Replacement image staged (not saved yet)'}</p>
          <p className="mt-1 text-xs opacity-80">{ar
            ? 'كل المربعات محتاجة إعادة مراجعة على الصورة الجديدة. الصورة القديمة محفوظة لحد ما تأكّد الحفظ.'
            : 'Every hotspot must be re-verified against the new image. The old image stays until you confirm the commit.'}</p>
          <button type="button" className="btn-ghost mt-2 min-h-0 px-2 py-1 text-xs" onClick={() => void discardReplacement()}>{ar ? 'إلغاء الصورة البديلة' : 'Discard replacement'}</button>
        </div>
      )}

      <div className="grid gap-4 lg:grid-cols-[minmax(0,1fr)_380px]">
        <div className="space-y-2">
          <div
            ref={frame} tabIndex={0} role="application" onKeyDown={nudge}
            aria-label={ar ? `مراجعة أدلة المشهد ${scene.position}: ${scene.title_ar}` : `Evidence audit for scene ${scene.position}: ${scene.title}`}
            className="relative w-full touch-none select-none overflow-hidden rounded-2xl border border-parchment-200/20 bg-black outline-none focus-visible:ring-2 focus-visible:ring-gold-400"
            style={{ aspectRatio: String(ratio), cursor: view.scale > 1 ? 'grab' : 'default' }}
            onWheel={onWheel} onPointerDown={onDown} onPointerMove={onMove} onPointerUp={onUp} onPointerCancel={onUp}>
            <div className="absolute inset-0 origin-center will-change-transform"
              style={{ transform: `translate(${view.offsetX}px, ${view.offsetY}px) scale(${view.scale})` }}>
              {shownImage && !imageFailed
                ? <img src={shownImage} alt={scene.title} draggable={false} className="pointer-events-none absolute inset-0 h-full w-full object-fill"
                    onLoad={(e) => { const im = e.currentTarget; if (im.naturalWidth && im.naturalHeight) setRatio(im.naturalWidth / im.naturalHeight) }}
                    onError={() => setImageFailed(true)} />
                : <div className="grid h-full place-items-center px-4 text-center text-sm text-[#9fb0c4]">
                    {ar ? 'الصورة مش بتحمّل — ارفع صورة بديلة من اللوحة الجانبية.' : 'The image failed to load — upload a replacement from the side panel.'}
                  </div>}
              {drafts.map((d) => {
                const on = d.id === selected
                const invalid = !isValidRect(d)
                const handler = (handle?: Handle) => (e: React.PointerEvent) => beginHotspot(e, d, handle)
                return (
                  <div key={d.id} data-hotspot="1" role="button" tabIndex={0}
                    aria-label={`${d.public_title_ar || d.public_title} — ${reviewLabel(d.status, ar)}`}
                    onPointerDown={handler()}
                    onKeyDown={(e) => { if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); setSelected(d.id) } }}
                    className={`absolute cursor-move rounded-md border-2 ${invalid ? 'border-[#e5484d]' : STATUS_TONE[d.status]} ${on ? 'ring-2 ring-gold-400 ring-offset-1 ring-offset-black' : ''}`}
                    style={{ left: `${d.x}%`, top: `${d.y}%`, width: `${d.width}%`, height: `${d.height}%` }}>
                    <span className="pointer-events-none absolute -top-5 start-0 max-w-[15rem] truncate rounded bg-black/80 px-1 text-[11px] text-white">
                      {d.public_title_ar || d.public_title || '—'}
                    </span>
                    {on && (['nw', 'ne', 'sw', 'se'] as Handle[]).map((h) => (
                      <span key={h} onPointerDown={handler(h)} aria-hidden="true"
                        className={`absolute h-5 w-5 rounded-full border-2 border-white bg-gold-500 sm:h-4 sm:w-4 ${h[0] === 'n' ? '-top-2.5' : '-bottom-2.5'} ${h[1] === 'w' ? '-left-2.5' : '-right-2.5'} ${h === 'nw' || h === 'se' ? 'cursor-nwse-resize' : 'cursor-nesw-resize'}`} />
                    ))}
                  </div>
                )
              })}
            </div>
          </div>
          <div className="flex flex-wrap items-center gap-2 text-xs">
            <span className="opacity-60">{ar ? 'الإحداثيات محفوظة كنِسَب من الصورة (0–100%) — مش بكسل الشاشة.' : 'Coordinates are stored as image percentages (0–100%), never screen pixels.'}</span>
            {!published && (
              <button type="button" className="btn-ghost min-h-0 px-2 py-1 text-xs" onClick={() => setAddOpen((v) => !v)}>{ar ? '＋ إضافة دليل' : '＋ Add evidence'}</button>
            )}
            <button type="button" className="btn-ghost min-h-0 px-2 py-1 text-xs" onClick={() => fileInput.current?.click()} disabled={Boolean(uploading)}>{ar ? '🖼️ استبدال صورة المشهد' : '🖼️ Replace scene image'}</button>
            <input ref={fileInput} type="file" accept="image/png,image/jpeg,image/webp" className="sr-only"
              aria-label={ar ? 'اختيار صورة مشهد بديلة' : 'Choose a replacement scene image'}
              onChange={(e) => { const f = e.target.files?.[0] ?? null; e.target.value = ''; void pickImage(f) }} />
            {uploading && <span role="status" className="opacity-70">{uploading}</span>}
            {published && (
              <span className="opacity-70">
                {ar ? 'القضية منشورة: إضافة أو حذف الأدلة من محرر القضية، والمراجعة بس من هنا.' : 'This case is live: add or remove evidence in the case editor; review decisions only here.'}
              </span>
            )}
          </div>
          {imgMsg && <p role={imgMsg.ok ? 'status' : 'alert'} className={`text-sm ${imgMsg.ok ? 'text-teal-300' : 'text-danger'}`}>{imgMsg.text}</p>}

          {addOpen && (
            <form className="card space-y-2" onSubmit={(e) => { e.preventDefault(); void addEvidence() }}>
              <p className="text-sm font-medium">{ar ? 'دليل جديد على المشهد' : 'New evidence on this scene'}</p>
              <div className="grid gap-2 sm:grid-cols-2">
                <input className="input" dir="rtl" value={newTitleAr} onChange={(e) => setNewTitleAr(e.target.value)} placeholder="اسم الدليل (عربي)" maxLength={160} />
                <input className="input" value={newTitle} onChange={(e) => setNewTitle(e.target.value)} placeholder="Evidence title (English)" maxLength={160} />
                <textarea className="input min-h-16" dir="rtl" value={newDescriptionAr} onChange={(e) => setNewDescriptionAr(e.target.value)} placeholder="الوصف اللي اللاعب هيقرأه (عربي)" />
                <textarea className="input min-h-16" value={newDescription} onChange={(e) => setNewDescription(e.target.value)} placeholder="Player description (English)" />
              </div>
              <div className="flex gap-2">
                <button className="btn-primary min-h-0 px-3 py-1.5 text-sm" disabled={adding}>{adding ? '…' : (ar ? 'إضافة' : 'Add')}</button>
                <button type="button" className="btn-ghost min-h-0 px-3 py-1.5 text-sm" onClick={() => setAddOpen(false)}>{ar ? 'إلغاء' : 'Cancel'}</button>
              </div>
            </form>
          )}
        </div>

        <aside className="space-y-3">
          <div className="card space-y-2">
            <div className="flex items-center justify-between">
              <h3 className="font-display text-lg">{ar ? 'أدلة المشهد' : 'Scene evidence'} ({drafts.length})</h3>
              <span className="text-xs opacity-60">{ar ? 'محتاجة مراجعة' : 'Needs review'}: {unreviewed}</span>
            </div>
            <label className="block text-sm">
              <span className="sr-only">{ar ? 'بحث في الأدلة' : 'Search evidence'}</span>
              <input className="input" value={query} onChange={(e) => setQuery(e.target.value)}
                placeholder={ar ? 'ابحث في أدلة المشهد…' : 'Search this scene’s evidence…'} />
            </label>
            <ul className="max-h-64 space-y-1 overflow-auto text-sm">
              {visible.map((d) => (
                <li key={d.id}>
                  <button type="button" onClick={() => setSelected(d.id)}
                    className={`w-full rounded-lg px-2 py-1.5 text-start ${d.id === selected ? 'bg-gold-500/20' : 'hover:bg-white/5'}`}>
                    <span className="flex items-center justify-between gap-2">
                      <span className="truncate">{d.public_title_ar || d.public_title || d.evidence_key}</span>
                      <span className={`shrink-0 text-[11px] ${STATUS_CHIP[d.status]}`}>{reviewLabel(d.status, ar)}</span>
                    </span>
                    <span className="block truncate text-xs opacity-60" dir="ltr">
                      x {fmt(d.x)} · y {fmt(d.y)} · {fmt(d.width)}×{fmt(d.height)}%
                    </span>
                    <span className="block truncate text-xs opacity-70" dir={ar ? 'rtl' : 'ltr'}>
                      {(ar ? d.public_description_ar || d.public_description : d.public_description || d.public_description_ar) || (ar ? 'مفيش وصف' : 'No description')}
                    </span>
                  </button>
                </li>
              ))}
              {!drafts.length && <li className="opacity-60">{ar ? 'المشهد مالوش أدلة.' : 'This scene has no evidence.'}</li>}
              {drafts.length > 0 && !visible.length && <li className="opacity-60">{ar ? 'مفيش دليل مطابق للبحث.' : 'No evidence matches this search.'}</li>}
            </ul>
          </div>

          <OverlapRiskPanel risks={overlapRisks} items={overlapItems} selected={selected} ar={ar} onSelect={setSelected} />

          {selectedDraft ? (
            <div className="card space-y-2">
              <div className="flex items-start justify-between gap-2">
                <div>
                  <h3 className="font-display text-xl">{selectedDraft.public_title_ar || selectedDraft.public_title}</h3>
                  <p className="text-sm opacity-70">{selectedDraft.public_title}</p>
                  <p className="mt-0.5 truncate font-mono text-[10px] opacity-45" dir="ltr">{selectedDraft.evidence_key} · {selectedDraft.id}</p>
                </div>
                <div className="flex shrink-0 gap-1">
                  <button type="button" className="btn-ghost min-h-0 px-2 py-1 text-xs" onClick={() => goTo(-1)}
                    disabled={visibleIds.indexOf(selectedDraft.id) <= 0}
                    aria-label={ar ? 'الدليل السابق' : 'Previous evidence'}>{ar ? '→ السابق' : '← Prev'}</button>
                  <button type="button" className="btn-ghost min-h-0 px-2 py-1 text-xs" onClick={() => goTo(1)}
                    disabled={visibleIds.indexOf(selectedDraft.id) >= visibleIds.length - 1}
                    aria-label={ar ? 'الدليل التالي' : 'Next evidence'}>{ar ? 'التالي ←' : 'Next →'}</button>
                </div>
              </div>
              <div className="rounded-xl bg-black/30 p-2 text-xs">
                <p className="font-mono" dir="ltr">x {fmt(selectedDraft.x)}% · y {fmt(selectedDraft.y)}% · w {fmt(selectedDraft.width)}% · h {fmt(selectedDraft.height)}%</p>
                {original.get(selectedDraft.id) && (
                  <p className="mt-1 font-mono opacity-60" dir="ltr">
                    {ar ? 'الأصل' : 'original'}: {fmt(original.get(selectedDraft.id)!.x)}, {fmt(original.get(selectedDraft.id)!.y)}, {fmt(original.get(selectedDraft.id)!.width)}×{fmt(original.get(selectedDraft.id)!.height)}%
                  </p>
                )}
              </div>
              <p className="text-sm" dir={ar ? 'rtl' : 'ltr'}>{ar ? selectedDraft.public_description_ar || selectedDraft.public_description : selectedDraft.public_description || selectedDraft.public_description_ar}{(selectedDraft.public_description_ar || selectedDraft.public_description) ? '' : (ar ? 'مفيش وصف — مينفعش نتحقق من الصورة.' : 'No description — the image cannot be verified.')}</p>
              {selectedIssues.length > 0 && (
                <ul className="space-y-1 text-xs text-amber-200">
                  {selectedIssues.map((i) => <li key={i.code}>⚠️ {ar ? i.ar : i.en}</li>)}
                </ul>
              )}
              <div className="space-y-1">
                <p className="text-sm font-medium">{ar ? 'نتيجة المراجعة' : 'Review result'}</p>
                <div className="grid gap-1">
                  {REVIEW_STATUSES.map((s) => (
                    <button key={s} type="button" onClick={() => patch(selectedDraft.id, { status: s })}
                      aria-pressed={selectedDraft.status === s}
                      className={`rounded-lg border px-2 py-1 text-start text-xs ${selectedDraft.status === s ? 'border-gold-400 bg-gold-400/15' : 'border-parchment-200/20 hover:bg-white/5'}`}>
                      {reviewLabel(s, ar)}
                    </button>
                  ))}
                  {selectedDraft.status !== 'UNREVIEWED' && (
                    <button type="button" className="rounded-lg border border-parchment-200/20 px-2 py-1 text-start text-xs opacity-70" onClick={() => patch(selectedDraft.id, { status: 'UNREVIEWED' })}>
                      {ar ? 'إرجاع لغير مراجع' : 'Back to unreviewed'}
                    </button>
                  )}
                </div>
              </div>
              <label className="block text-sm">
                {ar ? 'ملاحظة المراجع' : 'Reviewer note'}{selectedDraft.status !== 'UNREVIEWED' && reviewRequiresNote(selectedDraft.status) ? ' *' : ''}
                <textarea className="input mt-1 min-h-16" dir={ar ? 'rtl' : 'ltr'} value={selectedDraft.note} maxLength={4000}
                  onChange={(e) => patch(selectedDraft.id, { note: e.target.value })} />
              </label>
              <div className="flex gap-2">
                <button type="button" className="btn-primary min-h-0 flex-1 px-3 py-1.5 text-sm" disabled={!dirty} onClick={openCommit}>{ar ? 'مراجعة وحفظ' : 'Review & commit'}</button>
                {!published && (
                  <button type="button" className="btn-ghost min-h-0 px-3 py-1.5 text-sm" onClick={() => void removeEvidence(selectedDraft)}>{ar ? 'حذف' : 'Delete'}</button>
                )}
              </div>
            </div>
          ) : (
            <div className="card text-sm opacity-70">{ar ? 'اختار دليل من الصورة أو القائمة عشان تراجعه.' : 'Select evidence from the image or the list to review it.'}</div>
          )}

          <div className="card flex items-center justify-between gap-2 text-sm">
            <span>{dirty ? (ar ? `${changes.length} تغيير غير محفوظ` : `${changes.length} unsaved changes`) : (ar ? 'كل حاجة محفوظة' : 'Everything saved')}</span>
            <button type="button" className="btn-primary min-h-0 px-3 py-1.5 text-sm" disabled={!dirty} onClick={openCommit}>{ar ? 'حفظ المراجعة' : 'Commit review'}</button>
          </div>
        </aside>
      </div>

      {commitOpen && (
        <div className="fixed inset-0 z-50 overflow-auto bg-black/75 p-3 sm:p-6" role="dialog" aria-modal="true" aria-label={ar ? 'تأكيد حفظ المراجعة' : 'Confirm the review commit'}>
          <div className="mx-auto max-w-3xl space-y-3 rounded-2xl border border-parchment-200/20 bg-ink-900 p-4">
            <header>
              <p className="text-xs uppercase tracking-widest text-gold-400">{caseTitle} · {caseTitleAr}</p>
              <h2 className="font-display text-2xl">{ar ? 'تأكيد المراجعة' : 'Confirm the review'} — {scene.position}. {ar ? scene.title_ar : scene.title}</h2>
            </header>

            {pending && (
              <div className="grid grid-cols-2 gap-2 text-xs">
                <figure>
                  <img src={sceneImageUrl(scene.image_path)} alt={ar ? 'الصورة القديمة' : 'Old image'} className="h-32 w-full rounded-lg object-contain bg-black/50" />
                  <figcaption className="mt-1 opacity-70">{ar ? 'الصورة الحالية' : 'Current image'}</figcaption>
                </figure>
                <figure>
                  <img src={pending.url} alt={ar ? 'الصورة الجديدة' : 'New image'} className="h-32 w-full rounded-lg object-contain bg-black/50" />
                  <figcaption className="mt-1 opacity-70">{ar ? 'الصورة البديلة' : 'Replacement image'} · {pending.width}×{pending.height}</figcaption>
                </figure>
              </div>
            )}

            <div className="max-h-64 overflow-auto rounded-xl border border-parchment-200/15">
              <table className="w-full text-start text-xs">
                <thead className="sticky top-0 bg-ink-900">
                  <tr className="text-start">
                    <th className="p-2 text-start">{ar ? 'الدليل' : 'Evidence'}</th>
                    <th className="p-2 text-start">{ar ? 'قديم → جديد' : 'Old → new'}</th>
                    <th className="p-2 text-start">{ar ? 'الحالة' : 'Status'}</th>
                  </tr>
                </thead>
                <tbody>
                  {changes.map((c) => (
                    <tr key={c.evidenceId} className="border-t border-parchment-200/10 align-top">
                      <td className="p-2">
                        <p className="font-medium">{c.titleAr}</p>
                        <p className="opacity-70">{c.title}</p>
                        <p className="mt-0.5 opacity-60" dir={ar ? 'rtl' : 'ltr'}>{(ar ? c.descriptionAr || c.description : c.description || c.descriptionAr) || '—'}</p>
                      </td>
                      <td className="p-2 font-mono" dir="ltr">
                        <span className="opacity-60">{fmt(c.oldRect.x)},{fmt(c.oldRect.y)} {fmt(c.oldRect.width)}×{fmt(c.oldRect.height)}</span>
                        <span className="mx-1">→</span>
                        <span>{fmt(c.newRect.x)},{fmt(c.newRect.y)} {fmt(c.newRect.width)}×{fmt(c.newRect.height)}</span>
                      </td>
                      <td className="p-2">{reviewLabel(c.status, ar)}{c.note ? <span className="mt-1 block opacity-60">{c.note}</span> : null}</td>
                    </tr>
                  ))}
                  {!changes.length && <tr><td className="p-2 opacity-70" colSpan={3}>{ar ? 'مفيش تغييرات.' : 'No changes.'}</td></tr>}
                </tbody>
              </table>
            </div>

            {(problems.length > 0 || unreviewed > 0 || pending || changes.length === 0) && (
              <div className="space-y-1 rounded-xl border border-amber-400/40 bg-amber-400/10 p-2 text-sm">
                {changes.length === 0 && <p>{ar ? '⚠️ راجع دليل واحد على الأقل قبل الحفظ.' : '⚠️ Review at least one evidence item before committing.'}</p>}
                {unreviewed > 0 && <p>{ar ? `⚠️ ${unreviewed} دليل لسه ما اتراجعش.` : `⚠️ ${unreviewed} evidence item(s) still unreviewed.`}</p>}
                {pending && <p>{ar ? '⚠️ الصورة اتغيرت: لازم تراجع كل المربعات من جديد.' : '⚠️ The image changed: re-verify every hotspot.'}</p>}
                {problems.slice(0, 8).map((p, i) => <p key={`${p.evidenceId ?? 'x'}-${i}`} className="text-danger">{ar ? p.ar : p.en}</p>)}
                {problems.length > 8 && <p className="opacity-70">{ar ? `و${problems.length - 8} مشكلة كمان.` : `and ${problems.length - 8} more.`}</p>}
              </div>
            )}

            {commitError && <p role="alert" className="text-danger">{commitError}</p>}
            {commitResult && <p role="status" className="text-teal-300">{commitResult}</p>}

            <div className="flex flex-wrap justify-end gap-2">
              <button type="button" className="btn-ghost" onClick={closeCommit} disabled={committing}>{commitResult ? (ar ? 'تم' : 'Done') : (ar ? 'إلغاء' : 'Cancel')}</button>
              <button type="button" className="btn-primary" disabled={committing || problems.length > 0 || changes.length === 0 || Boolean(commitResult)} onClick={() => void doCommit()}>
                {committing ? (ar ? 'بنحفظ…' : 'Committing…') : (ar ? 'تأكيد وحفظ' : 'Commit changes')}
              </button>
            </div>
            <p className="text-[11px] opacity-50">{ar
              ? 'هيتسجل: هوية المسؤول، الوقت، القضية، المشهد، الدليل، الإحداثيات القديمة والجديدة، ومسار الصورة.'
              : 'Recorded: administrator, timestamp, case, scene, evidence, old/new coordinates and image path.'}</p>
          </div>
        </div>
      )}
    </div>
  )

  function issuesOf(d: AuditDraft): AuditIssue[] {
    const out: AuditIssue[] = validateRect(d).map(issue)
    if (!d.public_description?.trim() && !d.public_description_ar?.trim()) out.push(issue('missing_description'))
    return out
  }
}

export default EvidenceAuditEditor
