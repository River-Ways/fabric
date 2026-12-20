import { describe, expect, it } from 'vitest'
import { preserveInviteTokenInRedirect, resolvePendingInviteToken } from '../../../src/lib/pendingInvite'

const token = 'a'.repeat(64)

describe('pending invitation callback', () => {
  it('accepts only a valid token carried by the canonical callback URL', () => {
    expect(resolvePendingInviteToken(token)).toBe(token)
    expect(resolvePendingInviteToken(null)).toBeNull()
  })

  it('rejects malformed, short and non-hex callback tokens', () => {
    expect(resolvePendingInviteToken('short')).toBeNull()
    expect(resolvePendingInviteToken('z'.repeat(64))).toBeNull()
    expect(resolvePendingInviteToken('')).toBeNull()
  })

  it('preserves only the invitation token on the canonical callback origin', () => {
    expect(preserveInviteTokenInRedirect('https://app.avenize.com/auth/callback', `https://untrusted.example/auth/callback?token=${token}`))
      .toBe(`https://app.avenize.com/auth/callback?token=${token}`)
  })

  it('does not preserve invalid tokens or external redirect destinations', () => {
    expect(preserveInviteTokenInRedirect('https://app.avenize.com/auth/callback', 'https://evil.example/auth/callback?token=short'))
      .toBe('https://app.avenize.com/auth/callback')
    expect(preserveInviteTokenInRedirect('https://app.avenize.com/auth/callback', 'https://evil.example/auth/callback'))
      .toBe('https://app.avenize.com/auth/callback')
  })
})
