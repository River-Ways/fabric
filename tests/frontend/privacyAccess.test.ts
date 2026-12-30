import { describe, expect, it } from 'vitest'
import { canManageOrganizationPrivacy } from '../../../src/lib/privacyAccess'

describe('canManageOrganizationPrivacy', () => {
  it.each(['group_owner', 'group_admin'])('allows active organization role %s', role => {
    expect(canManageOrganizationPrivacy(role)).toBe(true)
  })

  it.each(['owner', 'admin', 'manager', 'team_lead', 'staff', 'member', 'inactive'])(
    'does not infer organization authority from %s',
    role => {
      expect(canManageOrganizationPrivacy(role)).toBe(false)
    },
  )

  it.each([null, undefined, ''])('fails closed for missing organization role %s', role => {
    expect(canManageOrganizationPrivacy(role)).toBe(false)
  })
})
