import { describe, expect, it, vi } from 'vitest'
import { renderToString } from 'react-dom/server'

vi.mock('../lib/supabase', () => ({ supabase: { storage: { from: () => ({}) }, from: () => ({}) } }))
import { CaseImageField } from './CaseImageField'

const CASE = '11111111-1111-4111-8111-111111111111'
const URL_ = 'https://proj.supabase.co/storage/v1/object/public/detective-case-assets/cases/11111111-1111-4111-8111-111111111111/cover/abc.png'

const noop = async () => {}

describe('CaseImageField', () => {
  it('shows a bilingual empty state with an upload action', () => {
    const en = renderToString(<CaseImageField ar={false} caseId={CASE} kind="cover" label="Case cover" value={null} onPersist={noop} />)
    expect(en).toContain('Case cover')
    expect(en).toContain('Upload image')
    expect(en).toContain('No image yet')
    expect(en).toContain('up to 5 MB')
    expect(en).not.toContain('Remove image')
    expect(en).not.toContain('role="progressbar"')

    const ar = renderToString(<CaseImageField ar caseId={CASE} kind="cover" label="غلاف القضية" value={null} onPersist={noop} />)
    expect(ar).toContain('غلاف القضية')
    expect(ar).toContain('ارفع صورة')
    expect(ar).toContain('لسه مفيش صورة')
  })

  it('renders the preview and offers replace and remove once an image is set', () => {
    const html = renderToString(<CaseImageField ar={false} caseId={CASE} kind="scene" label="Scene 1 image" value={URL_} onPersist={noop} />)
    expect(html).toContain(`src="${URL_}"`)
    expect(html).toContain('Replace image')
    expect(html).toContain('Remove image')
    expect(html).toContain('Uploaded')
  })

  it('resolves a relative Detective media path from the site root in the admin preview', () => {
    const reference = 'media/detective/the-last-train-compartment-mwyz2dif/cover-10bddefe2f54.webp'
    const html = renderToString(<CaseImageField ar={false} caseId={CASE} kind="scene" label="Scene 1 image" value={reference} onPersist={noop} />)
    expect(html).toContain(`src="/${reference}"`)
    expect(html).not.toContain(`src="${reference}"`)
  })

  it('marks a required field and restricts the file picker to the bucket MIME types', () => {
    const html = renderToString(<CaseImageField ar={false} caseId={CASE} kind="scene" label="Scene image" value={null} onPersist={noop} required />)
    expect(html).toContain('Scene image *')
    expect(html).toContain('accept="image/png,image/jpeg,image/webp"')
    expect(html).toContain('type="file"')
  })

  it('disables every control while the field is locked', () => {
    const html = renderToString(<CaseImageField ar={false} caseId={CASE} kind="cover" label="Cover" value={URL_} disabled onPersist={noop} />)
    const buttons = html.match(/<button[^>]*>/g) ?? []
    const uploads = buttons.filter((b) => b.includes('btn-primary'))
    const removes = buttons.filter((b) => b.includes('btn-ghost'))
    expect(uploads.length).toBe(1)
    expect(removes.length).toBe(1)
    expect(uploads[0]).toContain('disabled')
    expect(removes[0]).toContain('disabled')
  })

  it('never renders a credential or a builder-only key', () => {
    const html = renderToString(<CaseImageField ar={false} caseId={CASE} kind="evidence" label="Clue" value={null} onPersist={noop} />)
    expect(html.toLowerCase()).not.toContain('service_role')
    expect(html).not.toContain('sbp_')
    expect(html).not.toContain('anon_key')
  })
})
