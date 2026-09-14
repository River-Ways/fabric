const LEGACY_TRANSIENT_KEYS = new Set([
  'avenize_pending_business',
  'avenize_oauth_pending',
])

const MAX_AGE_MS = 10 * 60 * 1000

type Envelope = {
  expiresAt: number
  value: string
}

function sessionSet(key: string, value: string) {
  const envelope: Envelope = { expiresAt: Date.now() + MAX_AGE_MS, value }
  sessionStorage.setItem(key, JSON.stringify(envelope))
}

function sessionGet(key: string): string | null {
  const raw = sessionStorage.getItem(key)
  if (!raw) return null
  try {
    const envelope = JSON.parse(raw) as Partial<Envelope>
    if (typeof envelope.expiresAt !== 'number' || envelope.expiresAt <= Date.now() || typeof envelope.value !== 'string') {
      sessionStorage.removeItem(key)
      return null
    }
    return envelope.value
  } catch {
    sessionStorage.removeItem(key)
    return null
  }
}

/**
 * Compatibility guard for application-owned legacy onboarding state.
 * Authentication storage is intentionally untouched: Supabase owns its auth
 * persistence and is not routed through this shim.
 *
 * These values are transient onboarding metadata, never credentials. The shim
 * moves them out of persistent localStorage and gives them a hard ten-minute
 * lifetime. Existing callers can continue using localStorage during migration.
 */
export function installBrowserStorageSecurity() {
  if (typeof window === 'undefined' || typeof localStorage === 'undefined' || typeof sessionStorage === 'undefined') return
  const marker = '__avenize_browser_storage_security_v1'
  if ((window as Window & { [marker]?: boolean })[marker]) return
  ;(window as Window & { [marker]?: boolean })[marker] = true

  for (const key of LEGACY_TRANSIENT_KEYS) {
    const legacy = localStorage.getItem(key)
    if (legacy && !sessionGet(key)) {
      try {
        sessionSet(key, legacy)
      } catch {
        // If sessionStorage is unavailable, do not copy sensitive state again.
      }
    }
    if (legacy) localStorage.removeItem(key)
  }

  const storage = Storage.prototype
  const nativeSetItem = storage.setItem
  const nativeGetItem = storage.getItem
  const nativeRemoveItem = storage.removeItem

  storage.setItem = function (key: string, value: string) {
    if (this === localStorage && LEGACY_TRANSIENT_KEYS.has(key)) {
      sessionSet(key, value)
      return
    }
    return nativeSetItem.call(this, key, value)
  }

  storage.getItem = function (key: string) {
    if (this === localStorage && LEGACY_TRANSIENT_KEYS.has(key)) return sessionGet(key)
    return nativeGetItem.call(this, key)
  }

  storage.removeItem = function (key: string) {
    if (this === localStorage && LEGACY_TRANSIENT_KEYS.has(key)) {
      sessionStorage.removeItem(key)
      return
    }
    return nativeRemoveItem.call(this, key)
  }
}
