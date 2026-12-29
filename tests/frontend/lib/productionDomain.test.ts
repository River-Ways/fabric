import { describe, expect, it } from 'vitest'
import { preserveValidatedInviteToken } from '../../../src/lib/productionDomain'

describe('canonical invitation auth callback', () => {
  const origin = 'https://app.avenize.com'
  const canonical = `${origin}/auth/callback`

  it('preserves only a valid invitation token on the same-origin callback', () => {
    expect(preserveValidatedInviteToken(
      canonical,
      `${origin}/auth/callback?token=invite_123-abc&redirect=https%3A%2F%2Fevil.example`,
      origin,
    )).toBe(`${canonical}?token=invite_123-abc`)
  })

  it('rejects callback URLs from another origin', () => {
    expect(preserveValidatedInviteToken(
      canonical,
      'https://attacker.example/auth/callback?token=invite_123',
      origin,
    )).toBe(canonical)
  })

  it('rejects paths other than the exact auth callback', () => {
    expect(preserveValidatedInviteToken(
      canonical,
      `${origin}/login?token=invite_123`,
      origin,
    )).toBe(canonical)
  })

  it('rejects malformed, empty and oversized invitation tokens', () => {
    for (const token of ['', 'token/with/slash', 'token?extra', 'x'.repeat(257)]) {
      expect(preserveValidatedInviteToken(
        canonical,
        `${origin}/auth/callback?token=${encodeURIComponent(token)}`,
        origin,
      )).toBe(canonical)
    }
  })

  it('does not change the canonical callback when no candidate is supplied', () => {
    expect(preserveValidatedInviteToken(canonical, undefined, origin)).toBe(canonical)
  })

  it('preserves a validated token on the native deep-link callback', () => {
    expect(preserveValidatedInviteToken(
      'com.avenize.app://auth/callback',
      `${origin}/auth/callback?token=invite_123-abc`,
      origin,
    )).toBe('com.avenize.app://auth/callback?token=invite_123-abc')
  })
})
