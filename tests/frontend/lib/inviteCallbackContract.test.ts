import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { describe, expect, it } from 'vitest'

const read = (path: string) => readFileSync(resolve(process.cwd(), path), 'utf8')

describe('email-confirmed invitation callback contract', () => {
  it('accepts an invite only after the authenticated session and MFA gate', () => {
    const callback = read('src/pages/AuthCallback.tsx')
    const mfaGate = callback.indexOf('const mfa = await getUserMfa(activeSession)')
    const inviteAcceptance = callback.indexOf("const inviteToken = searchParams.get('token')")
    expect(mfaGate).toBeGreaterThanOrEqual(0)
    expect(inviteAcceptance).toBeGreaterThan(mfaGate)
    expect(callback).toContain("membership === 'onboarding_required'")
    expect(callback).toContain("supabase.rpc('accept_invite'")
    expect(callback).toContain('p_token: inviteToken')
    expect(callback).toContain('await refreshStaff()')
  })

  it('does not persist invitation bearer tokens in browser storage', () => {
    const join = read('src/pages/Join.tsx')
    expect(join).toContain('/auth/callback?token=${inviteId}')
    expect(join).not.toContain("localStorage.setItem('avenize_pending_invite'")
    expect(join).not.toContain("sessionStorage.setItem('avenize_pending_invite'")
  })

  it('does not read the retired OAuth localStorage bridge during onboarding', () => {
    const onboarding = read('src/pages/Onboarding.tsx')
    expect(onboarding).not.toContain('avenize_oauth_pending')
  })

  it('does not classify the non-sensitive cookie consent preference as an auth cookie', () => {
    const audit = read('scripts/security/audit-browser-storage.mjs')
    expect(audit).toContain('cookie(?!_consent)')
    expect(audit).toContain('(?:setItem|getItem|removeItem)')
  })
})
