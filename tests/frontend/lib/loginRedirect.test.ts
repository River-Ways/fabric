import { describe, expect, it } from 'vitest'
import { resolvePostLoginDestination } from '../../../src/lib/loginRedirect'

describe('post-login destination', () => {
  it('preserves the selected plan and billing details after checkout login', () => {
    expect(resolvePostLoginDestination(
      '/upgrade?plan=team&billing=yearly&currency=USD',
      'member',
    )).toBe('/upgrade?plan=team&billing=yearly&currency=USD')
  })

  it('preserves a safe in-app destination', () => {
    expect(resolvePostLoginDestination('/app/finance?tab=reports', 'member'))
      .toBe('/app/finance?tab=reports')
  })

  it('routes new members to onboarding when the redirect is not allowed', () => {
    expect(resolvePostLoginDestination('https://attacker.example', 'onboarding_required'))
      .toBe('/onboarding')
  })

  it('rejects protocol-relative and backslash redirect tricks', () => {
    expect(resolvePostLoginDestination('//attacker.example', 'member')).toBe('/app')
    expect(resolvePostLoginDestination('/app\\\\attacker.example', 'member')).toBe('/app')
  })

  it('does not treat nested upgrade paths as checkout returns', () => {
    expect(resolvePostLoginDestination('/upgrade/other', 'member')).toBe('/app')
  })

  it('uses the normal member destination when no redirect is requested', () => {
    expect(resolvePostLoginDestination(null, 'member')).toBe('/app')
  })
})
