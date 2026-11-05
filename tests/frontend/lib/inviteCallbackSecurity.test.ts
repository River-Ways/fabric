import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'

const read = (path: string) => readFileSync(path, 'utf8')

describe('email-confirmed invite callback security', () => {
  it('accepts the one-time invite only after the MFA gate through the authenticated RPC', () => {
    const callback = read('src/pages/AuthCallback.tsx')
    const mfaGate = callback.indexOf('if (mfaRequired(mfa)')
    const acceptInvite = callback.indexOf("supabase.rpc('accept_invite'")
    expect(callback).toContain("searchParams.get('token')")
    expect(mfaGate).toBeGreaterThanOrEqual(0)
    expect(acceptInvite).toBeGreaterThan(mfaGate)
    expect(callback).toContain('p_token: inviteToken')
    expect(callback).toContain('await refreshStaff()')
  })

  it('does not persist invite tokens or OAuth profile PII in localStorage', () => {
    const join = read('src/pages/Join.tsx')
    const onboarding = read('src/pages/Onboarding.tsx')
    expect(join).not.toMatch(/localStorage\\.(?:setItem|getItem|removeItem)\\s*\\(\\s*['"]avenize_pending_invite/)
    expect(onboarding).not.toContain('avenize_oauth_pending')
  })
})
