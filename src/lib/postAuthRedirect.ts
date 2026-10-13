const POST_AUTH_REDIRECT_KEY = 'avenize_post_auth_redirect'

/** Only accept internal destinations that are part of the authenticated journey. */
export function isSafePostAuthRedirect(value: string | null | undefined): value is string {
  if (!value || !value.startsWith('/') || value.startsWith('//') || value.includes('\\')) return false
  return value === '/upgrade' || value.startsWith('/upgrade?') || value.startsWith('/app/')
}

export function rememberPostAuthRedirect(value: string | null | undefined): void {
  if (typeof window === 'undefined' || !isSafePostAuthRedirect(value)) return
  try { window.localStorage.setItem(POST_AUTH_REDIRECT_KEY, value) } catch { /* private browsing may disable storage */ }
}

export function clearPostAuthRedirect(): void {
  if (typeof window === 'undefined') return
  try { window.localStorage.removeItem(POST_AUTH_REDIRECT_KEY) } catch { /* best effort */ }
}

export function consumePostAuthRedirect(fallback = '/app'): string {
  if (typeof window === 'undefined') return fallback
  try {
    const value = window.localStorage.getItem(POST_AUTH_REDIRECT_KEY)
    window.localStorage.removeItem(POST_AUTH_REDIRECT_KEY)
    return isSafePostAuthRedirect(value) ? value : fallback
  } catch {
    return fallback
  }
}
