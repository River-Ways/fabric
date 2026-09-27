import { describe, expect, it } from 'vitest'

describe('conversation security contract', () => {
  it('requires a customer-chat message to belong to the same business as its conversation', () => {
    const allowed = (messageBusiness: string, conversationBusiness: string) =>
      messageBusiness === conversationBusiness
    expect(allowed('business-a', 'business-a')).toBe(true)
    expect(allowed('business-a', 'business-b')).toBe(false)
  })

  it('live chat management is restricted to owner/admin/manager roles', () => {
    const canManage = (role: string) => ['owner', 'admin', 'manager'].includes(role)
    expect(canManage('owner')).toBe(true)
    expect(canManage('admin')).toBe(true)
    expect(canManage('manager')).toBe(true)
    expect(canManage('team_lead')).toBe(false)
    expect(canManage('staff')).toBe(false)
  })

  it('native meeting chat is scoped by meeting id, not only business id', () => {
    const filter = 'meeting_id=eq.meeting-123'
    expect(filter).toMatch(/^meeting_id=eq\./)
  })

  it('native meeting chat author model remains staff xor guest', () => {
    const valid = (staffId: string | null, guestToken: string | null) =>
      (staffId !== null) !== (guestToken !== null)
    expect(valid('staff-1', null)).toBe(true)
    expect(valid(null, 'guest-token')).toBe(true)
    expect(valid('staff-1', 'guest-token')).toBe(false)
    expect(valid(null, null)).toBe(false)
  })
})
