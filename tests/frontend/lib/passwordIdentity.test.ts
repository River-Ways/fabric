import { describe, expect, it } from 'vitest'
import { resolvePasswordIdentityState } from '../../../src/lib/passwordIdentity'

describe('password identity state', () => {
  it('requires the current password when an email identity exists', () => {
    expect(resolvePasswordIdentityState([{ provider: 'email' }, { provider: 'google' }])).toBe('password')
  })

  it('allows an OAuth-only account to set its first password', () => {
    expect(resolvePasswordIdentityState([{ provider: 'google' }])).toBe('oauth')
  })

  it('treats a missing identity list as OAuth-only only when the lookup itself succeeded', () => {
    expect(resolvePasswordIdentityState([])).toBe('oauth')
  })

  it('fails closed when identity lookup fails', () => {
    expect(resolvePasswordIdentityState(undefined, new Error('identity lookup failed'))).toBe('unknown')
  })
})
