import { describe, expect, it } from 'vitest'
import { isSafePostLoginDestination, resolvePostLoginDestination } from './loginRedirect'

const invitePath = '/join/550e8400-e29b-41d4-a716-446655440000'

describe('safe post-login destinations', () => {
  it('preserves a canonical invitation route for authenticated and new members', () => {
    expect(isSafePostLoginDestination(invitePath)).toBe(true)
    expect(resolvePostLoginDestination(invitePath, 'member')).toBe(invitePath)
    expect(resolvePostLoginDestination(invitePath, 'onboarding_required')).toBe(invitePath)
  })

  it('rejects malformed invitation routes and external redirects', () => {
    expect(isSafePostLoginDestination('/join/not-a-uuid')).toBe(false)
    expect(isSafePostLoginDestination('/join/550e8400-e29b-41d4-a716-446655440000/extra')).toBe(false)
    expect(isSafePostLoginDestination('https://example.com')).toBe(false)
    expect(isSafePostLoginDestination('//example.com')).toBe(false)
  })

  it('keeps existing app and upgrade redirect behavior', () => {
    expect(resolvePostLoginDestination('/app/projects', 'member')).toBe('/app/projects')
    expect(resolvePostLoginDestination('/upgrade?plan=starter', 'onboarding_required')).toBe('/onboarding?returnTo=%2Fupgrade%3Fplan%3Dstarter')
  })
})
