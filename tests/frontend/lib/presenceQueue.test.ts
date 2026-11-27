import { beforeEach, describe, expect, it, vi } from 'vitest'
import {
  enqueuePresenceAction,
  flushPresenceQueue,
  getPresenceQueue,
  hasLegacyPresenceQueue,
  type PresenceQueueScope,
} from '../../../src/lib/presenceQueue'

const workspaceA: PresenceQueueScope = { businessId: 'business-a', staffId: 'staff-a' }
const workspaceB: PresenceQueueScope = { businessId: 'business-b', staffId: 'staff-b' }

function clockIn(id: string) {
  return {
    id,
    kind: 'clock_in' as const,
    payload: { p_client_event_id: id },
  }
}

function visitStart(id: string) {
  return {
    id,
    kind: 'start_visit' as const,
    payload: { p_client_event_id: id, p_visit_id: 'visit-1' },
  }
}

describe('scoped offline presence queue', () => {
  beforeEach(() => {
    localStorage.clear()
  })

  it('isolates queued actions by both business and staff', () => {
    enqueuePresenceAction(workspaceA, clockIn('a-1'))
    enqueuePresenceAction(workspaceB, clockIn('b-1'))

    expect(getPresenceQueue(workspaceA).map(item => item.id)).toEqual(['a-1'])
    expect(getPresenceQueue(workspaceB).map(item => item.id)).toEqual(['b-1'])
  })

  it('deduplicates the same idempotency key within one scope', () => {
    enqueuePresenceAction(workspaceA, clockIn('same-event'))
    enqueuePresenceAction(workspaceA, clockIn('same-event'))

    expect(getPresenceQueue(workspaceA)).toHaveLength(1)
  })

  it('does not expose or migrate legacy unscoped events into another account', () => {
    const legacy = JSON.stringify([clockIn('legacy-event')])
    localStorage.setItem('avenize:presence-queue:v1', legacy)

    expect(getPresenceQueue(workspaceA)).toEqual([])
    expect(getPresenceQueue(workspaceB)).toEqual([])
    expect(hasLegacyPresenceQueue()).toBe(true)
    expect(localStorage.getItem('avenize:presence-queue:v1')).toBe(legacy)
  })

  it('does not warn when the legacy queue is absent or empty', () => {
    expect(hasLegacyPresenceQueue()).toBe(false)
    localStorage.setItem('avenize:presence-queue:v1', '[]')
    expect(hasLegacyPresenceQueue()).toBe(false)
  })

  it('removes an event only after its replay succeeds', async () => {
    enqueuePresenceAction(workspaceA, clockIn('success-event'))
    const result = await flushPresenceQueue(workspaceA, ['clock_in', 'clock_out'], async () => {})

    expect(result.processed).toBe(1)
    expect(result.pending).toBe(0)
    expect(result.blockedActionId).toBeNull()
    expect(getPresenceQueue(workspaceA)).toEqual([])
  })

  it('retains the failed event and later events, then stops the ordered batch', async () => {
    enqueuePresenceAction(workspaceA, clockIn('first-event'))
    enqueuePresenceAction(workspaceA, clockIn('second-event'))
    const execute = vi.fn(async (action: { id: string }) => {
      if (action.id === 'first-event') throw new Error('permission denied')
    })

    const result = await flushPresenceQueue(workspaceA, ['clock_in', 'clock_out'], execute)

    expect(result.processed).toBe(0)
    expect(result.pending).toBe(2)
    expect(result.blockedActionId).toBe('first-event')
    expect(execute).toHaveBeenCalledTimes(1)
    expect(getPresenceQueue(workspaceA).map(item => item.id)).toEqual(['first-event', 'second-event'])
  })

  it('flushes only the requested action kinds and preserves other queued work', async () => {
    enqueuePresenceAction(workspaceA, clockIn('clock-event'))
    enqueuePresenceAction(workspaceA, visitStart('visit-event'))

    const result = await flushPresenceQueue(workspaceA, ['clock_in', 'clock_out'], async () => {})

    expect(result.processed).toBe(1)
    expect(getPresenceQueue(workspaceA).map(item => item.id)).toEqual(['visit-event'])
  })

  it('keeps separate staff queues independent when one scope is cleared by replay', async () => {
    enqueuePresenceAction(workspaceA, clockIn('a-event'))
    enqueuePresenceAction(workspaceB, clockIn('b-event'))

    await flushPresenceQueue(workspaceA, ['clock_in', 'clock_out'], async () => {})

    expect(getPresenceQueue(workspaceA)).toEqual([])
    expect(getPresenceQueue(workspaceB).map(item => item.id)).toEqual(['b-event'])
  })
})
