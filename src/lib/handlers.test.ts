import { describe, expect, it } from 'vitest'
import { readdirSync, readFileSync, statSync } from 'node:fs'
import { join } from 'node:path'

// Regression guard for the dead "Export CSV" button: `onClick={() => void download}` references the
// function without calling it, so clicking does nothing and TypeScript does not complain.
function sources(dir: string): string[] {
  return readdirSync(dir).flatMap((name) => {
    const path = join(dir, name)
    if (statSync(path).isDirectory()) return sources(path)
    return /\.tsx$/.test(name) && !/\.test\./.test(name) ? [path] : []
  })
}

describe('event handlers', () => {
  it('never reference a function without calling it', () => {
    const offenders = sources('src').flatMap((file) =>
      readFileSync(file, 'utf8').split('\n').flatMap((line, i) =>
        /on[A-Z]\w*=\{\(\)\s*=>\s*(?:void\s+)?[A-Za-z_$][\w$.]*\s*\}/.test(line) ? [`${file}:${i + 1}`] : []))
    expect(offenders).toEqual([])
  })
})
