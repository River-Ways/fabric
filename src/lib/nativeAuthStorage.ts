export interface NativeSecureStore {
  getItem(key: string): Promise<string | null>
  setItem(key: string, value: string): Promise<void>
  removeItem(key: string): Promise<void>
}

export interface LegacySessionStore {
  getItem(key: string): string | null
  removeItem(key: string): void
}

/**
 * Supabase Auth storage backed by the platform secure store.
 * Legacy WebView storage is read only for one-time migration and erased after
 * a successful secure write. Secure-store failures never fall back to plaintext.
 */
export function createNativeAuthStorage(
  secure: NativeSecureStore,
  legacy: LegacySessionStore,
  initialize: () => Promise<void>,
) {
  let ready: Promise<void> | undefined
  const ensureReady = () => {
    if (!ready) {
      ready = initialize().catch(error => {
        ready = undefined
        throw error
      })
    }
    return ready
  }

  const clearLegacy = (key: string) => {
    try {
      legacy.removeItem(key)
    } catch {
      // The secure value remains authoritative if cleanup is blocked.
    }
  }

  return {
    async getItem(key: string): Promise<string | null> {
      await ensureReady()
      const stored = await secure.getItem(key)
      if (stored !== null) {
        clearLegacy(key)
        return stored
      }

      let oldValue: string | null = null
      try {
        oldValue = legacy.getItem(key)
      } catch {
        return null
      }
      if (oldValue !== null) {
        await secure.setItem(key, oldValue)
        clearLegacy(key)
      }
      return oldValue
    },
    async setItem(key: string, value: string): Promise<void> {
      await ensureReady()
      await secure.setItem(key, value)
      clearLegacy(key)
    },
    async removeItem(key: string): Promise<void> {
      await ensureReady()
      await secure.removeItem(key)
      clearLegacy(key)
    },
  }
}
