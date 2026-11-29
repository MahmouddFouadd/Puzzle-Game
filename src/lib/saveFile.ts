import { Capacitor } from '@capacitor/core'

/**
 * Hand a generated file (Excel template, CSV/Excel report, …) to the user.
 *
 * Web: a temporary <a download> that is attached to the document before clicking (Firefox ignores
 * detached anchors) and whose blob URL is revoked only after the download has started (revoking it
 * synchronously cancels the download in Safari and some Chromium builds).
 *
 * Android/iOS app (Capacitor): the WebView has no download manager, so blob links do nothing.
 * The file is written to the app cache and the system share sheet is opened, from which the user
 * can save it to Files/Drive or send it on.
 */
export type SaveResult = 'downloaded' | 'shared' | 'cancelled'

export function safeFileName(name: string): string {
  const cleaned = name.normalize('NFKC').replace(/[\\/:*?"<>|\u0000-\u001f]+/g, '-').replace(/\.{2,}/g, '').replace(/-{2,}/g, '-').replace(/\s+/g, ' ').trim()
  return cleaned.replace(/^\.+/, '').slice(0, 120) || 'download'
}

export async function blobToBase64(blob: Blob): Promise<string> {
  const bytes = new Uint8Array(await blob.arrayBuffer())
  let binary = ''
  const chunk = 0x8000
  for (let i = 0; i < bytes.length; i += chunk) binary += String.fromCharCode(...bytes.subarray(i, i + chunk))
  return btoa(binary)
}

export async function saveFile(blob: Blob, fileName: string, title?: string): Promise<SaveResult> {
  const name = safeFileName(fileName)
  if (Capacitor.isNativePlatform()) {
    const [{ Filesystem, Directory }, { Share }] = await Promise.all([import('@capacitor/filesystem'), import('@capacitor/share')])
    const written = await Filesystem.writeFile({ path: name, data: await blobToBase64(blob), directory: Directory.Cache, recursive: true })
    try {
      await Share.share({ title: title ?? name, files: [written.uri], dialogTitle: title ?? name })
      return 'shared'
    } catch (e) {
      // The user closing the share sheet is not an error.
      if (e instanceof Error && /cancel/i.test(e.message)) return 'cancelled'
      throw e
    }
  }
  const url = URL.createObjectURL(blob)
  const link = document.createElement('a')
  link.href = url
  link.download = name
  link.rel = 'noopener'
  link.style.display = 'none'
  document.body.appendChild(link)
  try {
    link.click()
  } finally {
    link.remove()
    window.setTimeout(() => URL.revokeObjectURL(url), 30_000)
  }
  return 'downloaded'
}
