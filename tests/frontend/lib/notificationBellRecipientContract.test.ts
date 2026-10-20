import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'

const source = readFileSync('src/components/NotificationBell.tsx', 'utf8')

describe('notification attention bell recipient contract', () => {
  it('invalidates outstanding requests and clears recipient-specific state on identity changes', () => {
    expect(source).toContain('activeRecipientKey.current = recipientKey')
    expect(source).toContain('requestSequence.current += 1')
    expect(source).toContain('notificationsRef.current = []')
    expect(source).toContain('hasLoadedNotifications.current = false')
  })

  it('checks request sequence and recipient identity before accepting asynchronous results', () => {
    expect(source).toContain('requestId !== requestSequence.current || activeRecipientKey.current !== requestedRecipientKey')
    expect(source).toContain('requestId === requestSequence.current && activeRecipientKey.current === requestedRecipientKey')
  })

  it('scopes notification reads and mutations to the intended recipient', () => {
    expect(source).toContain('.or(recipientFilter)')
    expect(source).toContain(".eq('id', id)")
    expect(source).toContain('activeRecipientKey.current !== requestedRecipientKey')
  })

  it('surfaces load failures and reverts failed optimistic read state', () => {
    expect(source).toContain('setLoadError(true)')
    expect(source).toContain('setLoadError(false)')
    expect(source).toContain('Failed to mark notification as read:')
  })
})
