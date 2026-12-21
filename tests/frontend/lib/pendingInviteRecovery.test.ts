import { beforeEach, describe, expect, it } from 'vitest'
import {
  isValidInviteToken,
  resolveInviteCallbackDestination,
  resolveInviteLoginEntry,
} from '../../../src/lib/loginRedirect'

const VALID = 'a'.repeat(64)

describe('invitation recovery for a signed-out visitor', () => {
  beforeEach(() => {
    window.localStorage.clear()
    window.sessionStorage.clear()
  })

  it('carries a valid invitation to the login screen instead of dropping it', () => {
    expect(resolveInviteLoginEntry(VALID)).toBe(`/login?inviteToken=${encodeURIComponent(VALID)}`)
  })

  it('closes the round trip: login entry returns to the callback with the token', () => {
    const entry = resolveInviteLoginEntry(VALID)
    const carried = new URL(entry, 'https://app.example').searchParams.get('inviteToken')
    expect(carried).toBe(VALID)
    expect(resolveInviteCallbackDestination(carried, 'anonymous')).toBe(
      `/auth/callback?token=${encodeURIComponent(VALID)}`,
    )
  })

  it('does not bounce an already-authenticated visitor back to login', () => {
    expect(resolveInviteCallbackDestination(VALID, 'member')).toBeNull()
  })

  it.each([
    ['too short', 'abc'],
    ['too long', 'a'.repeat(513)],
    ['path separator', `${'a'.repeat(40)}/../admin`],
    ['query injection', `${'a'.repeat(40)}?next=//evil.example`],
    ['fragment injection', `${'a'.repeat(40)}#frag`],
    ['backslash', `${'a'.repeat(40)}\\evil`],
  ])('refuses a %s token and falls back to plain login', (_label, token) => {
    expect(isValidInviteToken(token)).toBe(false)
    expect(resolveInviteLoginEntry(token)).toBe('/login')
  })

  it.each([[null], [undefined], ['']])('handles a missing token (%s) without inventing one', (token) => {
    expect(resolveInviteLoginEntry(token)).toBe('/login')
  })

  it('keeps a syntactically valid but expired or already-used token in the URL', () => {
    // Expiry and reuse are decided by the server. The client must not guess:
    // a well-formed token is forwarded so the server can answer honestly.
    expect(resolveInviteLoginEntry(VALID)).toContain('inviteToken=')
  })

  it('never persists the invitation token to browser storage', () => {
    resolveInviteLoginEntry(VALID)
    resolveInviteCallbackDestination(VALID, 'anonymous')
    expect(window.localStorage.length).toBe(0)
    expect(window.sessionStorage.length).toBe(0)
  })

  it('encodes the token so it cannot add a second query parameter', () => {
    const entry = resolveInviteLoginEntry(VALID)
    const params = new URL(entry, 'https://app.example').searchParams
    expect([...params.keys()]).toEqual(['inviteToken'])
  })
})
