import { describe, expect, it } from 'vitest'
import {
  inviteEmailMatches,
  inviteRoleAllowed,
  inviteRoleLabel,
  normalizeInviteInfo,
} from '../../../src/lib/invitePresentation'

const row = {
  p_business_id: 'business-1',
  p_business_name: 'Avenize Studio',
  p_role: 'team_lead',
  p_email: 'person@example.com',
  p_invited_by_name: 'Femi',
  p_valid: true,
  p_expires_at: '2026-12-10T12:00:00.000Z',
}

describe('verified invitation presentation', () => {
  it('normalizes the authenticated RPC p_-prefixed return contract', () => {
    expect(normalizeInviteInfo([row])).toEqual({
      businessId: 'business-1',
      businessName: 'Avenize Studio',
      role: 'team_lead',
      email: 'person@example.com',
      invitedByName: 'Femi',
      valid: true,
      expiresAt: '2026-12-10T12:00:00.000Z',
    })
  })

  it('rejects missing or incomplete RPC results', () => {
    expect(normalizeInviteInfo(null)).toBeNull()
    expect(normalizeInviteInfo([])).toBeNull()
    expect(normalizeInviteInfo({ p_business_id: 'business-1' })).toBeNull()
  })

  it('matches the invited account email case-insensitively', () => {
    const invite = normalizeInviteInfo(row)!
    expect(inviteEmailMatches(invite, ' PERSON@EXAMPLE.COM ')).toBe(true)
    expect(inviteEmailMatches(invite, 'other@example.com')).toBe(false)
    expect(inviteEmailMatches(invite, null)).toBe(false)
  })

  it('never permits owner or unknown roles through invitation acceptance', () => {
    expect(inviteRoleAllowed('admin')).toBe(true)
    expect(inviteRoleAllowed('manager')).toBe(true)
    expect(inviteRoleAllowed('team_lead')).toBe(true)
    expect(inviteRoleAllowed('staff')).toBe(true)
    expect(inviteRoleAllowed('owner')).toBe(false)
    expect(inviteRoleAllowed('super_admin')).toBe(false)
  })

  it('presents supported workspace roles with human-readable labels', () => {
    expect(inviteRoleLabel('team_lead')).toBe('Team lead')
    expect(inviteRoleLabel('admin')).toBe('Administrator')
    expect(inviteRoleLabel('custom_specialist')).toBe('Custom Specialist')
  })
})
