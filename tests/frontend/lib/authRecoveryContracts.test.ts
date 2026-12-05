import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'

const mfa = readFileSync('src/lib/mfa.ts', 'utf8')
const app = readFileSync('src/App.tsx', 'utf8')
const callback = readFileSync('src/pages/AuthCallback.tsx', 'utf8')
const join = readFileSync('src/pages/Join.tsx', 'utf8')
const forgotPassword = readFileSync('src/pages/ForgotPassword.tsx', 'utf8')
const updatePassword = readFileSync('src/pages/UpdatePassword.tsx', 'utf8')
const onboardingLib = readFileSync('src/lib/onboarding.ts', 'utf8')
const signup = readFileSync('src/pages/Signup.tsx', 'utf8')
const onboardingPage = readFileSync('src/pages/Onboarding.tsx', 'utf8')
const authCallback = readFileSync('src/pages/AuthCallback.tsx', 'utf8')
const login = readFileSync('src/pages/Login.tsx', 'utf8')

describe('authentication recovery and invitation contracts', () => {
  it('does not interpret an MFA lookup error as MFA being disabled', () => {
    expect(mfa).toMatch(/if \(error\)[\s\S]*throw error/)
  })

  it('blocks protected app access when the MFA status cannot be verified', () => {
    expect(app).toMatch(/MFA gate could not verify[\s\S]*setBlocked\(true\)/)
  })

  it('accepts a pending invite only through the authoritative server RPC after MFA', () => {
    const mfaGate = callback.indexOf('const mfa = await getUserMfa(activeSession)')
    const invitation = callback.indexOf("supabase.rpc('accept_invite'")
    const redirectConsume = callback.indexOf('consumePendingPostLoginDestination()')
    expect(mfaGate).toBeGreaterThan(-1)
    expect(invitation).toBeGreaterThan(mfaGate)
    expect(redirectConsume).toBeGreaterThan(mfaGate)
    expect(redirectConsume).toBeLessThan(invitation)
    expect(callback).toContain('avenize_pending_invite')
    expect(callback).toContain("removeItem('avenize_pending_invite')")
  })

  it('does not trust browser-stored invitation role or business identity', () => {
    expect(callback).toContain("supabase.rpc('accept_invite'")
    expect(callback).not.toMatch(/pendingInvite\.(?:role|businessName)/)
  })

  it('keeps the invitation token available through email confirmation', () => {
    expect(join).toMatch(/emailRedirectTo:[\s\S]*\/auth\/callback\?token=/)
    expect(join).toMatch(/localStorage\.setItem\('avenize_pending_invite'/)
  })

  it('handles thrown password-reset requests and always releases loading state', () => {
    expect(forgotPassword).toMatch(/catch \(requestFailure\)/)
    expect(forgotPassword).toMatch(/finally[\s\S]*setLoading\(false\)/)
  })

  it('handles thrown password-update and recovery-session requests', () => {
    expect(updatePassword).toMatch(/catch \(updateFailure\)/)
    expect(updatePassword).toMatch(/catch \(sessionFailure\)/)
  })
  it('returns existing invitees to the invitation after sign-in', () => {
    expect(join).toContain('redirect=${encodeURIComponent(`/join/${inviteId}`)}')
    expect(join).toContain("localStorage.setItem('avenize_pending_invite'")
  })

  it('uses the authenticated invite-preview RPC response contract', () => {
    expect(join).toContain('p_business_id')
    expect(join).toContain('p_business_name')
    expect(join).toContain('p_valid')
    expect(join).toContain('if (!session?.user)')
  })

  it('does not request invite details as an anonymous visitor', () => {
    const anonymousGuard = join.indexOf('if (!session?.user)')
    const previewCall = join.indexOf("supabase.rpc('get_invite_info'")
    expect(anonymousGuard).toBeGreaterThan(-1)
    expect(previewCall).toBeGreaterThan(anonymousGuard)
  })

  it('queues transactional welcome email after successful workspace creation', () => {
    expect(onboardingLib).toContain("p_template: 'notification'")
    expect(onboardingLib).toContain("supabase.rpc('queue_email'")
    expect(onboardingLib).toContain('subject,')
    expect(onboardingLib).toContain('message:')
    expect(signup).toContain('queueWorkspaceWelcomeEmail({')
    expect(onboardingPage).toContain('queueWorkspaceWelcomeEmail({')
  })

  it('does not block signup, onboarding or invitation acceptance on welcome email delivery', () => {
    for (const source of [signup, onboardingPage, authCallback, join]) {
      expect(source).toContain('void queueWorkspaceWelcomeEmail({')
      expect(source).not.toContain('await queueWorkspaceWelcomeEmail({')
    }
  })

  it('requires MFA before accepting an invitation from an existing session', () => {
    const mfaCheck = join.indexOf('const mfa = await getUserMfa(session)')
    const acceptCall = join.indexOf("supabase.rpc('accept_invite'")
    expect(mfaCheck).toBeGreaterThan(-1)
    expect(acceptCall).toBeGreaterThan(mfaCheck)
    expect(join).toContain('isMfaVerified(session.user.id)')
  })

  it('waits for MFA preflight before allowing post-login routing', () => {
    expect(login).toContain('mfaPreflightCompleteRef.current')
    expect(login).toMatch(/if \(!mfaPreflightComplete[\s\S]*mfaPreflightFailed[\s\S]*error\) return/)
    expect(login).toContain('const mfa = await getUserMfa(session)')
  })

  it('returns MFA-protected invitees to their invitation after verification', () => {
    expect(authCallback).toContain('const invitationReturn = pendingInviteToken')
    expect(authCallback).toContain('encodeURIComponent(`/join/${pendingInviteToken}`)')
    expect(authCallback).toContain('`/login?mfa=1${invitationReturn}`')
  })

  it('does not ask users to reuse an invitation token after the server accepted it', () => {
    expect(join).toContain("setStep('accepted')")
    expect(join).toContain('Invitation accepted')
    expect(authCallback).toContain('inviteAcceptedRef.current = true')
    expect(authCallback).toContain('!inviteAcceptedRef.current')
  })

  it('rejects malformed invitation tokens before account creation', () => {
    expect(join).toContain('/^[a-f0-9]{64}$/i.test(inviteId)')
    expect(join).toContain('if (!inviteId || !/^[a-f0-9]{64}$/i.test(inviteId)')
  })

  it('retains invite tokens in session storage when persistent storage is unavailable', () => {
    expect(authCallback).toContain('window.sessionStorage')
    expect(authCallback).toContain('persistPendingInviteToken(callbackInviteToken)')
    expect(join).toContain('sessionStorage.setItem')
  })

  it('preserves safe post-auth destinations in OAuth callback URLs', () => {
    expect(login).toContain('?returnTo=')
    expect(signup).toContain('?returnTo=')
    expect(authCallback).toContain("const returnTo = searchParams.get('returnTo')")
    expect(authCallback).toContain('isSafePostLoginDestination(returnTo)')
  })

  it('preserves return destinations for email signup and confirmation resend', () => {
    expect(signup).toContain('emailRedirectTo: `${window.location.origin}/auth/callback${callbackReturn}`')
    expect(signup).toContain('const callbackReturn = postAuthRedirect')
  })

  it('supports token-hash email confirmation without relying on a PKCE verifier from another device', () => {
    expect(authCallback).toContain("const tokenHash = searchParams.get('token_hash')")
    expect(authCallback).toContain("supabase.auth.verifyOtp({")
    expect(authCallback).toContain("type: otpType")
    expect(authCallback).toContain("!!searchParams.get('token_hash')")
  })

})
