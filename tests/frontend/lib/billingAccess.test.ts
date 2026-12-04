import { describe, expect, it } from 'vitest'
import { hasBillingManagementAccess } from '../../../src/lib/billingAccess'

describe('billing management access', () => {
  it.each(['owner', 'admin', 'OWNER', 'ADMIN'])('allows %s to manage billing', role => {
    expect(hasBillingManagementAccess(role)).toBe(true)
  })

  it.each(['manager', 'team_lead', 'staff', 'employee', '', null, undefined])('does not allow %s to manage billing', role => {
    expect(hasBillingManagementAccess(role)).toBe(false)
  })
})
