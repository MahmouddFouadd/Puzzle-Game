import { useEffect, useMemo, useState, type ReactNode } from 'react'
import { supabase } from '../../lib/supabase'
import { useI18n, type Key } from '../../lib/i18n'
import type { Policy } from '../../stories/settings'
import {
  LIMIT_RANGES, RECOMMENDED, RULE_GROUPS, SELECT_COLUMNS, changedKeys, parseIntInput, patchFor, platformProblems,
  type FieldKind, type PlatformKey, type PlatformValues
} from './platformSettings'

const POLICIES: Array<{ value: Policy; label: Key }> = [
  { value: 'MINUS', label: 'policyMinus' }, { value: 'RETRY', label: 'policyRetry' }, { value: 'SKIP', label: 'policySkip' }
]

export default function PlatformSettings() {
  const { t } = useI18n()
  const [saved, setSaved] = useState<PlatformValues | null>(null)
  const [draft, setDraft] = useState<PlatformValues | null>(null)
  const [error, setError] = useState('')
  const [notice, setNotice] = useState('')
  const [saving, setSaving] = useState(false)
  const [confirming, setConfirming] = useState(false)

  useEffect(() => {
    supabase.from('platform_settings').select(SELECT_COLUMNS).single().then(({ data, error: err }) => {
      if (err || !data) { setError(t('loadFailed')); return }
      const row = { ...RECOMMENDED, ...(data as unknown as Partial<PlatformValues>) }
      setSaved(row); setDraft(row)
    })
  }, [t])

  const problems = useMemo(() => new Set<PlatformKey>(draft ? platformProblems(draft) : []), [draft])
  const changes = useMemo(() => (saved && draft ? changedKeys(saved, draft) : []), [saved, draft])
  const dirty = changes.length > 0

  // Warn before leaving the page with unsaved edits.
  useEffect(() => {
    if (!dirty) return
    const warn = (e: BeforeUnloadEvent) => { e.preventDefault(); e.returnValue = '' }
    window.addEventListener('beforeunload', warn)
    return () => window.removeEventListener('beforeunload', warn)
  }, [dirty])

  if (!draft || !saved) {
    return <div className="max-w-5xl">{error ? <p role="alert" className="text-danger">{error}</p> : <p role="status">{t('loading')}</p>}</div>
  }

  const set = <K extends PlatformKey>(key: K, value: PlatformValues[K]) => { setNotice(''); setError(''); setDraft((d) => (d ? { ...d, [key]: value } : d)) }
  const label = (key: PlatformKey): string => {
    const r = LIMIT_RANGES.find((x) => x.min === key || x.max === key)
    if (r) return `${t(r.label)} · ${t(key === r.min ? 'rangeMin' : 'rangeMax')}`
    for (const g of RULE_GROUPS) { const f = g.fields.find((x) => x.key === key); if (f) return t(f.label) }
    return key
  }
  const show = (key: PlatformKey, v: PlatformValues[PlatformKey]): string => {
    if (key === 'card_time_limit_seconds') return v === null ? t('noTimeLimit') : `${v}${t('secondsShort')}`
    if (key === 'wrong_answer_policy') return t(POLICIES.find((p) => p.value === v)?.label ?? 'policyMinus')
    if (typeof v === 'boolean') return v ? t('settingOn') : t('settingOff')
    return Number.isNaN(v) ? '—' : String(v)
  }

  const requestSave = () => {
    setNotice(''); setError('')
    if (problems.size > 0) { setError(t('fixErrors')); return }
    setConfirming(true)
  }
  const save = async () => {
    setSaving(true)
    const { error: err } = await supabase.from('platform_settings').update(patchFor(saved, draft)).eq('id', true)
    setSaving(false); setConfirming(false)
    if (err) { setError(t('saveFailed')); return }
    setSaved(draft); setNotice(t('saved'))
  }

  return (
    <div className="mx-auto max-w-5xl space-y-6 pb-28">
      <header className="dashboard-hero overflow-hidden rounded-card border border-parchment-200/15 p-5 sm:p-7">
        <div className="relative z-10 flex flex-wrap items-start justify-between gap-4">
          <div className="max-w-2xl">
            <p className="text-xs font-bold uppercase tracking-[0.2em] text-gold-400">⚙ {t('platformSettings')}</p>
            <h2 className="mt-2 font-display text-3xl sm:text-4xl">{t('platformSettings')}</h2>
            <p className="mt-2 text-sm opacity-80 sm:text-base">{t('limitsHelp')}</p>
          </div>
          <span role="status" className={`inline-flex items-center gap-2 rounded-full border px-3 py-1.5 text-sm font-semibold ${dirty ? 'border-gold-400/60 bg-gold-500/15 text-gold-400' : 'border-ok/50 bg-ok/15 text-parchment-100'}`}>
            <span className={`h-2 w-2 rounded-full ${dirty ? 'bg-gold-400' : 'bg-ok'}`} aria-hidden />
            {dirty ? `${changes.length} ${t('unsavedChanges')}` : t('allSaved')}
          </span>
        </div>
      </header>

      {error && <p role="alert" className="rounded-xl border border-danger/50 bg-danger/10 px-4 py-3 text-sm">{error}</p>}
      {notice && <p role="status" className="rounded-xl border border-ok/50 bg-ok/10 px-4 py-3 text-sm">✓ {notice}</p>}

      <Section icon="🧩" title={t('settingsLimitsTitle')}>
        <div className="divide-y divide-parchment-200/10">
          {LIMIT_RANGES.map((r) => {
            const lo = draft[r.min], hi = draft[r.max]
            const bad = problems.has(r.min) || problems.has(r.max)
            const pct = (n: number) => `${Math.min(100, Math.max(0, ((n - r.floor) / (r.ceil - r.floor)) * 100))}%`
            return (
              <div key={r.min} className="grid gap-3 py-4 first:pt-0 last:pb-0 md:grid-cols-[1fr_auto] md:items-center">
                <div>
                  <p className="font-semibold">{t(r.label)}</p>
                  <p className="text-sm opacity-70">{t(r.help)}</p>
                  <div className="mt-3 h-2 rounded-full bg-ink-900" aria-hidden>
                    {!bad && <div className="h-2 rounded-full bg-gradient-to-r from-gold-600 to-gold-400" style={{ marginInlineStart: pct(lo), width: `calc(${pct(hi)} - ${pct(lo)})`, minWidth: '0.5rem' }} />}
                  </div>
                  <div className="mt-1 flex justify-between text-[11px] opacity-50" aria-hidden><span>{r.floor}</span><span>{r.ceil}</span></div>
                </div>
                <div className="flex items-end gap-2">
                  <NumberField id={r.min} label={t('rangeMin')} value={lo} min={r.floor} max={r.ceil} invalid={bad} onChange={(n) => set(r.min, n)} />
                  <span className="pb-3 text-sm opacity-60">{t('rangeTo')}</span>
                  <NumberField id={r.max} label={t('rangeMax')} value={hi} min={r.floor} max={r.ceil} invalid={bad} onChange={(n) => set(r.max, n)} />
                </div>
                {bad && <p className="text-sm text-danger md:col-span-2">{t('rangeInvalid')} ({t('allowedValues')}: <bdi dir="ltr">{r.floor}–{r.ceil}</bdi>)</p>}
              </div>
            )
          })}
        </div>
      </Section>

      <Section icon="🎯" title={t('settingsRulesTitle')} note={t('settingsRulesHelp')}>
        <div className="space-y-6">
          {RULE_GROUPS.map((g) => (
            <div key={g.title}>
              <h4 className="font-semibold text-gold-400">{t(g.title)}</h4>
              <p className="mb-3 text-sm opacity-70">{t(g.help)}</p>
              <div className="grid gap-3 sm:grid-cols-2">
                {g.fields.map((f) => {
                  const off = f.dependsOn ? !draft[f.dependsOn] : false
                  return (
                    <RuleField key={f.key} kind={f.kind} fieldKey={f.key} label={t(f.label)} disabled={off} invalid={problems.has(f.key)}
                      min={f.min} max={f.max} value={draft[f.key]} t={t} onChange={(v) => set(f.key, v as never)} />
                  )
                })}
              </div>
            </div>
          ))}
        </div>
      </Section>

      <div className="flex justify-end">
        <button type="button" className="btn-ghost text-sm" onClick={() => { setNotice(''); setDraft({ ...RECOMMENDED }) }}>↺ {t('restoreRecommended')}</button>
      </div>

      {dirty && (
        <div className="fixed inset-x-0 bottom-0 z-30 border-t border-parchment-200/20 bg-ink-900/95 px-4 py-3 backdrop-blur" style={{ paddingBottom: 'max(0.75rem, env(safe-area-inset-bottom))' }}>
          <div className="mx-auto flex max-w-5xl flex-wrap items-center justify-between gap-3">
            <p className="text-sm"><b className="text-gold-400">{changes.length}</b> {t('unsavedChanges')}</p>
            <div className="flex gap-2">
              <button type="button" className="btn-ghost" disabled={saving} onClick={() => { setDraft(saved); setError('') }}>{t('discardChanges')}</button>
              <button type="button" className="btn-primary" disabled={saving} onClick={requestSave}>{saving ? t('saving') : t('save')}</button>
            </div>
          </div>
        </div>
      )}

      {confirming && (
        <div className="fixed inset-0 z-40 grid place-items-center bg-black/60 p-4" role="dialog" aria-modal="true" aria-labelledby="confirm-title">
          <div className="card w-full max-w-lg space-y-4">
            <div>
              <h3 id="confirm-title" className="font-display text-2xl">{t('confirmSaveTitle')}</h3>
              <p className="text-sm opacity-70">{t('confirmSaveHelp')}</p>
            </div>
            <ul className="max-h-72 space-y-2 overflow-y-auto text-sm">
              {changes.map((k) => (
                <li key={k} className="flex flex-wrap items-center justify-between gap-2 rounded-xl bg-ink-900 px-3 py-2">
                  <span>{label(k)}</span>
                  <span className="font-semibold"><span className="opacity-60 line-through">{show(k, saved[k])}</span> <span aria-hidden>→</span> <span className="text-gold-400">{show(k, draft[k])}</span></span>
                </li>
              ))}
            </ul>
            <div className="flex justify-end gap-2">
              <button type="button" className="btn-ghost" disabled={saving} onClick={() => setConfirming(false)}>{t('cancel')}</button>
              <button type="button" className="btn-primary" disabled={saving} onClick={() => void save()}>{saving ? t('saving') : t('confirmSave')}</button>
            </div>
          </div>
        </div>
      )}
    </div>
  )
}

function Section({ icon, title, note, children }: { icon: string; title: string; note?: string; children: ReactNode }) {
  return (
    <section className="card space-y-4 p-5 sm:p-6">
      <div className="flex items-start gap-3">
        <span className="grid h-10 w-10 shrink-0 place-items-center rounded-xl bg-gold-500/15 text-xl" aria-hidden>{icon}</span>
        <div>
          <h3 className="font-display text-2xl">{title}</h3>
          {note && <p className="mt-1 text-sm opacity-75">{note}</p>}
        </div>
      </div>
      {children}
    </section>
  )
}

function NumberField({ id, label, value, min, max, invalid, disabled, hideLabel, onChange }: {
  id: string; label: string; value: number; min?: number; max?: number; invalid?: boolean; disabled?: boolean; hideLabel?: boolean; onChange: (n: number) => void
}) {
  // `text` keeps exactly what the admin typed (e.g. "-" or "" mid-edit). When the parent value changes
  // from outside (Discard, Restore recommended, after save) the typed text no longer matches it, and the
  // field shows the parent value in the same render — no effect, so no stale frame.
  const [text, setText] = useState(Number.isNaN(value) ? '' : String(value))
  const typedMatches = parseIntInput(text) === value || (Number.isNaN(value) && Number.isNaN(parseIntInput(text)))
  const shown = typedMatches ? text : Number.isNaN(value) ? '' : String(value)
  return (
    <label className="block w-24" htmlFor={`f-${id}`}>
      <span className={hideLabel ? 'sr-only' : 'text-xs opacity-70'}>{label}</span>
      <input id={`f-${id}`} dir="ltr" className={`input mt-1 text-center font-semibold ${invalid ? 'border-danger ring-1 ring-danger' : ''}`} type="number" inputMode="numeric"
        min={min} max={max} step={1} value={shown} disabled={disabled} aria-invalid={invalid || undefined}
        onChange={(e) => { setText(e.target.value); onChange(parseIntInput(e.target.value)) }} />
    </label>
  )
}

function Toggle({ checked, disabled, label, onChange }: { checked: boolean; disabled?: boolean; label: string; onChange: (v: boolean) => void }) {
  return (
    <button type="button" role="switch" aria-checked={checked} aria-label={label} disabled={disabled} onClick={() => onChange(!checked)}
      className={`relative h-7 w-12 shrink-0 rounded-full border transition-colors disabled:opacity-40 ${checked ? 'border-gold-400 bg-gold-500' : 'border-parchment-200/30 bg-ink-900'}`}>
      <span className={`absolute top-0.5 h-5 w-5 rounded-full bg-parchment-100 shadow transition-all ${checked ? 'start-[1.45rem]' : 'start-0.5'}`} />
    </button>
  )
}

function RuleField({ kind, fieldKey, label, value, disabled, invalid, min, max, onChange, t }: {
  kind: FieldKind; fieldKey: string; label: string; value: PlatformValues[PlatformKey]; disabled?: boolean; invalid?: boolean
  min?: number; max?: number; onChange: (v: PlatformValues[PlatformKey]) => void; t: (k: Key) => string
}) {
  const box = `flex min-h-[4.25rem] items-center justify-between gap-3 rounded-xl border bg-ink-900/60 px-3 py-2 ${invalid ? 'border-danger' : 'border-parchment-200/10'} ${disabled ? 'opacity-50' : ''}`
  if (kind === 'bool') {
    return <div className={box}><span className="text-sm">{label}</span><Toggle checked={value as boolean} disabled={disabled} label={label} onChange={onChange} /></div>
  }
  if (kind === 'policy') {
    return (
      <fieldset className="rounded-xl border border-parchment-200/10 bg-ink-900/60 p-3 sm:col-span-2">
        <legend className="px-1 text-sm">{label}</legend>
        <div className="grid gap-2 sm:grid-cols-3">
          {POLICIES.map((p) => (
            <label key={p.value} className={`flex cursor-pointer items-center gap-2 rounded-lg border px-3 py-2 text-sm ${value === p.value ? 'border-gold-400 bg-gold-500/15' : 'border-parchment-200/15'}`}>
              <input type="radio" name="wrong_answer_policy" className="accent-gold-500" checked={value === p.value} onChange={() => onChange(p.value)} />
              <span><b>{p.value}</b> · {t(p.label)}</span>
            </label>
          ))}
        </div>
      </fieldset>
    )
  }
  if (kind === 'time') {
    const none = value === null
    return (
      <div className={box}>
        <span className="text-sm">{label}</span>
        <div className="flex items-center gap-3">
          {!none && <NumberField id={fieldKey} label={t('secondsShort')} value={value as number} min={5} max={3600} invalid={invalid} onChange={onChange} />}
          <label className="flex items-center gap-2 text-xs"><Toggle checked={none} label={t('noTimeLimit')} onChange={(v) => onChange(v ? null : 60)} />{t('noTimeLimit')}</label>
        </div>
      </div>
    )
  }
  const n = value as number
  return (
    <div className={box}>
      <span className="text-sm">
        {label}
        {kind === 'points' && !Number.isNaN(n) && <span dir="ltr" className={`ms-2 inline-block rounded-full px-2 py-0.5 text-xs font-bold ${n > 0 ? 'bg-ok/20 text-parchment-100' : n < 0 ? 'bg-danger/25 text-parchment-100' : 'bg-parchment-200/10'}`}>{n > 0 ? `+${n}` : n}</span>}
      </span>
      <NumberField id={fieldKey} label={kind === 'points' ? label : `\u2066${min ?? ''}–${max ?? ''}\u2069`} hideLabel={kind === 'points'} value={n} min={kind === 'points' ? -1000 : min} max={kind === 'points' ? 1000 : max}
        invalid={invalid} disabled={disabled} onChange={onChange} />
    </div>
  )
}
