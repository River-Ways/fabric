import { describe, expect, it } from 'vitest'
import { canManageBillingRole, isActiveStaffMembership } from '../../../supabase/functions/_shared/billingAccess'

describe('server billing authorization', () => {
  it('allows only owner and admin roles to manage billing', () => {
    expect(canManageBillingRole('owner')).toBe(true)
    expect(canManageBillingRole('ADMIN')).toBe(true)
    expect(canManageBillingRole('manager')).toBe(false)
    expect(canManageBillingRole('team_lead')).toBe(false)
    expect(canManageBillingRole('staff')).toBe(false)
    expect(canManageBillingRole(null)).toBe(false)
  })

  it('fails closed for inactive memberships and preserves the schema fallback', () => {
    expect(isActiveStaffMembership({ is_active: true, active: false })).toBe(true)
    expect(isActiveStaffMembership({ is_active: false, active: true })).toBe(false)
    expect(isActiveStaffMembership({ active: false })).toBe(false)
    expect(isActiveStaffMembership({})).toBe(true)
    expect(isActiveStaffMembership(null)).toBe(false)
  })
})
