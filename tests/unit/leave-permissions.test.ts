import { describe, expect, it } from 'vitest'
import { canApprove, canView } from '../../src/lib/permissions'

describe('leave permission matrix', () => {
  it('allows managers to view and approve leave requests', () => {
    expect(canView('manager', 'leave')).toBe(true)
    expect(canApprove('manager', 'leave')).toBe(true)
  })

  it('does not grant leave approval to team leads or staff', () => {
    expect(canApprove('team_lead', 'leave')).toBe(false)
    expect(canApprove('staff', 'leave')).toBe(false)
  })

  it('preserves owner and administrator approval access', () => {
    expect(canApprove('owner', 'leave')).toBe(true)
    expect(canApprove('admin', 'leave')).toBe(true)
  })
})
