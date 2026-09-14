const LEGACY_TRANSIENT_KEYS = new Set([
  'avenize_pending_business',
  'avenize_oauth_pending',
])

/**
 * Remove legacy onboarding identity/business state from browser persistence.
 * New signup and OAuth flows carry the required fields in Supabase user
 * metadata, so there is no reason to copy PII into localStorage or
 * sessionStorage. This cleanup also removes values written by older builds.
 */
export function installBrowserStorageSecurity() {
  if (typeof window === 'undefined' || typeof localStorage === 'undefined') return
  const marker = '__avenize_browser_storage_security_v2'
  if ((window as Window & { [marker]?: boolean })[marker]) return
  ;(window as Window & { [marker]?: boolean })[marker] = true

  for (const key of LEGACY_TRANSIENT_KEYS) {
    try {
      localStorage.removeItem(key)
    } catch {
      // Storage can be unavailable in privacy-restricted browser contexts.
    }
    try {
      window.sessionStorage?.removeItem(key)
    } catch {
      // Best-effort cleanup only.
    }
  }
}
