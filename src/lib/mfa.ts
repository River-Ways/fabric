import type { Session } from '@supabase/supabase-js'
import { supabase } from './supabase'

export type NativeMfaFactor = {
  id: string
  friendly_name?: string | null
  status: string
  created_at?: string
}

export type NativeMfaChallenge = {
  factorId: string
  challengeId: string
  friendlyName?: string | null
}

export type NativeMfaState = {
  currentLevel: 'aal1' | 'aal2'
  nextLevel: 'aal1' | 'aal2'
  verifiedFactors: NativeMfaFactor[]
  hasVerifiedFactor: boolean
  requiresChallenge: boolean
}

export async function getNativeMfaState(): Promise<NativeMfaState> {
  const [{ data: assurance, error: assuranceError }, { data: factors, error: factorsError }] =
    await Promise.all([
      supabase.auth.mfa.getAuthenticatorAssuranceLevel(),
      supabase.auth.mfa.listFactors(),
    ])

  if (assuranceError) throw assuranceError
  if (factorsError) throw factorsError

  const verifiedFactors = ((factors?.totp ?? []) as NativeMfaFactor[])
    .filter((factor) => factor.status === 'verified')

  const currentLevel = assurance?.currentLevel === 'aal2' ? 'aal2' : 'aal1'
  const nextLevel = assurance?.nextLevel === 'aal2' ? 'aal2' : 'aal1'

  return {
    currentLevel,
    nextLevel,
    verifiedFactors,
    hasVerifiedFactor: verifiedFactors.length > 0,
    requiresChallenge: verifiedFactors.length > 0 && nextLevel === 'aal2' && currentLevel !== 'aal2',
  }
}

export async function getUserMfaStrict(session: Session | null): Promise<NativeMfaState> {
  if (!session?.user?.id) {
    return {
      currentLevel: 'aal1',
      nextLevel: 'aal1',
      verifiedFactors: [],
      hasVerifiedFactor: false,
      requiresChallenge: false,
    }
  }

  const { data, error } = await supabase.auth.getSession()
  if (error) throw error
  if (data.session?.user.id !== session.user.id) {
    throw new Error('The active session changed while checking multi-factor authentication.')
  }

  return getNativeMfaState()
}

export async function getUserMfa(session: Session | null): Promise<NativeMfaState> {
  return getUserMfaStrict(session)
}

export function mfaRequired(state: NativeMfaState | null): boolean {
  return !!state?.requiresChallenge
}

export async function createNativeMfaChallenge(): Promise<NativeMfaChallenge | null> {
  const state = await getNativeMfaState()
  if (!state.requiresChallenge) return null

  const factor = state.verifiedFactors[0]
  const { data, error } = await supabase.auth.mfa.challenge({ factorId: factor.id })
  if (error) throw error

  return {
    factorId: factor.id,
    challengeId: data.id,
    friendlyName: factor.friendly_name,
  }
}

export async function verifyNativeMfaChallenge(
  challenge: NativeMfaChallenge,
  code: string,
): Promise<void> {
  const { error } = await supabase.auth.mfa.verify({
    factorId: challenge.factorId,
    challengeId: challenge.challengeId,
    code: code.trim(),
  })
  if (error) throw error

  const state = await getNativeMfaState()
  if (state.currentLevel !== 'aal2') {
    throw new Error('The authenticator was verified, but the session did not reach the required assurance level.')
  }
}

// Compatibility with the auth sign-out path. Verification is represented only
// by Supabase's signed AAL2 session, never by browser storage.
export function clearMfaVerified(_userId?: string): void {
  // Intentionally empty.
}

// Legacy hashing helper retained only for existing historical data tooling.
// It is not used to verify authentication or authorize access.
export async function hashBackupCode(code: string): Promise<string> {
  const data = new TextEncoder().encode(code.trim().toLowerCase())
  const digest = await crypto.subtle.digest('SHA-256', data)
  return Array.from(new Uint8Array(digest)).map((byte) => byte.toString(16).padStart(2, '0')).join('')
}
