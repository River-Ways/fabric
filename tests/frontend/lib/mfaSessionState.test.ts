import { describe, it, expect } from 'vitest'
import { readFileSync } from 'node:fs'

describe('MFA completion marker storage', () => {
  it('does not persist the client-side completion marker in browser storage', () => {
    const source = readFileSync('src/lib/mfa.ts', 'utf8')
    expect(source).toContain('const verifiedMfaUsers = new Set<string>()')
    expect(source).toContain('verifiedMfaUsers.has(userId)')
    expect(source).toContain('verifiedMfaUsers.add(userId)')
    expect(source).toContain('verifiedMfaUsers.delete(userId)')
    expect(source).not.toContain('sessionStorage')
    expect(source).not.toContain('localStorage')
  })
})
