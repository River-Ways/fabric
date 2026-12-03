import { Capacitor } from '@capacitor/core'
import { createClient, type SupabaseClient } from '@supabase/supabase-js'
import { getCanonicalAuthRedirect } from './productionDomain'
import { trackSignUp } from './ga4'
import { checkPasswordCompromised, passwordSecurityMessage } from './passwordSecurity'

const supabaseUrl = import.meta.env.VITE_SUPABASE_URL as string
const supabaseAnonKey = import.meta.env.VITE_SUPABASE_ANON_KEY as string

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


function getAvenizeSignupRedirect(requestedRedirect?: string): string {
  const canonical = getAvenizeAuthRedirect()
  if (!requestedRedirect || typeof window === 'undefined' || Capacitor.isNativePlatform()) return canonical

  try {
    const requested = new URL(requestedRedirect, window.location.origin)
    if (requested.pathname !== '/auth/callback') return canonical
    const token = requested.searchParams.get('token')
    if (!token || !/^[A-Za-z0-9_-]{32,256}$/.test(token)) return canonical

    // Preserve only the opaque invitation token, never the caller's origin
    // or arbitrary query parameters. The redirect host remains canonical.
    const redirect = new URL(canonical)
    redirect.searchParams.set('token', token)
    return redirect.toString()
  } catch {
    return canonical
  }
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
    options: { ...credentials.options, emailRedirectTo: getAvenizeSignupRedirect(credentials.options?.emailRedirectTo) },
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
