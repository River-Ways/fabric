import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'

describe('email-confirmed invitation acceptance contract', () => {
  const join = readFileSync('src/pages/Join.tsx', 'utf8')
  const callback = readFileSync('src/pages/AuthCallback.tsx', 'utf8')
  const login = readFileSync('src/pages/Login.tsx', 'utf8')
  const onboarding = readFileSync('src/pages/Onboarding.tsx', 'utf8')

  it('carries the invite token through the confirmation callback without browser storage', () => {
    expect(join).toContain('emailRedirectTo: `${window.location.origin}/auth/callback?token=${inviteId}`')
    expect(join).not.toContain('avenize_pending_invite')
    expect(join).not.toContain('localStorage.setItem(')
  })

  it('does not persist legacy OAuth onboarding profile state in localStorage', () => {
    expect(onboarding).not.toContain('avenize_oauth_pending')
    expect(onboarding).not.toContain("localStorage.getItem('avenize_oauth_pending'")
    expect(onboarding).toContain('metadata?.full_name || metadata?.name')
  })

  it('does not reject a confirmed invitee merely because membership is not created yet', () => {
    expect(callback).toContain("membership === 'anonymous' && !activeSession")
    expect(callback).toContain("const inviteToken = searchParams.get('token')")
  })

  it('accepts only with an authenticated session through the server RPC', () => {
    expect(callback).toContain('if (inviteToken && activeSession)')
    expect(callback).toContain("supabase.rpc('accept_invite'")
    expect(callback).toContain('p_token: inviteToken')
    expect(callback).toContain('await refreshStaff()')
  })

  it('removes the one-time token from browser history after server evaluation', () => {
    const rpcIndex = callback.indexOf("await supabase.rpc('accept_invite'")
    const historyIndex = callback.indexOf('window.history.replaceState', rpcIndex)
    expect(rpcIndex).toBeGreaterThan(-1)
    expect(historyIndex).toBeGreaterThan(rpcIndex)
  })
  it('preserves an invitation across MFA without persistent browser storage', () => {
    expect(callback).toContain("const inviteToken = searchParams.get('token')")
    expect(callback).toContain("invite_token=${encodeURIComponent(inviteToken)}")
    expect(login).toContain("searchParams.get('invite_token')")
    expect(login).toContain("navigate(`/auth/callback?token=${encodeURIComponent(pendingInviteToken)}`")
    expect(login).toContain("window.history.replaceState")
    expect(login).not.toContain('localStorage.setItem(')
    expect(login).not.toContain('sessionStorage.setItem(')
  })

  it('keeps pre-signup context tab-scoped rather than in persistent localStorage', () => {
    expect(onboarding).toContain("sessionStorage.getItem('avenize_pre_signup')")
    expect(onboarding).toContain("sessionStorage.removeItem('avenize_pre_signup')")
    expect(onboarding).not.toContain("localStorage.getItem('avenize_pre_signup')")
    expect(callback).toContain("sessionStorage.getItem('avenize_pre_signup')")
    expect(callback).not.toContain("localStorage.getItem('avenize_pre_signup')")
  })

})
