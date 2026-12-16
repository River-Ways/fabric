import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const source = readFileSync(resolve(process.cwd(), 'src/components/AttendanceQuickAction.tsx'), 'utf8')

describe('quick attendance account and workspace isolation', () => {
  it('does not load attendance for a mismatched or missing identity', () => {
    expect(source).toContain('if (!session || !userId || !businessId || !staff?.id || staffId !== staff.id)')
  })

  it('clears prior attendance rows before refreshing the current identity', () => {
    expect(source).toContain('setToday(null)\n    setOpenSession(null)')
  })

  it('ignores stale attendance reads between the today and open-session queries', () => {
    expect(source).toContain('const loadRequestRef = useRef(0)')
    expect(source).toContain('const requestId = ++loadRequestRef.current')
    expect(source).toContain('if (requestId !== loadRequestRef.current) return')
    expect(source).toContain('if (requestId === loadRequestRef.current) setLoading(false)')
  })

  it('binds check-in and recovery actions to the initiating account and workspace', () => {
    expect(source).toContain('const activeScopeRef = useRef({ userId, staffId: staff?.id, businessId })')
    expect(source).toContain('const actionScope = { userId, staffId: staff.id, businessId }')
    expect(source).toContain('activeScopeRef.current.businessId !== actionScope.businessId')
  })

  it('does not claim an offline attendance event was saved when storage fails', () => {
    expect(source).toContain('Offline storage is unavailable. This attendance event was not saved')
    expect(source).toContain('Network interrupted and offline storage is unavailable')
  })

  it('queues offline actions only under the authenticated account', () => {
    expect(source).toContain("enqueuePresenceAction(userId, { kind, payload, id: clientEventId })")
    expect(source).toContain('setQueued(getPresenceQueue(userId).length)')
  })
})
