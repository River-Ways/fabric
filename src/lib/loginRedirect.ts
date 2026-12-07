import type { MembershipState } from './AuthContext'

const PENDING_REDIRECT_KEY = 'avenize_post_login_redirect'
const PENDING_REDIRECT_TTL_MS = 10 * 60 * 1000

type RedirectStorage = Pick<Storage, 'getItem' | 'setItem' | 'removeItem'>

export function isSafePostLoginDestination(redirect: string | null | undefined): redirect is string {
  if (!redirect || redirect.includes('\\')) return false
  if (redirect.startsWith('/app/')) return !redirect.includes('//')
  return /^\/upgrade(?:\?.*)?$/.test(redirect)
}

/**
 * Resolve a post-login destination without permitting external redirects.
 * The upgrade route is public and intentionally outside /app, but its query
 * preserves the plan/billing/currency selected before authentication.
 */
export function resolvePostLoginDestination(
  redirect: string | null | undefined,
  state: MembershipState,
): string {
  if (state === 'deactivated') return '/app'
  if (state === 'onboarding_required') {
    if (redirect && /^\/upgrade(?:\?.*)?$/.test(redirect) && !redirect.includes('\\')) {
      return `/onboarding?returnTo=${encodeURIComponent(redirect)}`
    }
    return '/onboarding'
  }
  if (state === 'member' && isSafePostLoginDestination(redirect)) return redirect
  return '/app'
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


const PENDING_INVITE_KEY = 'avenize_pending_invite_token'
const PENDING_INVITE_TTL_MS = 10 * 60 * 1000

/** Keep an invitation token only in this tab while an MFA challenge is completed. */
export function persistPendingInviteToken(
  token: string | null | undefined,
  storage?: RedirectStorage,
  now = Date.now(),
): void {
  try {
    const targetStorage = storage ?? window.sessionStorage
    if (!token || token.trim().length < 32 || token.length > 512) {
      targetStorage.removeItem(PENDING_INVITE_KEY)
      return
    }
    targetStorage.setItem(PENDING_INVITE_KEY, JSON.stringify({ token, createdAt: now }))
  } catch {
    // MFA and sign-in must remain usable when browser storage is unavailable.
  }
}

/** Consume a pending invite once, rejecting malformed or expired session data. */
export function consumePendingInviteToken(
  storage?: RedirectStorage,
  now = Date.now(),
): string | null {
  let targetStorage: RedirectStorage | undefined = storage
  try {
    targetStorage = storage ?? window.sessionStorage
    const raw = targetStorage.getItem(PENDING_INVITE_KEY)
    targetStorage.removeItem(PENDING_INVITE_KEY)
    if (!raw) return null
    const pending = JSON.parse(raw) as { token?: unknown; createdAt?: unknown }
    if (typeof pending.createdAt !== 'number' || now - pending.createdAt < 0 || now - pending.createdAt > PENDING_INVITE_TTL_MS) return null
    return typeof pending.token === 'string' && pending.token.trim().length >= 32 && pending.token.length <= 512
      ? pending.token
      : null
  } catch {
    try { targetStorage?.removeItem(PENDING_INVITE_KEY) } catch { /* storage unavailable */ }
    return null
  }
}
