import { describe, expect, it } from 'vitest'
import ExcelJS from 'exceljs'
import { buildCsv, buildXlsx, reportFileName, safeCell, type ReportData, type RoomReport } from './reportExport'

const room = (patch: Partial<RoomReport> = {}): RoomReport => ({
  id: 'r1', code: 'EG-7K29PX', story_title: 'رحلة النيل', status: 'FINISHED', created_at: '2026-11-29T10:00:00Z', started_at: '2026-11-29T10:05:00Z',
  finished_at: '2026-11-29T10:30:00Z', players: 6, teams: 2, total_cards: 20, correct_answers: 15, incorrect_answers: 5, correct_placements: 12,
  incorrect_placements: 3, correct_discards: 2, incorrect_discards: 1, duration_seconds: 1500, ...patch
})
const data = (rooms: RoomReport[]): ReportData => ({
  summary: { total_rooms: rooms.length, completed_rooms: rooms.length, active_rooms: 0, total_players: 6, total_cards: 20, correct_answers: 15, completion_rate: 1 },
  rooms, activity: []
})

describe('report CSV', () => {
  it('starts with a UTF-8 BOM so Excel shows Arabic correctly, and has one row per room', () => {
    const csv = buildCsv([room(), room({ id: 'r2', code: 'EG-2' })])
    expect(csv.startsWith('﻿"room","story"')).toBe(true)
    expect(csv).toContain('"رحلة النيل"')
    expect(csv.trim().split('\r\n')).toHaveLength(3)
  })

  it('neutralises spreadsheet formulas in text cells but keeps negative numbers', () => {
    expect(safeCell('=HYPERLINK("x")')).toBe(`'=HYPERLINK("x")`)
    expect(safeCell('@cmd')).toBe(`'@cmd`)
    expect(safeCell(-10)).toBe('-10')
    expect(buildCsv([room({ story_title: '=1+1' })])).toContain(`"'=1+1"`)
  })

  it('escapes quotes', () => {
    expect(buildCsv([room({ story_title: 'The "Great" Race' })])).toContain('"The ""Great"" Race"')
  })

  it('names files with the date', () => {
    expect(reportFileName('csv', new Date('2026-11-29T12:00:00Z'))).toBe('story-puzzle-report-2026-11-29.csv')
  })
})

describe('report Excel', () => {
  it('produces a valid workbook with a summary and a rooms sheet', async () => {
    const blob = await buildXlsx(data([room()]), [room()], { summary: 'Summary', rooms: 'Rooms' })
    const wb = new ExcelJS.Workbook()
    await wb.xlsx.load(await blob.arrayBuffer())
    expect(wb.worksheets.map((s) => s.name)).toEqual(['Summary', 'Rooms'])
    const rooms = wb.getWorksheet('Rooms')!
    expect(rooms.getRow(1).getCell(1).value).toBe('room')
    expect(rooms.getRow(2).getCell(1).value).toBe('EG-7K29PX')
    expect(rooms.getRow(2).getCell(2).value).toBe('رحلة النيل')
    const summary = wb.getWorksheet('Summary')!
    expect(summary.getRow(8).values).toContain(75) // accuracy_percent = 15 / 20
  })
})
