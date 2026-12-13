import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'

const storage = () => {
  const values = new Map<string, string>()
  return {
    getItem: vi.fn((key: string) => values.get(key) ?? null),
    setItem: vi.fn((key: string, value: string) => values.set(key, value)),
    removeItem: vi.fn((key: string) => values.delete(key)),
    values,
    clear: () => values.clear(),
  }
}

describe('account-scoped offline presence queue', () => {
  const originalStorage = globalThis.localStorage
  const mockStorage = storage()

  beforeEach(() => {
    Object.defineProperty(globalThis, 'localStorage', { configurable: true, value: mockStorage })
    mockStorage.clear()
    // Reset one-off storage failures so they cannot leak into later tests.
    mockStorage.setItem.mockReset()
    mockStorage.setItem.mockImplementation((key, value) => {
      mockStorage.values.set(key, value)
    })
    vi.resetModules()
  })
  afterEach(() => {
    Object.defineProperty(globalThis, 'localStorage', { configurable: true, value: originalStorage })
  })

  it('keeps offline actions isolated between signed-in accounts', async () => {
    const queue = await import('../../../src/lib/presenceQueue')
    queue.enqueuePresenceAction('user-a', { kind: 'clock_in', payload: { p_client_event_id: 'event-a' } })
    queue.enqueuePresenceAction('user-b', { kind: 'clock_out', payload: { p_client_event_id: 'event-b' } })
    expect(queue.getPresenceQueue('user-a').map(item => item.id)).toHaveLength(1)
    expect(queue.getPresenceQueue('user-a')[0].payload.p_client_event_id).toBe('event-a')
    expect(queue.getPresenceQueue('user-b')[0].payload.p_client_event_id).toBe('event-b')
    queue.removePresenceAction('user-a', queue.getPresenceQueue('user-a')[0].id)
    expect(queue.getPresenceQueue('user-a')).toHaveLength(0)
    expect(queue.getPresenceQueue('user-b')).toHaveLength(1)
  })

  it('does not expose legacy unscoped events or throw during an anonymous render', async () => {
    mockStorage.setItem('avenize:presence-queue:v1', JSON.stringify([{ id: 'legacy', kind: 'clock_in', payload: {} }]))
    const queue = await import('../../../src/lib/presenceQueue')
    expect(queue.getPresenceQueue('')).toEqual([])
    expect(queue.getPresenceQueue('user-a')).toEqual([])
  })

  it('surfaces storage failures instead of claiming an action was queued', async () => {
    mockStorage.setItem.mockImplementation(() => { throw new Error('QuotaExceededError') })
    const queue = await import('../../../src/lib/presenceQueue')
    expect(() => queue.enqueuePresenceAction('user-a', { kind: 'clock_in', payload: { p_client_event_id: 'no-storage' } })).toThrow('OFFLINE_QUEUE_UNAVAILABLE')
  })

  it('requires a matching idempotency key before an action can be queued', async () => {
    const queue = await import('../../../src/lib/presenceQueue')
    expect(() => queue.enqueuePresenceAction('user-a', {
      kind: 'clock_in',
      payload: {},
    })).toThrow('INVALID_OFFLINE_PRESENCE_ACTION')
    expect(() => queue.enqueuePresenceAction('user-a', {
      kind: 'clock_in',
      id: 'queue-id',
      payload: { p_client_event_id: 'different-id' },
    })).toThrow('INVALID_OFFLINE_PRESENCE_ACTION')
    expect(queue.getPresenceQueue('user-a')).toEqual([])
  })

  it('filters malformed or unsupported persisted actions before they can be replayed', async () => {
    const key = 'avenize:presence-queue:v2:user-a'
    mockStorage.setItem(key, JSON.stringify([
      { id: 'valid', kind: 'clock_in', createdAt: '2026-12-11T08:00:00.000Z', payload: { p_client_event_id: 'valid' } },
      { id: 'unknown-kind', kind: 'delete_account', createdAt: '2026-12-11T08:00:00.000Z', payload: {} },
      { id: 'array-payload', kind: 'clock_out', createdAt: '2026-12-11T08:00:00.000Z', payload: [] },
      { id: 'bad-date', kind: 'start_visit', createdAt: 'not-a-date', payload: {} },
      { id: 'missing-id', kind: 'complete_visit', createdAt: '2026-12-11T08:00:00.000Z', payload: {} },
    ]))
    const queue = await import('../../../src/lib/presenceQueue')
    expect(queue.getPresenceQueue('user-a').map(item => item.id)).toEqual(['valid'])
  })
})
