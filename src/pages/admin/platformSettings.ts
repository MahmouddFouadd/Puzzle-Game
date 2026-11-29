import type { Key } from '../../lib/i18n'
import { KEYS, settingsProblems, type SettingKey, type SettingsValues } from '../../stories/settings'

/** Admin › Platform settings: the single `platform_settings` row (limits + default game rules). */
export type LimitKey = 'min_piece_count' | 'max_piece_count' | 'min_team_count' | 'max_team_count' | 'min_team_members' | 'max_team_members'
export type Limits = Record<LimitKey, number>
export type PlatformValues = Limits & SettingsValues
export type PlatformKey = keyof PlatformValues

/** Values the migrations ship with (0001 + 0010); offered as "recommended values". */
export const RECOMMENDED: PlatformValues = {
  min_piece_count: 4, max_piece_count: 100, min_team_count: 2, max_team_count: 12, min_team_members: 1, max_team_members: 12,
  points_correct_place: 10, points_wrong_place: -10, points_correct_discard: 0, points_wrong_discard: -10, points_wrong_answer: -10,
  wrong_answer_policy: 'MINUS', max_attempts: 1, reveal_answer_after_fail: true, card_time_limit_seconds: null,
  allow_multiple_questions_per_piece: false, allow_deck_recycling: false, max_recycle_cycles: 1,
  rescue_enabled: false, max_rescue_draws: 2, rescue_cost_points: 0, rescue_cards_repeatable: false, captain_grace_seconds: 20
}

export const LIMIT_KEYS: LimitKey[] = ['min_piece_count', 'max_piece_count', 'min_team_count', 'max_team_count', 'min_team_members', 'max_team_members']
export const ALL_KEYS: PlatformKey[] = [...LIMIT_KEYS, ...KEYS]
export const SELECT_COLUMNS = ALL_KEYS.join(',')

/** Upper bounds keep the UI sane; the database only requires >= 1 and max >= min (smallint). */
export const LIMIT_RANGES: Array<{ min: LimitKey; max: LimitKey; label: Key; help: Key; floor: number; ceil: number }> = [
  { min: 'min_piece_count', max: 'max_piece_count', label: 'settingsPieces', help: 'settingsPiecesHelp', floor: 1, ceil: 500 },
  { min: 'min_team_count', max: 'max_team_count', label: 'settingsTeams', help: 'settingsTeamsHelp', floor: 1, ceil: 50 },
  { min: 'min_team_members', max: 'max_team_members', label: 'settingsMembers', help: 'settingsMembersHelp', floor: 1, ceil: 50 }
]

export type FieldKind = 'points' | 'int' | 'bool' | 'policy' | 'time'
export const RULE_GROUPS: Array<{ title: Key; help: Key; fields: Array<{ key: SettingKey; label: Key; kind: FieldKind; min?: number; max?: number; dependsOn?: SettingKey }> }> = [
  { title: 'settingsScoring', help: 'settingsScoringHelp', fields: [
    { key: 'points_correct_place', label: 'pointsCorrectPlace', kind: 'points' },
    { key: 'points_wrong_place', label: 'pointsWrongPlace', kind: 'points' },
    { key: 'points_correct_discard', label: 'pointsCorrectDiscard', kind: 'points' },
    { key: 'points_wrong_discard', label: 'pointsWrongDiscard', kind: 'points' },
    { key: 'points_wrong_answer', label: 'pointsWrongAnswer', kind: 'points' }
  ] },
  { title: 'settingsAnswers', help: 'settingsAnswersHelp', fields: [
    { key: 'wrong_answer_policy', label: 'wrongPolicy', kind: 'policy' },
    { key: 'max_attempts', label: 'maxAttempts', kind: 'int', min: 1, max: 10 },
    { key: 'card_time_limit_seconds', label: 'timeLimit', kind: 'time' },
    { key: 'reveal_answer_after_fail', label: 'revealAnswer', kind: 'bool' },
    { key: 'allow_multiple_questions_per_piece', label: 'multiPerPiece', kind: 'bool' }
  ] },
  { title: 'settingsDeck', help: 'settingsDeckHelp', fields: [
    { key: 'allow_deck_recycling', label: 'recycling', kind: 'bool' },
    { key: 'max_recycle_cycles', label: 'maxRecycle', kind: 'int', min: 0, max: 5, dependsOn: 'allow_deck_recycling' },
    { key: 'rescue_enabled', label: 'rescueEnabled', kind: 'bool' },
    { key: 'max_rescue_draws', label: 'maxRescue', kind: 'int', min: 0, max: 10, dependsOn: 'rescue_enabled' },
    { key: 'rescue_cost_points', label: 'rescueCost', kind: 'int', min: 0, max: 1000, dependsOn: 'rescue_enabled' },
    { key: 'rescue_cards_repeatable', label: 'rescueRepeat', kind: 'bool', dependsOn: 'rescue_enabled' },
    { key: 'captain_grace_seconds', label: 'captainGrace', kind: 'int', min: 5, max: 300 }
  ] }
]

/** Every invalid key, mirroring the database CHECK constraints and the story-rules validator. */
export function platformProblems(v: PlatformValues): PlatformKey[] {
  const bad = new Set<PlatformKey>()
  for (const r of LIMIT_RANGES) {
    const lo = v[r.min], hi = v[r.max]
    if (!Number.isInteger(lo) || lo < r.floor || lo > r.ceil) bad.add(r.min)
    if (!Number.isInteger(hi) || hi < r.floor || hi > r.ceil) bad.add(r.max)
    if (Number.isInteger(lo) && Number.isInteger(hi) && hi < lo) { bad.add(r.min); bad.add(r.max) }
  }
  const time = v.card_time_limit_seconds
  const asRules: SettingsValues = { ...v, card_time_limit_seconds: time ?? 0 }
  for (const k of settingsProblems(asRules, new Set(KEYS))) bad.add(k)
  return ALL_KEYS.filter((k) => bad.has(k))
}

/** Keys whose value differs from the saved row (only those are sent in the update). */
export function changedKeys(saved: PlatformValues, draft: PlatformValues): PlatformKey[] {
  return ALL_KEYS.filter((k) => saved[k] !== draft[k])
}

export function patchFor(saved: PlatformValues, draft: PlatformValues): Partial<PlatformValues> {
  return Object.fromEntries(changedKeys(saved, draft).map((k) => [k, draft[k]])) as Partial<PlatformValues>
}

/** Parse a number input: empty or non-numeric stays NaN so validation can flag it instead of silently becoming 1. */
export function parseIntInput(raw: string): number {
  if (raw.trim() === '' || !/^-?\d+$/.test(raw.trim())) return Number.NaN
  return Number.parseInt(raw, 10)
}
