import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { enqueuePresenceAction, getPresenceQueue, getPresenceQueueState, removePresenceAction, withPresenceQueueSyncLock } from '../../../src/lib/presenceQueue'

describe('presence queue persistence', () => {
  beforeEach(() => localStorage.clear())
  afterEach(() => {
    vi.restoreAllMocks()
    vi.unstubAllGlobals()
    localStorage.clear()
  })

  it('uses the browser lock manager to serialize queue replay across tabs', async () => {
    const request = vi.fn(async (_name: string, task: () => Promise<string>) => task())
    vi.stubGlobal('navigator', { locks: { request } })

    await expect(withPresenceQueueSyncLock(async () => 'synced')).resolves.toBe('synced')
    expect(request).toHaveBeenCalledWith('avenize:presence-queue:sync', expect.any(Function))
  })

  it('continues queue replay on browsers without Web Locks support', async () => {
    vi.stubGlobal('navigator', {})
    const task = vi.fn(async () => 'synced')

    await expect(withPresenceQueueSyncLock(task)).resolves.toBe('synced')
    expect(task).toHaveBeenCalledOnce()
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

  it('preserves malformed queue data and refuses to overwrite it', () => {
    localStorage.setItem('avenize:presence-queue:v1', '{damaged')
    const state = getPresenceQueueState()

    expect(state.available).toBe(false)
    expect(state.actions).toEqual([])
    expect(state.error).toMatch(/damaged/)
    expect(enqueuePresenceAction({ kind: 'clock_in', id: 'new-event', payload: {} })).toBeNull()
    expect(localStorage.getItem('avenize:presence-queue:v1')).toBe('{damaged')
  })

  it('reports unavailable storage without treating it as an empty queue', () => {
    vi.spyOn(Storage.prototype, 'getItem').mockImplementation(() => {
      throw new Error('SecurityError')
    })

    const state = getPresenceQueueState()
    expect(state.available).toBe(false)
    expect(state.actions).toEqual([])
    expect(state.error).toMatch(/storage is unavailable/)
    expect(enqueuePresenceAction({ kind: 'clock_in', id: 'blocked-event', payload: {} })).toBeNull()
  })

  it('rejects structurally invalid queue entries without discarding them', () => {
    const raw = JSON.stringify([{ id: 'bad', kind: 'unknown', createdAt: 'today', payload: {} }])
    localStorage.setItem('avenize:presence-queue:v1', raw)

    expect(getPresenceQueueState().available).toBe(false)
    expect(localStorage.getItem('avenize:presence-queue:v1')).toBe(raw)
  })

  it('does not report a queued item as removed when storage cannot be updated', () => {
    enqueuePresenceAction({ kind: 'clock_in', id: 'event-4', payload: {} })
    vi.spyOn(Storage.prototype, 'setItem').mockImplementation(() => {
      throw new Error('QuotaExceededError')
    })

    expect(removePresenceAction('event-4')).toBe(false)
    vi.restoreAllMocks()
    expect(getPresenceQueue()).toHaveLength(1)
  })
})
