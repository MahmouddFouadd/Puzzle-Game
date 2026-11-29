/** Pure report builders used by Admin › Reports (unit-tested; no DOM or network). */
export type RoomReport = {
  id: string; code: string; story_title: string; status: string; created_at: string; started_at: string | null; finished_at: string | null
  players: number; teams: number; total_cards: number; correct_answers: number; incorrect_answers: number
  correct_placements: number; incorrect_placements: number; correct_discards: number; incorrect_discards: number; duration_seconds: number | null
}
export type ReportSummary = { total_rooms: number; completed_rooms: number; active_rooms: number; total_players: number; total_cards: number; correct_answers: number; completion_rate: number }
export type ReportData = { summary: ReportSummary; rooms: RoomReport[]; activity: { id: number; action: string; target_type: string | null; target_id: string | null; created_at: string }[] }

export const REPORT_COLUMNS: Array<[keyof RoomReport, string]> = [
  ['code', 'room'], ['story_title', 'story'], ['status', 'status'], ['players', 'players'], ['teams', 'teams'], ['total_cards', 'cards'],
  ['correct_answers', 'correct_answers'], ['incorrect_answers', 'incorrect_answers'], ['correct_placements', 'correct_placements'],
  ['incorrect_placements', 'incorrect_placements'], ['correct_discards', 'correct_discards'], ['incorrect_discards', 'incorrect_discards'],
  ['duration_seconds', 'duration_seconds'], ['started_at', 'started_at'], ['finished_at', 'finished_at']
]

export const fmtDuration = (seconds: number | null) => (seconds == null ? '—' : `${Math.floor(seconds / 60)}m ${seconds % 60}s`)
export const accuracy = (s: Pick<ReportSummary, 'total_cards' | 'correct_answers'>) => (s.total_cards ? Math.round((s.correct_answers / s.total_cards) * 100) : 0)
export const reportFileName = (ext: 'csv' | 'xlsx', now = new Date()) => `story-puzzle-report-${now.toISOString().slice(0, 10)}.${ext}`

/** Cells starting with = + - @ (or tab/CR) are neutralised so a spreadsheet never evaluates them (CSV injection). */
export function safeCell(value: unknown): string {
  const s = String(value ?? '')
  return /^[=+\-@\t\r]/.test(s) && !/^-?\d+(\.\d+)?$/.test(s) ? `'${s}` : s
}

/** UTF-8 CSV with a BOM, so Excel shows Arabic story titles correctly. */
export function buildCsv(rows: RoomReport[]): string {
  const esc = (v: unknown) => `"${safeCell(v).replace(/"/g, '""')}"`
  const lines = [REPORT_COLUMNS.map(([, h]) => h), ...rows.map((r) => REPORT_COLUMNS.map(([k]) => r[k]))].map((row) => row.map(esc).join(','))
  return '﻿' + lines.join('\r\n') + '\r\n'
}

export async function buildXlsx(data: ReportData, rows: RoomReport[], labels: { summary: string; rooms: string }): Promise<Blob> {
  const ExcelJS = (await import('exceljs')).default
  const wb = new ExcelJS.Workbook()
  wb.created = new Date()
  const head = (sheet: import('exceljs').Worksheet) => {
    sheet.getRow(1).font = { bold: true, color: { argb: 'FFFFFFFF' } }
    sheet.getRow(1).fill = { type: 'pattern', pattern: 'solid', fgColor: { argb: 'FF18343A' } }
    sheet.views = [{ state: 'frozen', ySplit: 1 }]
  }
  const summary = wb.addWorksheet(labels.summary.slice(0, 31))
  summary.columns = [{ header: 'metric', key: 'k', width: 22 }, { header: 'value', key: 'v', width: 14 }]
  const s = data.summary
  ;[['total_rooms', s.total_rooms], ['completed_rooms', s.completed_rooms], ['active_rooms', s.active_rooms], ['total_players', s.total_players],
    ['total_cards', s.total_cards], ['correct_answers', s.correct_answers], ['accuracy_percent', accuracy(s)]].forEach(([k, v]) => summary.addRow({ k, v }))
  head(summary)
  const sheet = wb.addWorksheet(labels.rooms.slice(0, 31))
  sheet.columns = REPORT_COLUMNS.map(([k, h]) => ({ header: h, key: k, width: Math.max(12, h.length + 2) }))
  rows.forEach((r) => sheet.addRow(Object.fromEntries(REPORT_COLUMNS.map(([k]) => [k, typeof r[k] === 'string' ? safeCell(r[k]) : r[k]]))))
  sheet.autoFilter = { from: { row: 1, column: 1 }, to: { row: 1, column: REPORT_COLUMNS.length } }
  head(sheet)
  const buf = await wb.xlsx.writeBuffer()
  return new Blob([new Uint8Array(buf as ArrayBuffer)], { type: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet' })
}
