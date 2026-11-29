import { describe, expect, it } from 'vitest'
import { ALL_KEYS, RECOMMENDED, changedKeys, parseIntInput, patchFor, platformProblems, type PlatformValues } from './platformSettings'

const v = (patch: Partial<PlatformValues> = {}): PlatformValues => ({ ...RECOMMENDED, ...patch })

describe('platform settings validation', () => {
  it('accepts the recommended values (the migration defaults)', () => {
    expect(platformProblems(v())).toEqual([])
  })

  it('flags both ends of an inverted range, like the database check constraint', () => {
    expect(platformProblems(v({ min_team_count: 8, max_team_count: 3 }))).toEqual(['min_team_count', 'max_team_count'])
  })

  it('flags values below 1, empty inputs and absurd limits', () => {
    expect(platformProblems(v({ min_piece_count: 0 }))).toContain('min_piece_count')
    expect(platformProblems(v({ max_team_members: Number.NaN }))).toContain('max_team_members')
    expect(platformProblems(v({ max_piece_count: 100000 }))).toContain('max_piece_count')
  })

  it('applies the story-rules bounds to the default game rules', () => {
    expect(platformProblems(v({ points_correct_place: 1001 }))).toContain('points_correct_place')
    expect(platformProblems(v({ max_attempts: 0 }))).toContain('max_attempts')
    expect(platformProblems(v({ captain_grace_seconds: 2 }))).toContain('captain_grace_seconds')
    expect(platformProblems(v({ max_recycle_cycles: 9 }))).toContain('max_recycle_cycles')
  })

  it('treats a null time limit as "no limit" and rejects 1-4 seconds', () => {
    expect(platformProblems(v({ card_time_limit_seconds: null }))).toEqual([])
    expect(platformProblems(v({ card_time_limit_seconds: 60 }))).toEqual([])
    expect(platformProblems(v({ card_time_limit_seconds: 3 }))).toContain('card_time_limit_seconds')
  })

  it('keeps the established default scoring (+10 / -10 / 0 / -10 / -10, MINUS)', () => {
    expect([RECOMMENDED.points_correct_place, RECOMMENDED.points_wrong_place, RECOMMENDED.points_correct_discard,
      RECOMMENDED.points_wrong_discard, RECOMMENDED.points_wrong_answer, RECOMMENDED.wrong_answer_policy]).toEqual([10, -10, 0, -10, -10, 'MINUS'])
  })
})

describe('change tracking', () => {
  it('sends only the fields that changed', () => {
    const saved = v()
    const draft = v({ max_team_count: 10, rescue_enabled: true })
    expect(changedKeys(saved, draft)).toEqual(['max_team_count', 'rescue_enabled'])
    expect(patchFor(saved, draft)).toEqual({ max_team_count: 10, rescue_enabled: true })
    expect(changedKeys(saved, saved)).toEqual([])
  })

  it('covers every column of the platform_settings row the page edits', () => {
    expect(ALL_KEYS).toHaveLength(23)
  })
})

describe('parseIntInput', () => {
  it('keeps empty and non-numeric input invalid instead of coercing it', () => {
    expect(parseIntInput('')).toBeNaN()
    expect(parseIntInput('4.5')).toBeNaN()
    expect(parseIntInput('abc')).toBeNaN()
    expect(parseIntInput('-10')).toBe(-10)
    expect(parseIntInput(' 12 ')).toBe(12)
  })
})
