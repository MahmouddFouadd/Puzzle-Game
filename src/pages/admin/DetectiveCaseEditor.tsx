import { useCallback, useEffect, useState, type FormEvent } from 'react'
import { Link, useParams } from 'react-router-dom'
import { getAdminCase, publishDetectiveCase } from '../../detective/api'
import { CaseImageField } from '../../detective/CaseImageField'
import { persistReference, retryPendingCleanups } from '../../detective/assets'
import { HotspotEditor, type EditorEvidence, type EditorScene } from '../../detective/HotspotEditor'
import { supabase } from '../../lib/supabase'

type Scene = EditorScene & { introduction: string | null; introduction_ar: string | null }
const EVIDENCE_COLS = 'id,scene_id,evidence_key,internal_title,public_title,public_title_ar,public_description,public_description_ar,admin_explanation_ar,x,y,width,height,classification,importance,zoom_image_path'

export default function DetectiveCaseEditor() {
  const { id } = useParams<{ id: string }>()
  const caseId = id ?? ''
  const [meta, setMeta] = useState<Awaited<ReturnType<typeof getAdminCase>> | null>(null)
  const [scenes, setScenes] = useState<Scene[]>([])
  const [evidence, setEvidence] = useState<EditorEvidence[]>([])
  const [active, setActive] = useState<string | null>(null)
  const [sceneTitle, setSceneTitle] = useState('')
  const [sceneTitleAr, setSceneTitleAr] = useState('')
  const [sceneImage, setSceneImage] = useState('')
  const [error, setError] = useState('')
  const versionId = meta?.versions[0]?.id

  const reload = useCallback(async () => {
    if (!id) return
    try {
      const data = await getAdminCase(id); setMeta(data)
      const v = data.versions[0]?.id; if (!v) return
      const s = await supabase.from('detective_scenes').select('id,position,title,title_ar,image_path,introduction,introduction_ar').eq('version_id', v).order('position')
      if (s.error) throw s.error
      const list = (s.data ?? []) as Scene[]
      const e = list.length ? await supabase.from('detective_evidence').select(EVIDENCE_COLS).in('scene_id', list.map((x) => x.id)) : { data: [], error: null }
      if (e.error) throw e.error
      setScenes(list); setEvidence((e.data ?? []) as EditorEvidence[])
      setActive((a) => (a && list.some((x) => x.id === a) ? a : list[0]?.id ?? null))
    } catch (e) { setError((e as Error).message) }
  }, [id])
  useEffect(() => { void reload() }, [reload])

  // Every image write goes through these persist callbacks, so the uploader updates the row first
  // and only then lets the previous object be removed.
  // Conditional writes: the update only lands if the column still holds the value this render saw,
  // so a concurrent remove/replace in another tab fails loudly instead of being overwritten (F-4).
  const persistCover = async (reference: string | null) => {
    await persistReference({ table: 'detective_cases', id: caseId, column: 'cover_image_path', expected: meta?.case.cover_image_path ?? null, next: reference })
    await reload()
  }
  const persistSceneImage = (sceneId: string, current: string | null) => async (reference: string | null) => {
    // image_path is NOT NULL; an empty string means "no image yet" and the publish validator refuses it.
    await persistReference({ table: 'detective_scenes', id: sceneId, column: 'image_path', expected: current, next: reference ?? '' })
    await reload()
  }

  // Failed post-persist cleanups are queued in the database; draining the queue here keeps stale
  // objects from accumulating without ever blocking an edit.
  const [pendingCleanups, setPendingCleanups] = useState(0)
  const drainCleanups = useCallback(async () => {
    try { setPendingCleanups((await retryPendingCleanups()).pending) } catch { /* never blocks the editor */ }
  }, [])
  useEffect(() => { void drainCleanups() }, [drainCleanups])

  const addScene = async (event: FormEvent) => {
    event.preventDefault(); if (!versionId || !sceneTitle.trim() || !sceneTitleAr.trim()) return
    if (!sceneImage.trim()) { setError('لازم ترفع صورة المشهد الأول. · Upload the scene image first.'); return }
    setError('')
    const result = await supabase.from('detective_scenes').insert({ version_id: versionId, position: scenes.length + 1, title: sceneTitle.trim(), title_ar: sceneTitleAr.trim(), image_path: sceneImage.trim() })
    if (result.error) setError(result.error.message); else { setSceneTitle(''); setSceneTitleAr(''); setSceneImage(''); await reload() }
  }
  const setStatus = async (status: string) => {
    if (!id || !versionId) return
    setError('')
    try {
      if (status === 'PUBLISHED') await publishDetectiveCase(id)
      else {
        const a = await supabase.from('detective_cases').update({ status: 'DRAFT', published_at: null }).eq('id', id)
        const b = await supabase.from('detective_case_versions').update({ status: 'DRAFT', published_at: null }).eq('id', versionId)
        if (a.error || b.error) throw new Error(a.error?.message ?? b.error?.message ?? 'Could not update status')
      }
      await reload()
    } catch (e) { setError((e as Error).message) }
  }
  const scene = scenes.find((s) => s.id === active) ?? null
  const published = meta?.case.status === 'PUBLISHED'

  return (
    <div className="space-y-5">
      <Link className="text-sm text-gold-400" to="/admin/detective">← Back to Detective Studio</Link>
      {meta && (
        <header className="flex flex-wrap items-end justify-between gap-3">
          <div><p className="text-xs uppercase tracking-widest text-gold-400">{meta.case.status} · v{meta.versions[0]?.version_number} · {evidence.length} clues</p>
            <h1 className="font-display text-3xl">{meta.case.title_ar}</h1><p className="opacity-70">{meta.case.title}</p></div>
          <div className="flex gap-2"><button className="btn-primary" onClick={() => void setStatus('PUBLISHED')}>{published ? 'Re-validate & publish' : 'Publish case'}</button>
            {published && <button className="btn-ghost" onClick={() => void setStatus('DRAFT')}>Unpublish (draft)</button>}</div>
        </header>
      )}
      {error && <p className="text-danger" role="alert">{error}</p>}

      <section className="card space-y-3">
        <h2 className="font-display text-2xl">🖼️ صورة الغلاف · Cover image</h2>
        <CaseImageField ar caseId={caseId} kind="cover" disabled={!meta} label="غلاف القضية · Case cover"
          hint="تظهر في كتالوج القضايا وفي صفحة القضية. · Shown in the catalog and on the case page."
          value={meta?.case.cover_image_path ?? null} onPersist={persistCover} />
        {pendingCleanups > 0 && (
          <p className="text-xs text-amber-300" role="status">
            {pendingCleanups} ملف قديم مستني التنظيف · {pendingCleanups} stale file(s) pending cleanup
            <button type="button" className="ms-2 underline" onClick={() => void drainCleanups()}>
              Retry · إعادة المحاولة
            </button>
          </p>
        )}
      </section>

      <section className="card space-y-4">
        <div className="flex flex-wrap items-center gap-2">
          <h2 className="me-2 font-display text-2xl">🗺️ محرر أماكن الأدلة</h2>
          {scenes.map((s) => (
            <button key={s.id} type="button" onClick={() => setActive(s.id)}
              className={`rounded-xl border px-3 py-1.5 text-sm ${s.id === active ? 'border-gold-400 bg-gold-400/15' : 'border-parchment-200/20'}`}>
              {s.position}. {s.title_ar} <span className="opacity-60">({evidence.filter((e) => e.scene_id === s.id).length})</span>
            </button>
          ))}
        </div>
        {scene ? (
          <div className="space-y-4">
            <CaseImageField ar caseId={caseId} kind="scene" compact
              label={`صورة المشهد ${scene.position} · Scene ${scene.position} image`}
              hint="استبدال الصورة بيحافظ على الأدلة ومربوطاتها لأنها محفوظة بنِسَب من الصورة. · Replacing keeps every clue: hotspots are stored as image percentages."
              value={scene.image_path} onPersist={persistSceneImage(scene.id, scene.image_path)} />
            <HotspotEditor key={scene.id} caseId={caseId} scene={scene} items={evidence.filter((e) => e.scene_id === scene.id)} published={published} onSaved={reload} />
          </div>
        ) : <p className="opacity-70">أضف مشهد بصورة الأول، وبعدين حدّد عليه الأدلة.</p>}
      </section>

      <form className="card space-y-3" onSubmit={(e) => void addScene(e)}>
        <h2 className="font-display text-2xl">➕ مشهد جديد · New scene</h2>
        <div className="grid gap-3 md:grid-cols-2">
          <input className="input" value={sceneTitle} onChange={(e) => setSceneTitle(e.target.value)} placeholder="Scene title (English)" required />
          <input className="input" dir="rtl" value={sceneTitleAr} onChange={(e) => setSceneTitleAr(e.target.value)} placeholder="عنوان المشهد" required />
        </div>
        <CaseImageField ar caseId={caseId} kind="scene" required label="صورة المشهد · Scene image"
          value={sceneImage || null} onPersist={async (reference) => { setSceneImage(reference ?? '') }} />
        <button className="btn-primary" disabled={!sceneImage.trim()}>Add scene</button>
      </form>
    </div>
  )
}
