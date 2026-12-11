import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { enqueuePresenceAction, getPresenceQueue, clearPresenceQueue } from '../../../src/lib/presenceQueue'

describe('presence queue persistence', () => {
  beforeEach(() => localStorage.clear())
  afterEach(() => {
    vi.restoreAllMocks()
    localStorage.clear()
  })

  it('returns the action only after it has been persisted', () => {
    const action = enqueuePresenceAction({
      kind: 'clock_in',
      id: 'event-1',
      payload: { p_client_event_id: 'event-1' },
    })

    expect(action?.id).toBe('event-1')
    expect(getPresenceQueue()).toHaveLength(1)
    expect(getPresenceQueue()[0].id).toBe('event-1')
  })

  it('reports storage failures instead of claiming the action was queued', () => {
    vi.spyOn(Storage.prototype, 'setItem').mockImplementation(() => {
      throw new Error('QuotaExceededError')
    })

    const action = enqueuePresenceAction({
      kind: 'clock_out',
      id: 'event-2',
      payload: { p_client_event_id: 'event-2' },
    })

    expect(action).toBeNull()
  })

  it('does not duplicate an already persisted event id', () => {
    enqueuePresenceAction({ kind: 'clock_in', id: 'event-3', payload: {} })
    enqueuePresenceAction({ kind: 'clock_in', id: 'event-3', payload: {} })

    expect(getPresenceQueue()).toHaveLength(1)
  })
})
