import { describe, expect, it } from 'vitest'
import { deriveExperienceDensity, deriveExperiencePersona } from '../../../src/lib/avenizeExperience'
import type { Staff } from '../../../src/lib/AuthContext'

const member = (overrides: Partial<Staff> = {}) => ({
  role: 'staff',
  active_role: null,
  member_kind: 'staff',
  onboarding_completed: true,
  ...overrides,
}) as Pick<Staff, 'role' | 'active_role' | 'member_kind' | 'onboarding_completed'>

describe('Avenize experience profile', () => {
  it('recognizes owners without granting or changing permissions', () => {
    const profile = deriveExperiencePersona(member({ role: 'owner', member_kind: 'owner' }))
    expect(profile.persona).toBe('business_owner')
    expect(profile.personaLabel).toBe('Business owner')
    expect(profile.role).toBe('owner')
  })

  it('uses the active role when a person switches responsibilities', () => {
    const profile = deriveExperiencePersona(member({ role: 'staff', active_role: 'manager' }))
    expect(profile.persona).toBe('people_manager')
    expect(profile.role).toBe('manager')
  })

  it('recognizes external collaborators from membership kind', () => {
    const profile = deriveExperiencePersona(member({ role: 'staff', member_kind: 'vendor' }))
    expect(profile.persona).toBe('external_collaborator')
    expect(profile.personaLabel).toBe('Vendor')
  })

  it('does not guess onboarding state when the source is unknown', () => {
    expect(deriveExperiencePersona(member({ onboarding_completed: undefined })).onboarding).toBe('unknown')
  })

  it('maps business complexity to a predictable information density', () => {
    expect(deriveExperienceDensity('solo')).toBe('comfortable')
    expect(deriveExperienceDensity('small')).toBe('comfortable')
    expect(deriveExperienceDensity('mid')).toBe('balanced')
    expect(deriveExperienceDensity('enterprise')).toBe('compact')
  })
})
