import { useCallback, useEffect, useMemo, useState } from 'react'
import { Capacitor } from '@capacitor/core'
import { supabase } from '../../lib/supabase'
import { useI18n } from '../../lib/i18n'
import { saveFile } from '../../lib/saveFile'
import { accuracy, buildCsv, buildXlsx, fmtDuration, reportFileName, type ReportData, type RoomReport } from './reportExport'

type Busy = '' | 'csv' | 'xlsx'

export default function Reports() {
  const { t } = useI18n()
  const native = Capacitor.isNativePlatform()
  const [data, setData] = useState<ReportData | null>(null)
  const [roomOptions, setRoomOptions] = useState<RoomReport[]>([])
  const [room, setRoom] = useState('')
  const [error, setError] = useState('')
  const [notice, setNotice] = useState('')
  const [busy, setBusy] = useState<Busy>('')

  const load = useCallback(async (roomId: string) => {
    setError('')
    const { data: result, error: err } = await supabase.rpc('admin_reports', { p_room: roomId || null, p_limit: 100 })
    if (err) { setError(t('loadFailed')); return }
    const report = result as ReportData
    setData(report)
    // The filter list comes from the unfiltered report, so picking one room does not hide the others.
    if (!roomId) setRoomOptions(report.rooms)
  }, [t])
  useEffect(() => { void load(room) }, [load, room])

  const rooms = useMemo(() => data?.rooms ?? [], [data])

  const exportAs = async (kind: 'csv' | 'xlsx') => {
    if (!data || !rooms.length || busy) return
    setBusy(kind); setError(''); setNotice('')
    try {
      const blob = kind === 'csv'
        ? new Blob([buildCsv(rooms)], { type: 'text/csv;charset=utf-8' })
        : await buildXlsx(data, rooms, { summary: t('reportSummary'), rooms: t('roomReports') })
      const result = await saveFile(blob, reportFileName(kind), t('reports'))
      if (result !== 'cancelled') setNotice(result === 'shared' ? t('exportShared') : t('exportDone'))
    } catch {
      setError(t('exportFailed'))
    } finally {
      setBusy('')
    }
  }

  return (
    <div className="space-y-6 print:text-black">
      <div className="flex flex-wrap items-end justify-between gap-3">
        <div>
          <h2 className="font-display text-3xl">{t('reports')}</h2>
          <p className="opacity-70">{t('reportSummary')}</p>
        </div>
        <div className="flex flex-wrap gap-2 print:hidden">
          <button type="button" className="btn-ghost" disabled={!!busy || !rooms.length} onClick={() => void exportAs('csv')}>
            {busy === 'csv' ? t('exporting') : t('exportCsv')}
          </button>
          <button type="button" className="btn-ghost" disabled={!!busy || !rooms.length} onClick={() => void exportAs('xlsx')}>
            {busy === 'xlsx' ? t('exporting') : t('exportExcel')}
          </button>
          {/* window.print() is a no-op inside the Android WebView, so the app shares the Excel file instead. */}
          {!native && <button type="button" className="btn-primary" disabled={!data} onClick={() => window.print()}>{t('printReport')}</button>}
        </div>
      </div>
      {notice && <p role="status" className="text-ok">{notice}</p>}
      {error && <p role="alert" className="text-danger">{error}</p>}
      {!data ? <p role="status">{t('loading')}</p> : (
        <>
          <div className="grid grid-cols-2 gap-3 md:grid-cols-4">
            <Metric label={t('roomReports')} value={data.summary.total_rooms} />
            <Metric label={t('completed')} value={data.summary.completed_rooms} />
            <Metric label={t('active')} value={data.summary.active_rooms} />
            <Metric label={t('accuracy')} value={`${accuracy(data.summary)}%`} />
          </div>
          <div className="card print:border-gray-300">
            <div className="mb-4 flex flex-wrap items-center justify-between gap-3">
              <h3 className="font-semibold">{t('roomReports')}</h3>
              <select className="input max-w-xs print:hidden" aria-label={t('room')} value={room} onChange={(e) => setRoom(e.target.value)}>
                <option value="">{t('allRooms')}</option>
                {roomOptions.map((r) => <option key={r.id} value={r.id}>{r.code} · {r.story_title}</option>)}
              </select>
            </div>
            {rooms.length === 0 ? <p className="opacity-70">{t('noReports')}</p> : (
              <div className="overflow-x-auto">
                <table className="w-full min-w-[900px] text-sm">
                  <thead>
                    <tr className="border-b border-parchment-200/20">
                      {[t('room'), t('story'), t('status'), t('players'), t('cards'), t('answers'), t('placements'), t('discards'), t('duration')].map((h) => <th key={h} className="p-2 text-start">{h}</th>)}
                    </tr>
                  </thead>
                  <tbody>
                    {rooms.map((r) => (
                      <tr key={r.id} className="border-b border-parchment-200/10">
                        <td className="p-2 font-semibold">{r.code}</td>
                        <td className="p-2">{r.story_title}</td>
                        <td className="p-2">{r.status}</td>
                        <td className="p-2">{r.players} / {r.teams} {t('teamsHeading')}</td>
                        <td className="p-2">{r.total_cards}</td>
                        <td className="p-2">{r.correct_answers} / {r.incorrect_answers}</td>
                        <td className="p-2">{r.correct_placements} / {r.incorrect_placements}</td>
                        <td className="p-2">{r.correct_discards} / {r.incorrect_discards}</td>
                        <td className="p-2">{fmtDuration(r.duration_seconds)}</td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
            )}
          </div>
          <div className="card">
            <h3 className="mb-3 font-semibold">{t('activityLog')}</h3>
            <div className="space-y-2 text-sm">
              {data.activity.map((a) => (
                <div key={a.id} className="flex flex-wrap justify-between gap-2 border-b border-parchment-200/10 pb-2">
                  <span>{a.action} · {a.target_type ?? ''} {a.target_id ?? ''}</span>
                  <time className="opacity-60">{new Date(a.created_at).toLocaleString()}</time>
                </div>
              ))}
            </div>
          </div>
        </>
      )}
    </div>
  )
}

function Metric({ label, value }: { label: string; value: number | string }) {
  return <div className="card"><div className="text-2xl font-bold text-gold-400">{value}</div><div className="text-sm opacity-80">{label}</div></div>
}
