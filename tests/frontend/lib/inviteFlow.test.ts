import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'

describe('invitation confirmation flow', () => {
  const join = readFileSync('src/pages/Join.tsx', 'utf8')
  const callback = readFileSync('src/pages/AuthCallback.tsx', 'utf8')
  const supabase = readFileSync('src/lib/supabase.ts', 'utf8')
  const onboarding = readFileSync('src/pages/Onboarding.tsx', 'utf8')
  const login = readFileSync('src/pages/Login.tsx', 'utf8')
  const migration = readFileSync('supabase/migrations/20261229120000_invite_public_preview_rpc.sql', 'utf8')

  it('uses a privacy-minimized public preview and collects the invitee email directly', () => {
    expect(join).toContain("supabase.rpc('get_invite_public_info', { invite_token: inviteId })")
    expect(join).toContain('value={inviteEmail}')
    expect(join).toContain('email: inviteEmail.trim().toLowerCase()')
    expect(migration).toContain('GRANT EXECUTE ON FUNCTION public.get_invite_public_info(text) TO anon, authenticated')
    expect(migration).not.toMatch(/RETURNS TABLE[\\s\\S]*?email text/i)
  })

  it('does not persist invitation bearer tokens in browser storage', () => {
    expect(join).not.toContain('avenize_pending_invite')
    expect(join).not.toMatch(/localStorage\.(?:setItem|getItem|removeItem)/)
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
    expect(inviteBranch).toBeGreaterThan(-1)
    expect(inviteBranch).toBeLessThan(mfaGate)
    expect(callback).toContain('const inviteReturn = inviteToken && /^[A-Za-z0-9_-]{32,256}$/')
    expect(acceptCall).toBeGreaterThan(mfaGate)
    expect(refresh).toBeGreaterThan(acceptCall)
  })

  it('keeps invitation bearer tokens out of session storage during OAuth', () => {
    expect(login).toContain('getInviteTokenFromPostLoginDestination(requestedDestination)')
    expect(login).toContain('persistPendingPostLoginDestination(inviteToken ? null : requestedDestination)')
    expect(login).toContain('/auth/callback?token=')
    expect(supabase).toContain('getAvenizeAuthRedirect(credentials.options?.redirectTo)')
  })

  it('supports existing accounts with MFA before invite acceptance', () => {
    expect(join).toContain('getUserMfa(session)')
    expect(join).toContain('mfaRequired(mfa) && !isMfaVerified(session.user.id)')
    expect(join).toContain('supabase.rpc(\'accept_invite\'')
    expect(join).toContain('redirect=${encodeURIComponent(`/join/${inviteId}`)}')
  })

  it('uses auth metadata instead of stale persistent OAuth profile state', () => {
    expect(onboarding).not.toContain('avenize_oauth_pending')
    expect(onboarding).toContain('session?.user.user_metadata?.full_name')
  })
})
