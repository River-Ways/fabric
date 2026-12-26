import { Capacitor } from '@capacitor/core'
import { KeychainAccess, SecureStorage } from '@aparajita/capacitor-secure-storage'
import { createClient, type SupabaseClient } from '@supabase/supabase-js'
import { getCanonicalAuthRedirect } from './productionDomain'
import { trackSignUp } from './ga4'
import { checkPasswordCompromised, passwordSecurityMessage } from './passwordSecurity'

const supabaseUrl = import.meta.env.VITE_SUPABASE_URL as string
const supabaseAnonKey = import.meta.env.VITE_SUPABASE_ANON_KEY as string

// Native sessions are held in iOS Keychain / Android Keystore-backed storage.
// Web remains on Supabase's normal browser storage; the plugin's web fallback
// is intentionally never used for production browser sessions.
const nativeAuthStorage = Capacitor.isNativePlatform()
  ? (() => {
      let ready: Promise<void> | undefined
      const ensureReady = () => {
        if (!ready) {
          ready = (async () => {
            await SecureStorage.setKeyPrefix('avenize.auth.')
            await SecureStorage.setSynchronize(false)
            await SecureStorage.setDefaultKeychainAccess(KeychainAccess.whenUnlockedThisDeviceOnly)
          })().catch(error => {
            ready = undefined
            throw error
          })
        }
        return ready
      }
      const removeLegacyCopy = (key: string) => {
        try {
          if (typeof window !== 'undefined') window.localStorage.removeItem(key)
        } catch {
          // Secure storage remains authoritative if legacy cleanup is blocked.
        }
      }
      const readLegacyCopy = (key: string): string | null => {
        try {
          return typeof window !== 'undefined' ? window.localStorage.getItem(key) : null
        } catch {
          return null
        }
      }

      return {
        async getItem(key: string): Promise<string | null> {
          await ensureReady()
          const stored = await SecureStorage.getItem(key)
          if (stored !== null) {
            removeLegacyCopy(key)
            return stored
          }

          // Migrate an existing WebView session once, then erase the plaintext
          // copy. A secure-storage failure is fail-closed: never fall back.
          const legacy = readLegacyCopy(key)
          if (legacy !== null) {
            await SecureStorage.setItem(key, legacy)
            removeLegacyCopy(key)
          }
          return legacy
        },
        async setItem(key: string, value: string): Promise<void> {
          await ensureReady()
          await SecureStorage.setItem(key, value)
          removeLegacyCopy(key)
        },
        async removeItem(key: string): Promise<void> {
          await ensureReady()
          await SecureStorage.removeItem(key)
          removeLegacyCopy(key)
        },
      }
    })()
  : undefined

export const isSupabaseConfigured = Boolean(supabaseUrl && supabaseAnonKey)
if (!isSupabaseConfigured) {
  // eslint-disable-next-line no-console
  console.error(
    '[Avenize] Missing VITE_SUPABASE_URL / VITE_SUPABASE_ANON_KEY. ' +
      'The app will not connect. Copy .env.example to .env and fill it in.'
  )
}

export const supabase: SupabaseClient = createClient(
  supabaseUrl || 'https://placeholder.supabase.co',
  supabaseAnonKey || 'placeholder-anon-key',
  {
    auth: {
      flowType: 'pkce',
      detectSessionInUrl: false,
      persistSession: true,
      ...(nativeAuthStorage ? { storage: nativeAuthStorage } : {}),
      autoRefreshToken: true,
    },
    realtime: { params: { eventsPerSecond: 10 } },
    global: { headers: { 'X-Client-Info': 'avenize' } },
  }
)

export function getAvenizeAuthRedirect(): string {
  if (Capacitor.isNativePlatform()) return 'com.avenize.app://auth/callback'
  return getCanonicalAuthRedirect('/auth/callback')
}

const originalSignInWithOAuth = supabase.auth.signInWithOAuth.bind(supabase.auth)
supabase.auth.signInWithOAuth = (credentials) =>
  originalSignInWithOAuth({
    ...credentials,
    options: { ...credentials.options, redirectTo: getAvenizeAuthRedirect() },
  })

const originalSignUp = supabase.auth.signUp.bind(supabase.auth)
supabase.auth.signUp = async (credentials) => {
  const password = credentials.password
  if (password) {
    const passwordCheck = await checkPasswordCompromised(password)
    const passwordError = passwordSecurityMessage(passwordCheck)
    if (passwordError) {
      return {
        data: { user: null, session: null },
        error: {
          name: 'PasswordSecurityError',
          message: passwordError,
          status: 422,
          __isAuthError: true,
        } as never,
      }
    }
  }

  const result = await originalSignUp({
    ...credentials,
    options: { ...credentials.options, emailRedirectTo: getAvenizeAuthRedirect() },
  })
  if (!result.error && result.data.user) {
    const metadata = credentials.options?.data as Record<string, unknown> | undefined
    const method = metadata?.provider ?? 'email'
    trackSignUp(typeof method === 'string' ? method : 'email')
  }
  return result
}

const originalResend = supabase.auth.resend.bind(supabase.auth)
supabase.auth.resend = (credentials) => {
  if (credentials.type === 'sms' || credentials.type === 'phone_change') {
    return originalResend(credentials)
  }
  const emailCredentials = credentials as Extract<Parameters<typeof originalResend>[0], { type: 'signup' | 'email_change' }>
  return originalResend({
    ...emailCredentials,
    options: {
      ...emailCredentials.options,
      emailRedirectTo: getAvenizeAuthRedirect(),
    },
  } as Parameters<typeof originalResend>[0])
}
