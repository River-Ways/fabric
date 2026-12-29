import type { MembershipState } from './AuthContext'

const PENDING_REDIRECT_KEY = 'avenize_post_login_redirect'
const PENDING_REDIRECT_TTL_MS = 10 * 60 * 1000

type RedirectStorage = Pick<Storage, 'getItem' | 'setItem' | 'removeItem'>

export function isSafePostLoginDestination(redirect: string | null | undefined): redirect is string {
  if (!redirect || redirect.includes('\\')) return false
  if (redirect.startsWith('/app/')) return !redirect.includes('//')
  if (/^\/join\/[A-Za-z0-9_-]{32,256}$/.test(redirect)) return true
  return /^\/upgrade(?:\?.*)?$/.test(redirect)
}

/**
 * Resolve a post-login destination without permitting external redirects.
 * Checkout and validated invitation routes are public and intentionally outside
 * /app; only their narrowly allowlisted paths can survive authentication.
 */
export function resolvePostLoginDestination(
  redirect: string | null | undefined,
  state: MembershipState,
): string {
  if (state === 'deactivated') return '/app'
  if (redirect && /^\/join\/[A-Za-z0-9_-]{32,256}$/.test(redirect)) return redirect
  if (state === 'onboarding_required') {
    if (redirect && /^\/upgrade(?:\?.*)?$/.test(redirect) && !redirect.includes('\\')) {
      return `/onboarding?returnTo=${encodeURIComponent(redirect)}`
    }
    return '/onboarding'
  }
  if (state === 'member' && isSafePostLoginDestination(redirect)) return redirect
  return '/app'
}

/** Extract an invite token from the one allowed internal invitation return path. */
export function getInviteTokenFromPostLoginDestination(redirect: string | null | undefined): string | null {
  if (!redirect) return null
  const match = /^\\/join\\/([A-Za-z0-9_-]{32,256})$/.exec(redirect)
  return match?.[1] ?? null
}

export function persistPendingPostLoginDestination(
  redirect: string | null | undefined,
  storage?: RedirectStorage,
  now = Date.now(),
): void {
  try {
    const targetStorage = storage ?? window.sessionStorage
    if (!isSafePostLoginDestination(redirect)) {
      targetStorage.removeItem(PENDING_REDIRECT_KEY)
      return
    }
    targetStorage.setItem(PENDING_REDIRECT_KEY, JSON.stringify({ destination: redirect, createdAt: now }))
  } catch {
    // Storage can be disabled by browser privacy settings; auth must still work.
  }
}

export function consumePendingPostLoginDestination(
  storage?: RedirectStorage,
  now = Date.now(),
): string | null {
  let pending: unknown
  let targetStorage: RedirectStorage | undefined = storage
  try {
    targetStorage = storage ?? window.sessionStorage
    const raw = targetStorage.getItem(PENDING_REDIRECT_KEY)
    targetStorage.removeItem(PENDING_REDIRECT_KEY)
    if (!raw) return null
    pending = JSON.parse(raw)
  } catch {
    try { targetStorage?.removeItem(PENDING_REDIRECT_KEY) } catch { /* storage unavailable */ }
    return null
  }

  if (!pending || typeof pending !== 'object') return null
  const value = pending as { destination?: unknown; createdAt?: unknown }
  if (typeof value.createdAt !== 'number' || now - value.createdAt < 0 || now - value.createdAt > PENDING_REDIRECT_TTL_MS) return null
  return isSafePostLoginDestination(typeof value.destination === 'string' ? value.destination : null)
    ? value.destination as string
    : null
}
