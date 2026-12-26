import { describe, expect, it } from 'vitest'
import { AUTH_NETWORK_MESSAGE, getAuthErrorMessage } from '../../../src/lib/authErrors'

const FALLBACK = 'Something went wrong. Please try again.'

describe('getAuthErrorMessage', () => {
  it('replaces provider credential text with actionable copy', () => {
    const out = getAuthErrorMessage({ message: 'Invalid login credentials' }, FALLBACK)
    expect(out).toBe('That email and password do not match. Check them and try again.')
    expect(out).not.toContain('Invalid login credentials')
  })

  it('explains an unconfirmed email', () => {
    expect(getAuthErrorMessage({ message: 'Email not confirmed' }, FALLBACK)).toContain('Confirm your email address')
  })

  it('explains a weak password', () => {
    expect(getAuthErrorMessage({ message: 'Password should be at least 6 characters.' }, FALLBACK)).toContain('stronger password')
  })

  it('explains password reuse', () => {
    expect(getAuthErrorMessage({ message: 'New password should be different from the old password.' }, FALLBACK)).toContain('different from your current one')
  })

  it('explains an existing account', () => {
    expect(getAuthErrorMessage({ message: 'User already registered' }, FALLBACK)).toContain('account already exists')
  })

  it('explains an expired link', () => {
    expect(getAuthErrorMessage({ message: 'Token has expired or is invalid' }, FALLBACK)).toContain('expired')
  })

  it('explains a missing session', () => {
    expect(getAuthErrorMessage({ message: 'Auth session missing!' }, FALLBACK)).toContain('session has ended')
  })

  it('explains rate limiting', () => {
    expect(getAuthErrorMessage({ message: 'Email rate limit exceeded' }, FALLBACK)).toContain('Too many attempts')
  })

  it('uses the network copy for transport failures', () => {
    expect(getAuthErrorMessage({ name: 'AuthRetryableFetchError', message: 'Failed to fetch' }, FALLBACK)).toBe(AUTH_NETWORK_MESSAGE)
  })

  it('falls back for an unrecognised error rather than echoing it', () => {
    expect(getAuthErrorMessage({ message: 'unexpected provider detail' }, FALLBACK)).toBe(FALLBACK)
  })

  it('never returns a raw message containing a token or secret', () => {
    const leaked = 'JWT eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0In0.signature rejected'
    const out = getAuthErrorMessage({ message: leaked }, FALLBACK)
    expect(out).toBe(FALLBACK)
    expect(out).not.toContain('eyJ')
  })

  it('handles null, undefined, strings and non-string messages', () => {
    expect(getAuthErrorMessage(null, FALLBACK)).toBe(FALLBACK)
    expect(getAuthErrorMessage(undefined, FALLBACK)).toBe(FALLBACK)
    expect(getAuthErrorMessage({}, FALLBACK)).toBe(FALLBACK)
    expect(getAuthErrorMessage({ message: 42 }, FALLBACK)).toBe(FALLBACK)
    expect(getAuthErrorMessage('Invalid login credentials', FALLBACK)).toContain('do not match')
  })
})
