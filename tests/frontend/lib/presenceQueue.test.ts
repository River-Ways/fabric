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
  const mockStorage = storage()

  beforeEach(() => {
    Object.defineProperty(globalThis, 'localStorage', { configurable: true, value: mockStorage })
    mockStorage.clear()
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
})
