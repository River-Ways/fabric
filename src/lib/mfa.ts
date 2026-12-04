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

export async function getNativeMfaState() {
  const [{ data: assurance, error: assuranceError }, { data: factors, error: factorsError }] =
    await Promise.all([
      supabase.auth.mfa.getAuthenticatorAssuranceLevel(),
      supabase.auth.mfa.listFactors(),
    ])

  if (assuranceError) throw assuranceError
  if (factorsError) throw factorsError

  const verifiedFactors = ((factors?.totp ?? []) as NativeMfaFactor[])
    .filter((factor) => factor.status === 'verified')

  return {
    currentLevel: assurance?.currentLevel ?? 'aal1',
    nextLevel: assurance?.nextLevel ?? 'aal1',
    verifiedFactors,
    hasVerifiedFactor: verifiedFactors.length > 0,
    requiresChallenge: verifiedFactors.length > 0
      && assurance?.nextLevel === 'aal2'
      && assurance?.currentLevel !== 'aal2',
  }
}

export async function createNativeMfaChallenge(): Promise<NativeMfaChallenge | null> {
  const state = await getNativeMfaState()
  if (!state.hasVerifiedFactor || state.currentLevel === 'aal2') return null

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

  const { data: assurance, error: assuranceError } =
    await supabase.auth.mfa.getAuthenticatorAssuranceLevel()
  if (assuranceError) throw assuranceError
  if (assurance?.currentLevel !== 'aal2') {
    throw new Error('The authenticator was verified, but the session did not reach the required assurance level.')
  }
}

// Kept as a compatibility no-op for the auth sign-out path. MFA verification
// is now represented by Supabase's signed AAL2 session, never browser storage.
export function clearMfaVerified(): void {
  // Intentionally empty.
}
