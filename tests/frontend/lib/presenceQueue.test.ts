import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'

const storage = () => {
  const values = new Map<string, string>()
  return {
    getItem: vi.fn((key: string) => values.get(key) ?? null),
    setItem: vi.fn((key: string, value: string) => values.set(key, value)),
    removeItem: vi.fn((key: string) => values.delete(key)),
    clear: () => values.clear(),
  }
}

describe('account-scoped offline presence queue', () => {
  const originalStorage = globalThis.localStorage
  let mockStorage: ReturnType<typeof storage>

  beforeEach(() => {
    // A fresh mock per test prevents a failure-mode implementation (for example,
    // QuotaExceededError) from leaking into the next test's persisted fixtures.
    mockStorage = storage()
    Object.defineProperty(globalThis, 'localStorage', { configurable: true, value: mockStorage })
    vi.resetModules()
  })
  afterEach(() => {
    Object.defineProperty(globalThis, 'localStorage', { configurable: true, value: originalStorage })
  })

  it('keeps offline actions isolated between signed-in accounts', async () => {
    const queue = await import('../../../src/lib/presenceQueue')
    queue.enqueuePresenceAction('user-a', { kind: 'clock_in', payload: { p_client_event_id: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa' } })
    queue.enqueuePresenceAction('user-b', { kind: 'clock_out', payload: { p_client_event_id: 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb' } })
    expect(queue.getPresenceQueue('user-a').map(item => item.id)).toHaveLength(1)
    expect(queue.getPresenceQueue('user-a')[0].payload.p_client_event_id).toBe('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')
    expect(queue.getPresenceQueue('user-b')[0].payload.p_client_event_id).toBe('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb')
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
    expect(() => queue.enqueuePresenceAction('user-a', { kind: 'clock_in', payload: { p_client_event_id: 'cccccccc-cccc-4ccc-8ccc-cccccccccccc' } })).toThrow('OFFLINE_QUEUE_UNAVAILABLE')
  })

  it('filters malformed or unsupported persisted actions before they can be replayed', async () => {
    const key = 'avenize:presence-queue:v2:user-a'
    mockStorage.setItem(key, JSON.stringify([
      { id: 'dddddddd-dddd-4ddd-8ddd-dddddddddddd', kind: 'clock_in', createdAt: '2026-12-11T08:00:00.000Z', payload: { p_client_event_id: 'dddddddd-dddd-4ddd-8ddd-dddddddddddd' } },
      { id: 'unknown-kind', kind: 'delete_account', createdAt: '2026-12-11T08:00:00.000Z', payload: {} },
      { id: 'array-payload', kind: 'clock_out', createdAt: '2026-12-11T08:00:00.000Z', payload: [] },
      { id: 'bad-date', kind: 'start_visit', createdAt: 'not-a-date', payload: {} },
      { id: 'missing-id', kind: 'complete_visit', createdAt: '2026-12-11T08:00:00.000Z', payload: {} },
      { id: 'bad-event-id', kind: 'clock_in', createdAt: '2026-12-11T08:00:00.000Z', payload: { p_client_event_id: 'not-a-uuid' } },
    ]))
    const queue = await import('../../../src/lib/presenceQueue')
    expect(queue.getPresenceQueue('user-a').map(item => item.id)).toEqual(['dddddddd-dddd-4ddd-8ddd-dddddddddddd'])
  })
})
