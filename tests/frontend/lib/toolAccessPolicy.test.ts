import { describe, expect, it } from 'vitest'
import {
  hasDirectStaffIdentityForBusiness,
  isPrivilegedBusinessRole,
  resolveEffectiveToolSet,
} from '../../../src/lib/toolAccessPolicy'

describe('operational tool access identity policy', () => {
  it('does not treat organization-only visibility as a direct staff identity', () => {
    expect(hasDirectStaffIdentityForBusiness(null, 'subsidiary-a')).toBe(false)
    expect(hasDirectStaffIdentityForBusiness(undefined, 'subsidiary-a')).toBe(false)
  })

  it('rejects a direct staff row belonging to a different selected business', () => {
    expect(hasDirectStaffIdentityForBusiness(
      { id: 'staff-a', business_id: 'business-a', role: 'owner' },
      'business-b',
    )).toBe(false)
  })

  it('accepts exactly the staff identity scoped to the selected business', () => {
    expect(hasDirectStaffIdentityForBusiness(
      { id: 'staff-b', business_id: 'business-b', role: 'manager' },
      'business-b',
    )).toBe(true)
  })

  it('only direct business owner/admin roles bypass functional-role filtering', () => {
    expect(isPrivilegedBusinessRole('owner')).toBe(true)
    expect(isPrivilegedBusinessRole('admin')).toBe(true)
    expect(isPrivilegedBusinessRole('group_owner')).toBe(false)
    expect(isPrivilegedBusinessRole('group_admin')).toBe(false)
    expect(isPrivilegedBusinessRole('manager')).toBe(false)
  })
})

describe('plan and functional-role intersection', () => {
  it('keeps plan entitlements as the outer boundary', () => {
    expect(resolveEffectiveToolSet(
      new Set(['dashboard', 'crm']),
      new Set(['crm', 'payroll']),
    )).toEqual(new Set(['crm']))
  })

  it('preserves legacy plan-only access when no functional roles are assigned', () => {
    expect(resolveEffectiveToolSet(
      new Set(['dashboard', 'crm']),
      new Set(),
    )).toEqual(new Set(['dashboard', 'crm']))
  })
})
