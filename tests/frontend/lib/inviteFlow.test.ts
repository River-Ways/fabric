import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'

describe('invitation confirmation flow', () => {
  const join = readFileSync('src/pages/Join.tsx', 'utf8')
  const callback = readFileSync('src/pages/AuthCallback.tsx', 'utf8')
  const supabase = readFileSync('src/lib/supabase.ts', 'utf8')
  const onboarding = readFileSync('src/pages/Onboarding.tsx', 'utf8')

  it('does not persist invitation bearer tokens in browser storage', () => {
    expect(join).not.toContain('avenize_pending_invite')
    expect(join).not.toMatch(/localStorage\\.(?:setItem|getItem|removeItem)/)
  })

  it('preserves the invite token only through the validated canonical signup callback', () => {
    expect(supabase).toContain('preserveValidatedInviteToken(canonical, requestedRedirect, window.location.origin)')
    expect(supabase).toContain('getAvenizeAuthRedirect(credentials.options?.emailRedirectTo)')
  })

  it('accepts an invitation after the callback MFA gate and refreshes membership', () => {
    const mfaGate = callback.indexOf('if (mfaRequired(mfa)')
    const inviteBranch = callback.indexOf("const inviteToken = searchParams.get('token')")
    const acceptCall = callback.indexOf("supabase.rpc('accept_invite'")
    const refresh = callback.indexOf('const acceptedMembership = await refreshStaff()')
    expect(mfaGate).toBeGreaterThan(-1)
    expect(inviteBranch).toBeGreaterThan(mfaGate)
    expect(acceptCall).toBeGreaterThan(inviteBranch)
    expect(refresh).toBeGreaterThan(acceptCall)
  })

  it('uses auth metadata instead of stale persistent OAuth profile state', () => {
    expect(onboarding).not.toContain('avenize_oauth_pending')
    expect(onboarding).toContain('session?.user.user_metadata?.full_name')
  })
})
