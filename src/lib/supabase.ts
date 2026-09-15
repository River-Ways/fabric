import { createClient } from '@supabase/supabase-js'
import type { SupabaseClient } from '@supabase/supabase-js'
import { trackSignUp } from './analytics'

const supabaseUrl = import.meta.env.VITE_SUPABASE_URL as string
const supabaseAnonKey = import.meta.env.VITE_SUPABASE_ANON_KEY as string

export const supabase = createClient(supabaseUrl, supabaseAnonKey)

export function getCanonicalAuthRedirect(path = '/auth/callback') {
  const origin = window.location.origin
  return `${origin}${path}`
}

export function getAvenizeAuthRedirect() {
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
  const result = await originalSignUp({
    ...credentials,
    options: { ...credentials.options, emailRedirectTo: getAvenizeAuthRedirect() },
  })
  if (!result.error && result.data.user) {
    const metadata = credentials.options?.data as Record<string, unknown> | undefined
    const method = metadata?.provider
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
    options: { ...emailCredentials.options, emailRedirectTo: getAvenizeAuthRedirect() },
  })
}

export type { SupabaseClient }
