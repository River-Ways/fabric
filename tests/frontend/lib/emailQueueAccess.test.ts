import { describe, expect, it } from 'vitest'
import { canQueueTransactionalEmail, createTeamInviteUrl } from '../../../supabase/functions/_shared/emailQueue'

describe('transactional email queue authorization', () => {
  it('allows only the workspace owner to queue a welcome email', () => {
    expect(canQueueTransactionalEmail('owner', 'welcome')).toBe(true)
    expect(canQueueTransactionalEmail('admin', 'welcome')).toBe(false)
    expect(canQueueTransactionalEmail('manager', 'welcome')).toBe(false)
    expect(canQueueTransactionalEmail('staff', 'welcome')).toBe(false)
  })

  it('allows only owners and admins to queue team invitations', () => {
    expect(canQueueTransactionalEmail('owner', 'invite')).toBe(true)
    expect(canQueueTransactionalEmail('admin', 'invite')).toBe(true)
    expect(canQueueTransactionalEmail('manager', 'invite', 'staff')).toBe(true)
    expect(canQueueTransactionalEmail('manager', 'invite', 'team_lead')).toBe(true)
    expect(canQueueTransactionalEmail('manager', 'invite', 'admin')).toBe(false)
    expect(canQueueTransactionalEmail('staff', 'invite', 'staff')).toBe(false)
  })

  it('fails closed for unknown roles, templates and casing variants', () => {
    expect(canQueueTransactionalEmail(null, 'invite')).toBe(false)
    expect(canQueueTransactionalEmail('OWNER', 'welcome')).toBe(true)
    expect(canQueueTransactionalEmail('owner', 'password_reset')).toBe(false)
  })
})

describe('team invitation URL construction', () => {
  it('builds only the canonical app invitation URL for a 64-character hex token', () => {
    const token = 'a'.repeat(64)
    expect(createTeamInviteUrl(token)).toBe(`https://app.avenize.com/join/${token}`)
  })

  it('rejects malformed tokens and arbitrary URLs', () => {
    expect(createTeamInviteUrl('short')).toBeNull()
    expect(createTeamInviteUrl('https://evil.example/join/token')).toBeNull()
    expect(createTeamInviteUrl(null)).toBeNull()
  })
})
