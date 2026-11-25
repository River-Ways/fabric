import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'

const source = readFileSync('src/pages/NotificationsCenter.tsx', 'utf8')
const page = source.slice(0, source.indexOf('export function NotificationBadge'))
const badge = source.slice(source.indexOf('export function NotificationBadge'), source.indexOf('export function useNotifications'))

describe('notifications center identity and failure contract', () => {
  it('closes the recipient effect correctly and reruns on staff or auth identity changes', () => {
    expect(page).toContain('}, [recipientId, staff?.user_id])')
  })

  it('guards notification load and action responses with the full recipient identity', () => {
    expect(page).toContain('const recipientKey =')
    expect(page).toContain('staff?.user_id ??')
    expect(page).toContain('activeRecipientId.current !== recipientKey')
    expect(page).toContain('const dataRecipientKey = useRef(\'\')')
    expect(page).toContain('dataRecipientKey.current === recipientKey')
    expect(page).not.toContain('dataRecipientKey.current === recipientId')
    expect(page).not.toContain('activeRecipientId.current !== recipientId')
  })

  it('scopes notification updates and deletes to the intended recipient', () => {
    expect(page).toContain(".update({ is_read: true, read_at: new Date().toISOString() })")
    expect(page).toContain(".delete().eq('id', id).or(recipientNotificationFilter)")
    expect(page).toContain('.or(recipientNotificationFilter)')
  })

  it('shows retryable load failures rather than treating query failures as an empty inbox', () => {
    expect(page).toContain('Notifications could not be loaded. Please try again.')
    expect(page).toContain('Notifications couldn’t load')
    expect(page).toContain('onClick={() => void loadNotifications()}')
  })
})

describe('notification badge recipient identity', () => {
  it('keys unread counts to staff and authenticated user identity', () => {
    expect(badge).toContain('const recipientKey = `${recipientId}:${staff?.user_id ?? \'\'}`')
    expect(badge).toContain('activeRecipientKey.current !== recipientKey')
    expect(badge).toContain('dataRecipientKey.current = recipientKey')
    expect(badge).toContain('dataRecipientKey.current !== recipientKey')
  })
})
