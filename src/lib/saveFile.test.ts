import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'

const native = { value: false }
vi.mock('@capacitor/core', () => ({ Capacitor: { isNativePlatform: () => native.value } }))
const writeFile = vi.fn(async () => ({ uri: 'file:///cache/report.csv' }))
const share = vi.fn(async () => ({}))
vi.mock('@capacitor/filesystem', () => ({ Filesystem: { writeFile }, Directory: { Cache: 'CACHE' } }))
vi.mock('@capacitor/share', () => ({ Share: { share } }))

import { blobToBase64, safeFileName, saveFile } from './saveFile'

describe('safeFileName', () => {
  it('strips path separators, control characters and leading dots', () => {
    expect(safeFileName('../../etc/passwd')).toBe('-etc-passwd')
    expect(safeFileName('report\u0000:2026?.csv')).toBe('report-2026-.csv')
    expect(safeFileName('   ')).toBe('download')
    expect(safeFileName('تقرير الغرف.csv')).toBe('تقرير الغرف.csv')
  })
})

describe('blobToBase64', () => {
  it('encodes binary content exactly, including large inputs', async () => {
    const bytes = new Uint8Array(100_000).map((_, i) => i % 256)
    const b64 = await blobToBase64(new Blob([bytes]))
    const back = Uint8Array.from(atob(b64), (c) => c.charCodeAt(0))
    expect(back).toEqual(bytes)
  })
})

describe('saveFile on the web', () => {
  let created: HTMLAnchorElement[] = []
  let clicks: Array<{ href: string; download: string; attached: boolean }> = []
  beforeEach(() => {
    native.value = false
    created = []; clicks = []
    vi.useFakeTimers()
    const appended: Node[] = []
    const fakeDocument = {
      createElement: () => {
        const a = { href: '', download: '', rel: '', style: {} as Record<string, string>, click() { clicks.push({ href: a.href, download: a.download, attached: appended.includes(a as unknown as Node) }) }, remove() { appended.splice(appended.indexOf(a as unknown as Node), 1) } }
        created.push(a as unknown as HTMLAnchorElement)
        return a
      },
      body: { appendChild: (n: Node) => { appended.push(n); return n } }
    }
    vi.stubGlobal('document', fakeDocument)
    vi.stubGlobal('window', { setTimeout })
    vi.stubGlobal('URL', { createObjectURL: vi.fn(() => 'blob:x'), revokeObjectURL: vi.fn() })
  })
  afterEach(() => { vi.useRealTimers(); vi.unstubAllGlobals() })

  it('clicks an attached download link and revokes the URL only later', async () => {
    const result = await saveFile(new Blob(['a,b']), 'report.csv')
    expect(result).toBe('downloaded')
    expect(clicks).toEqual([{ href: 'blob:x', download: 'report.csv', attached: true }])
    expect(URL.revokeObjectURL).not.toHaveBeenCalled()
    vi.advanceTimersByTime(30_000)
    expect(URL.revokeObjectURL).toHaveBeenCalledWith('blob:x')
  })
})

describe('saveFile in the Android/iOS app', () => {
  beforeEach(() => { native.value = true; writeFile.mockClear(); share.mockClear() })

  it('writes the file to the app cache and opens the share sheet', async () => {
    const result = await saveFile(new Blob(['a,b']), 'report.csv', 'Report')
    expect(result).toBe('shared')
    expect(writeFile).toHaveBeenCalledWith(expect.objectContaining({ path: 'report.csv', directory: 'CACHE', data: btoa('a,b') }))
    expect(share).toHaveBeenCalledWith(expect.objectContaining({ files: ['file:///cache/report.csv'] }))
  })

  it('treats a cancelled share sheet as a normal outcome', async () => {
    share.mockRejectedValueOnce(new Error('Share canceled'))
    await expect(saveFile(new Blob(['x']), 'r.csv')).resolves.toBe('cancelled')
  })
})
