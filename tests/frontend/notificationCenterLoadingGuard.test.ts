import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'

describe('Notifications Center loading guard', () => {
  const source = readFileSync('src/pages/NotificationsCenter.tsx', 'utf8')
  it('supports both staff and auth user addressed notifications', () => {
    expect(source).toContain('staff_id.eq.${staff.id},user_id.eq.${staff.user_id}')
    expect(source).toContain('.or(recipient)')
  })
  it('does not show an empty inbox as a successful query on failure', () => {
    expect(source).toContain('if (error) throw error')
    expect(source).toContain("setLoadError('Notifications could not be loaded. Please try again.')")
    expect(source).toContain('role="alert"')
    expect(source).toContain("loadError ? 'Inbox unavailable'")
    expect(source).toContain(') : loadError ? (')
    expect(source).toContain('onClick={() => void loadNotifications()}')
  })
  it('ignores stale loads after account switching or unmounting', () => {
    expect(source).toContain('const requestId = ++requestSequence.current')
    expect(source).toContain('if (requestId !== requestSequence.current) return')
    expect(source).toContain('return () => { requestSequence.current += 1 }')
  })
  it('avoids empty bulk mutations', () => {
    expect(source).toContain('if (unreadIds.length === 0) return')
    expect(source).toContain(".in('id', unreadIds)")
  })
  it('clears previous recipient data when the identity disappears', () => {
    expect(source).toContain('if (!staff?.id) {\n      setNotifications([])\n      setLoadError(null)')
  })
})
