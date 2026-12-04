import { describe, expect, it } from 'vitest'
import { preserveInviteTokenInRedirect, resolvePendingInviteToken } from '../../../src/lib/pendingInvite'

const token = 'a'.repeat(64)

describe('pending invitation callback', () => {
  it('prefers a valid token preserved in the confirmation URL', () => {
    expect(resolvePendingInviteToken(token, JSON.stringify({ token: 'b'.repeat(64) }))).toBe(token)
  })

  it('recovers the token from same-device pending invite storage', () => {
    expect(resolvePendingInviteToken(null, JSON.stringify({ token, businessName: 'Avenize' }))).toBe(token)
  })


  it('preserves only the invitation token on the canonical callback origin', () => {
    expect(preserveInviteTokenInRedirect('https://app.avenize.com/auth/callback', `https://untrusted.example/auth/callback?token=${token}`))
      .toBe(`https://app.avenize.com/auth/callback?token=${token}`)
  })

  it('does not preserve invalid tokens or external redirect destinations', () => {
    expect(preserveInviteTokenInRedirect('https://app.avenize.com/auth/callback', 'https://evil.example/auth/callback?token=short'))
      .toBe('https://app.avenize.com/auth/callback')
  })

  it('rejects malformed storage, short tokens and non-hex values', () => {
    expect(resolvePendingInviteToken(null, '{broken')).toBeNull()
    expect(resolvePendingInviteToken('short', null)).toBeNull()
    expect(resolvePendingInviteToken(null, JSON.stringify({ token: 'z'.repeat(64) }))).toBeNull()
  })
})
