// Canonical production origin resolution.
//
// AUTH SAFETY (P0): PKCE (Supabase `flowType: 'pkce'`) stores the code verifier
// in the localStorage of the origin that STARTS the sign-in. Moving the OAuth
// callback to a different host therefore breaks the exchange with
// "PKCE code verifier not found in storage". The app is served on both
// `avenize.com` (marketing) and `app.avenize.com`, so an auth callback MUST
// return to the origin the flow started on. Never hardcode a cross-host
// redirect for auth.

const APP_PRODUCTION_ORIGIN = 'https://app.avenize.com'
const DEV_FALLBACK_ORIGIN = 'http://localhost:5173'

function normalizeOrigin(value: string): string {
  return value.trim().replace(/\/+$/, '')
}

/**
 * Resolve the origin an auth callback must return to.
 *
 * Priority:
 *  1. the origin the app is actually running on (same-origin round trip — the
 *     only value that guarantees the PKCE verifier is readable);
 *  2. an explicitly configured site URL;
 *  3. a safe production/dev fallback.
 *
 * Never returns the marketing host for an auth flow and never throws.
 */
export function resolveAuthRedirectOrigin(
  runtimeOrigin: string | undefined | null,
  configuredSiteUrl: string | undefined | null,
  isProd: boolean,
): string {
  const runtime = normalizeOrigin(String(runtimeOrigin ?? ''))
  if (runtime) return runtime

  const configured = normalizeOrigin(String(configuredSiteUrl ?? ''))
  if (configured) return configured

  return isProd ? APP_PRODUCTION_ORIGIN : DEV_FALLBACK_ORIGIN
}

export function getCanonicalProductionOrigin(): string {
  const runtimeOrigin = typeof window !== 'undefined' ? window.location.origin : ''
  return resolveAuthRedirectOrigin(
    runtimeOrigin,
    import.meta.env.VITE_SITE_URL,
    Boolean(import.meta.env.PROD),
  )
}

export function getCanonicalAuthRedirect(path = '/auth/callback'): string {
  const normalizedPath = path.startsWith('/') ? path : `/${path}`
  return `${getCanonicalProductionOrigin()}${normalizedPath}`
}


/**
 * Carry an invitation bearer token through the canonical same-origin auth
 * callback without accepting an arbitrary redirect or forwarding other query
 * parameters. The token is intentionally kept in the callback URL only; callers
 * must consume it once and must not persist it in browser storage.
 */
export function preserveValidatedInviteToken(
  canonicalRedirect: string,
  requestedRedirect: string | undefined,
  currentOrigin: string,
): string {
  if (!requestedRedirect) return canonicalRedirect

  try {
    const canonical = new URL(canonicalRedirect)
    const requested = new URL(requestedRedirect, currentOrigin)
    const isWebCallback = canonical.pathname === '/auth/callback'
    const isNativeCallback = canonical.protocol === 'com.avenize.app:' && canonical.hostname === 'auth' && canonical.pathname === '/callback'
    if (!isWebCallback && !isNativeCallback) return canonicalRedirect
    if (requested.origin !== currentOrigin || requested.pathname !== '/auth/callback') return canonicalRedirect

    const token = requested.searchParams.get('token')
    if (!token || token.length > 256 || !/^[A-Za-z0-9_-]+$/.test(token)) return canonicalRedirect

    canonical.search = ''
    canonical.searchParams.set('token', token)
    return canonical.toString()
  } catch {
    return canonicalRedirect
  }
}
