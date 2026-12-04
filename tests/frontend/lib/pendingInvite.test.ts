import { describe, expect, it } from 'vitest'
import { resolvePendingInviteToken } from '../../../src/lib/pendingInvite'

const token = 'a'.repeat(64)

describe('pending invitation callback', () => {
  it('prefers a valid token preserved in the confirmation URL', () => {
    expect(resolvePendingInviteToken(token, JSON.stringify({ token: 'b'.repeat(64) }))).toBe(token)
  })

  it('recovers the token from same-device pending invite storage', () => {
    expect(resolvePendingInviteToken(null, JSON.stringify({ token, businessName: 'Avenize' }))).toBe(token)
  })

  it('rejects malformed storage, short tokens and non-hex values', () => {
    expect(resolvePendingInviteToken(null, '{broken')).toBeNull()
    expect(resolvePendingInviteToken('short', null)).toBeNull()
    expect(resolvePendingInviteToken(null, JSON.stringify({ token: 'z'.repeat(64) }))).toBeNull()
  })
})
