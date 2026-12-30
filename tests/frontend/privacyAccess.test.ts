import { describe, expect, it } from 'vitest'
import { canManageOrganizationPrivacy } from '../../src/lib/privacyAccess'

describe('canManageOrganizationPrivacy', () => {
  it.each(['group_owner', 'group_admin'])('allows active organization role %s', role => {
    expect(canManageOrganizationPrivacy(role, true)).toBe(true)
  })

  it.each(['group_owner', 'group_admin'])('denies inactive organization role %s', role => {
    expect(canManageOrganizationPrivacy(role, false)).toBe(false)
  })

  it.each(['owner', 'admin', 'manager', 'team_lead', 'staff', 'member'])(
    'does not infer organization authority from business role %s',
    role => {
      expect(canManageOrganizationPrivacy(role, true)).toBe(false)
    },
  )

  it('fails closed for missing role or activity state', () => {
    expect(canManageOrganizationPrivacy(null, true)).toBe(false)
    expect(canManageOrganizationPrivacy('group_owner', null)).toBe(false)
    expect(canManageOrganizationPrivacy('group_admin', undefined)).toBe(false)
  })
})
