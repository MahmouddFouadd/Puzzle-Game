/**
 * Navigation target validation.
 *
 * Defence in depth for GHSA-wrjc-x8rr-h8h6 (react-router open redirect via a
 * backslash that turns a relative target into a protocol-relative URL). The
 * router is pinned to a patched release, but route targets are frequently
 * built from server-supplied identifiers, so every programmatic navigation
 * goes through this guard: only same-origin absolute paths are allowed.
 */

export type NavOptions = { replace?: boolean; state?: unknown }
export type NavigateFn = (to: string, options?: NavOptions) => void

const CONTROL_OR_BACKSLASH = /[\\\u0000-\u001f\u007f]/

/** True only for a plain same-origin path such as `/detective/session/abc`. */
export function isSafeInternalPath(to: unknown): to is string {
  if (typeof to !== 'string' || to.length === 0) return false
  // Reject leading/trailing whitespace rather than silently trimming it.
  if (to.trim() !== to) return false
  // Must be origin-relative. This rejects `https://evil.com`, `javascript:`,
  // `mailto:`, `data:` and bare relative segments.
  if (!to.startsWith('/')) return false
  // `//host` and `/\host` are protocol-relative or path-normalised to a host.
  if (to.startsWith('//')) return false
  if (CONTROL_OR_BACKSLASH.test(to)) return false
  // No empty segment anywhere: `/a//b` is normalised inconsistently by browsers.
  if (to.includes('//')) return false
  return true
}

/**
 * Navigates only when the target is a safe internal path.
 * Returns true when the target was accepted, false when the fallback was used.
 */
export function safeNav(navigate: NavigateFn, to: unknown, options?: NavOptions, fallback = '/'): boolean {
  if (isSafeInternalPath(to)) {
    navigate(to, options)
    return true
  }
  navigate(fallback, { replace: true })
  return false
}
