import { useRef, useState, type ChangeEvent } from 'react'
import {
  CASE_ASSET_ACCEPT, CASE_ASSET_MAX_BYTES, assetErrorText, removeCaseAsset, replaceCaseAsset,
  sanitizeAssetFilename, validateCaseAssetFile, type AssetStage, type CaseAssetKind
} from './assets'
import { immediateDetectiveImageUrl } from './imageUrl'

type Props = {
  ar: boolean
  caseId: string
  kind: CaseAssetKind
  label: string
  hint?: string
  value: string | null | undefined
  disabled?: boolean
  required?: boolean
  compact?: boolean
  onPersist: (reference: string | null) => Promise<void>
  onUploaded?: (reference: string) => void
}

const STAGE_TEXT: Record<AssetStage, [string, string]> = {
  validating: ['بنتأكد من الصورة…', 'Checking the image…'],
  hashing: ['بنجهّز الصورة…', 'Preparing the image…'],
  uploading: ['بنرفع الصورة…', 'Uploading…'],
  saving: ['بنحفظ…', 'Saving…'],
  cleaning: ['بنشيل الصورة القديمة…', 'Removing the old image…'],
  done: ['تم ✓', 'Done ✓']
}

const MAX_LABEL = `${Math.round(CASE_ASSET_MAX_BYTES / (1024 * 1024))} MB`

/**
 * Image field for Detective Studio: upload, preview, replace and remove one case asset.
 * Every mutation is a storage call plus a caller-supplied database write, so a failure can never
 * leave a row pointing at a file that was not stored.
 */
export function CaseImageField({ ar, caseId, kind, label, hint, value, disabled = false, required = false, compact = false, onPersist, onUploaded }: Props) {
  const input = useRef<HTMLInputElement>(null)
  const [stage, setStage] = useState<AssetStage | null>(null)
  const [preview, setPreview] = useState<string | null>(null)
  const [msg, setMsg] = useState<{ ok: boolean; text: string } | null>(null)
  const [failedUrl, setFailedUrl] = useState('')
  const busy = stage !== null
  const reference = preview ?? value ?? ''
  const shown = immediateDetectiveImageUrl(reference)
  const hasImage = Boolean(reference)
  const failed = Boolean(shown) && failedUrl === shown
  const lock = busy || disabled

  const pick = async (event: ChangeEvent<HTMLInputElement>) => {
    const file = event.target.files?.[0]
    // Reset immediately so choosing the same file again after a failure still fires a change event.
    event.target.value = ''
    if (!file) return
    setMsg(null)
    try {
      validateCaseAssetFile(file)
    } catch (e) {
      setMsg({ ok: false, text: assetErrorText(e, ar) })
      return
    }
    if (value && !window.confirm(ar ? 'فيه صورة موجودة بالفعل. تستبدلها؟' : 'An image is already set. Replace it?')) return

    setStage('validating')
    setFailedUrl('')
    try {
      const result = await replaceCaseAsset({ caseId, kind, file, previous: value ?? null, persist: onPersist, onStage: setStage })
      setPreview(result.asset.url)
      onUploaded?.(result.asset.url)
      setMsg({
        ok: true,
        text: result.asset.duplicate
          ? (ar ? 'الصورة دي مرفوعة قبل كده، استخدمنا نفس الملف ✓' : 'This image was already uploaded — the same file was reused ✓')
          : (ar ? `تم رفع ${sanitizeAssetFilename(file.name)} ✓` : `${sanitizeAssetFilename(file.name)} uploaded ✓`)
      })
    } catch (e) {
      setMsg({ ok: false, text: assetErrorText(e, ar) })
    } finally {
      setStage(null)
    }
  }

  const remove = async () => {
    if (!window.confirm(ar ? 'تشيل الصورة دي من القضية؟' : 'Remove this image from the case?')) return
    setMsg(null)
    setStage('saving')
    try {
      const result = await removeCaseAsset({ caseId, reference: value ?? null, persist: onPersist })
      setPreview(null)
      setFailedUrl('')
      setMsg({
        ok: true,
        text: result.inUse
          ? (ar ? 'اتشالت من هنا، بس لسه مستخدمة في مكان تاني فسيبنّا الملف.' : 'Removed here; the file is still used elsewhere so it was kept.')
          : (ar ? 'اتشالت ✓' : 'Removed ✓')
      })
    } catch (e) {
      setMsg({ ok: false, text: assetErrorText(e, ar) })
    } finally {
      setStage(null)
    }
  }

  const stageText = stage ? (ar ? STAGE_TEXT[stage][0] : STAGE_TEXT[stage][1]) : ''

  return (
    <div className={`space-y-2 rounded-2xl border border-parchment-200/15 ${compact ? 'p-2' : 'p-3'}`}>
      <div className="flex flex-wrap items-center justify-between gap-2">
        <p className="text-sm font-medium">{required ? `${label} *` : label}</p>
        {hasImage && <span className="text-[11px] uppercase tracking-widest text-teal-300">{ar ? 'مرفوعة' : 'Uploaded'}</span>}
      </div>

      <div className={`relative overflow-hidden rounded-xl border border-parchment-200/15 bg-black/60 ${compact ? 'aspect-[16/9] max-h-32' : 'aspect-video'}`}>
        {shown && !failed
          ? <img src={shown} alt={label} className="h-full w-full object-contain"
              onLoad={() => setFailedUrl((failedUrl) => failedUrl === shown ? '' : failedUrl)}
              onError={() => setFailedUrl(shown)} />
          : <div className="grid h-full place-items-center px-2 text-center text-xs opacity-60">
              {hasImage ? (ar ? 'الصورة مش متاحة — ارفعها تاني.' : 'Image unavailable — upload it again.') : (ar ? 'لسه مفيش صورة' : 'No image yet')}
            </div>}
      </div>

      <p className="text-xs opacity-60">{hint ?? (ar ? `PNG أو JPEG أو WebP، بحد أقصى ${MAX_LABEL}.` : `PNG, JPEG or WebP, up to ${MAX_LABEL}.`)}</p>

      <input ref={input} type="file" accept={CASE_ASSET_ACCEPT} className="sr-only" disabled={lock}
        aria-label={ar ? `${label}: اختار صورة` : `${label}: choose an image`} onChange={(e) => void pick(e)} />

      <div className="flex flex-wrap gap-2">
        <button type="button" className="btn-primary min-h-0 px-3 py-1.5 text-sm" disabled={lock} onClick={() => input.current?.click()}>
          {busy ? '…' : shown ? (ar ? 'استبدال الصورة' : 'Replace image') : (ar ? 'ارفع صورة' : 'Upload image')}
        </button>
        {hasImage && <button type="button" className="btn-ghost min-h-0 px-3 py-1.5 text-sm" disabled={lock}
          onClick={() => void remove()}>{ar ? 'حذف الصورة' : 'Remove image'}</button>}
      </div>

      {busy && (
        <div className="space-y-1">
          <div role="progressbar" aria-valuetext={stageText} aria-label={ar ? 'تقدم الرفع' : 'Upload progress'}
            className="h-1.5 overflow-hidden rounded-full bg-white/10">
            <span className="block h-full w-1/3 animate-pulse rounded-full bg-gold-400" />
          </div>
          <p role="status" className="text-xs opacity-70">{stageText}</p>
        </div>
      )}
      {msg && <p role={msg.ok ? 'status' : 'alert'} className={`text-sm ${msg.ok ? 'text-teal-300' : 'text-danger'}`}>{msg.text}</p>}
    </div>
  )
}

export default CaseImageField
