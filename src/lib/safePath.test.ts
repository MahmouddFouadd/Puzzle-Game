import { describe, expect, it, vi } from 'vitest'
import { isSafeInternalPath, safeNav } from './safePath'

describe('isSafeInternalPath', () => {
  it.each([
    '/',
    '/detective',
    '/detective/session/2f8a9c1e-0000-4000-8000-000000000000',
    '/admin/stories/42/questions',
    '/play/abc?tab=rules#top',
    '/bakasa/join/ABC123',
    '/%D8%A7%D9%84%D8%B9%D8%A8%D8%A9',
  ])('accepts internal path %s', (path) => {
    expect(isSafeInternalPath(path)).toBe(true)
  })

  it.each([
    ['https://evil.example/steal', 'absolute URL'],
    ['http://localhost:5173/detective', 'absolute URL with port'],
    ['//evil.example', 'protocol-relative'],
    ['//evil.example/detective', 'protocol-relative with path'],
    ['/\\evil.example', 'backslash after slash (GHSA-wrjc-x8rr-h8h6)'],
    ['\\\\evil.example', 'leading backslashes'],
    ['/detective\\..\\..\\evil.example', 'embedded backslashes'],
    ['javascript:alert(1)', 'javascript scheme'],
    ['JavaScript:alert(1)', 'javascript scheme, mixed case'],
    ['data:text/html,<script>alert(1)</script>', 'data scheme'],
    ['mailto:a@b.c', 'mailto scheme'],
    ['detective', 'bare relative segment'],
    ['../admin', 'parent traversal'],
    [' /detective', 'leading space'],
    ['/detective ', 'trailing space'],
    ['/detective\n', 'trailing newline'],
    ['/detective\u0000', 'NUL byte'],
    ['', 'empty string'],
  ])('rejects %s (%s)', (path) => {
    expect(isSafeInternalPath(path)).toBe(false)
  })

  it('rejects double-slash paths', () => {
    expect(isSafeInternalPath('/detective//session')).toBe(false)
    expect(isSafeInternalPath('/a/../../..//evil.example')).toBe(false)
  })

  it('rejects non-string input', () => {
    expect(isSafeInternalPath(null)).toBe(false)
    expect(isSafeInternalPath(undefined)).toBe(false)
    expect(isSafeInternalPath(42)).toBe(false)
    expect(isSafeInternalPath({ toString: () => '/detective' })).toBe(false)
  })
})

describe('safeNav', () => {
  it('navigates to an accepted internal target', () => {
    const nav = vi.fn()
    expect(safeNav(nav, '/detective/session/abc', { replace: true })).toBe(true)
    expect(nav).toHaveBeenCalledTimes(1)
    expect(nav).toHaveBeenCalledWith('/detective/session/abc', { replace: true })
  })

  it('never sends the user to an external origin', () => {
    const nav = vi.fn()
    expect(safeNav(nav, '//evil.example/login')).toBe(false)
    expect(nav).toHaveBeenCalledTimes(1)
    expect(nav).toHaveBeenCalledWith('/', { replace: true })
    expect(nav.mock.calls[0][0]).not.toContain('evil.example')
  })

  it('uses the caller fallback for rejected targets', () => {
    const nav = vi.fn()
    expect(safeNav(nav, '/\\evil.example', undefined, '/detective')).toBe(false)
    expect(nav).toHaveBeenCalledWith('/detective', { replace: true })
  })
})
