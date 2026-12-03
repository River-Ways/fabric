import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'

describe('invitation and owner onboarding security contract', () => {
  const join = readFileSync('src/pages/Join.tsx', 'utf8')
  const callback = readFileSync('src/pages/AuthCallback.tsx', 'utf8')
  const onboarding = readFileSync('src/pages/Onboarding.tsx', 'utf8')
  const redirect = readFileSync('src/lib/loginRedirect.ts', 'utf8')
  const mfa = readFileSync('src/lib/mfa.ts', 'utf8')
  const app = readFileSync('src/App.tsx', 'utf8')

  it('never performs invite metadata lookup before authentication', () => {
    expect(join).not.toContain("supabase.rpc('get_invite_info'")
    expect(join).toContain('validInviteToken')
    expect(join).not.toContain('useEffect(')
  })

  it('requires explicit acceptance and a fail-closed MFA lookup', () => {
    expect(join).toContain('Accept invitation')
    expect(join).toContain('getUserMfaStrict(activeSession)')
    expect(callback).toContain('getUserMfaStrict(activeSession)')
    expect(callback).toContain('We could not verify your security settings.')
    expect(callback).not.toContain('getUserMfa(activeSession)')
    expect(join).toContain("supabase.rpc('accept_invite'")
    expect(mfa).toContain('export async function getUserMfaStrict')
    expect(mfa).toContain('if (error) throw error')
  })

  it('fails closed in the app-wide MFA gate when the MFA lookup fails', () => {
    expect(app).toContain('getUserMfaStrict(session)')
    expect(app).not.toContain('getUserMfa(session)')
    expect(app).toContain('setVerificationError(true)')
    expect(app).toContain('role="alert"')
    expect(app).toContain('The app is blocked until verification succeeds.')
  })

  it('does not consume an invitation in the email confirmation callback', () => {
    expect(callback).toContain("const inviteToken = searchParams.get('token')")
    expect(callback).toContain("membership === 'anonymous' && (exchangedSession || session)")
    expect(callback).toContain('navigate(`/join/${encodeURIComponent(inviteToken)}`')
    expect(callback).not.toContain("supabase.rpc('accept_invite'")
  })

  it('preserves an invite destination through password and OAuth sign-in', () => {
    expect(redirect).toContain('join')
    expect(redirect).toContain('32,256')
    expect(redirect).toContain('return redirect')
    expect(callback).toContain('isInviteRedirect')
    expect(callback).toContain('inviteRedirect')
    expect(callback).toContain('navigate(onboardingDestination')
  })

  it('routes every new owner through the guided wizard, not callback-side business creation', () => {
    expect(callback).not.toContain('createBusinessAndOwner')
    expect(callback).toContain("navigate(onboardingDestination, { replace: true })")
    expect(onboarding).toContain('metadataBusinessName')
    expect(onboarding).toContain('createBusinessAndOwner')
  })

  it('carries the one-time invite token to confirmation without browser storage', () => {
    expect(join).toContain('emailRedirectTo: `${window.location.origin}/auth/callback?token=${encodeURIComponent(inviteId)}`')
    expect(join).not.toContain('localStorage.setItem(')
    expect(join).not.toContain('avenize_pending_invite')
  })
})
