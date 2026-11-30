import { useEffect, useState } from 'react'

type DetectivePortraitProps = {
  src?: string | null
  name: string
  className: string
}

const initials = (name: string) => name.trim().split(/\s+/).map((part) => part[0]).filter(Boolean).slice(0, 2).join('').toLocaleUpperCase()

/** Portrait with a stable initials fallback for missing paths and failed image requests. */
export function DetectivePortrait({ src, name, className }: DetectivePortraitProps) {
  const [failed, setFailed] = useState(false)
  useEffect(() => setFailed(false), [src])

  if (src && !failed) {
    return <img src={src} alt="" className={className} loading="lazy" onError={() => setFailed(true)} />
  }
  return <span className={`${className} grid shrink-0 place-items-center bg-[#14233a] font-display font-bold text-[#f5c46b]`} aria-hidden="true">
    {initials(name) || '👤'}
  </span>
}
