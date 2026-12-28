import { describe, it, expect } from 'vitest'
import { readFileSync } from 'node:fs'

const read = (path: string) => readFileSync(path, 'utf8')

describe('invitation callback security', () => {
  const join = read('src/pages/Join.tsx')
  const callback = read('src/pages/AuthCallback.tsx')
  const login = read('src/pages/Login.tsx')

  it('does not persist invitation bearer tokens in browser storage', () => {
    expect(join).toContain('/auth/callback?token=\${inviteId}')
    expect(join).not.toMatch(/localStorage\.(?:setItem|getItem)\s*\(\s*['"]avenize_pending_invite['"]/)
  })

  it('accepts an invite only after the callback MFA gate', () => {
    const mfaGate = callback.indexOf('// Complete the MFA gate before accepting invitations')
    const acceptInvite = callback.indexOf("supabase.rpc('accept_invite'")
    expect(mfaGate).toBeGreaterThanOrEqual(0)
    expect(acceptInvite).toBeGreaterThan(mfaGate)
    expect(callback).toContain('await refreshStaff()')
  })

  it('preserves invite context through password, MFA and OAuth login', () => {
    expect(login).toContain("searchParams.get('invite')")
    expect(login).toContain('/auth/callback?token=')
    expect(login).toContain('!mfaChecked')
  })
})
