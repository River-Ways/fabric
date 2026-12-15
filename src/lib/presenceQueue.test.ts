import { beforeEach, describe, expect, it, vi } from 'vitest'
import { enqueuePresenceAction, getPresenceQueue, removePresenceAction } from './presenceQueue'

const QUEUE_KEY = 'avenize:presence-queue:v1'
const RECOVERY_KEY = 'avenize:presence-queue:v1:recovery'

describe('presenceQueue', () => {
  beforeEach(() => {
    localStorage.clear()
  })

  it('preserves malformed queue bytes before starting a fresh queue', () => {
    const original = '{not valid json'
    localStorage.setItem(QUEUE_KEY, original)

    expect(getPresenceQueue()).toEqual([])
    const recovery = JSON.parse(localStorage.getItem(RECOVERY_KEY) || '[]')
    expect(recovery).toHaveLength(1)
    expect(recovery[0].raw).toBe(original)
    expect(localStorage.getItem(QUEUE_KEY)).toBeNull()
  })

  it('preserves structurally invalid queue data instead of treating it as empty', () => {
    const original = JSON.stringify([{ id: 'missing-required-fields' }])
    localStorage.setItem(QUEUE_KEY, original)

    expect(getPresenceQueue()).toEqual([])
    const recovery = JSON.parse(localStorage.getItem(RECOVERY_KEY) || '[]')
    expect(recovery[0].raw).toBe(original)
  })

  it('does not overwrite unreadable queue data when recovery storage fails', () => {
    const original = '{not valid json'
    localStorage.setItem(QUEUE_KEY, original)
    const originalSetItem = Storage.prototype.setItem
    const setItem = vi.spyOn(Storage.prototype, 'setItem').mockImplementation(function (key, value) {
      if (key === RECOVERY_KEY) throw new DOMException('Storage full', 'QuotaExceededError')
      return originalSetItem.call(this, key, value)
    })

    expect(() => getPresenceQueue()).toThrow('Storage full')
    expect(localStorage.getItem(QUEUE_KEY)).toBe(original)
    setItem.mockRestore()
  })

  it('removes only the acknowledged queue item', () => {
    enqueuePresenceAction({ kind: 'clock_in', payload: { p_client_event_id: 'one' }, id: 'one' })
    enqueuePresenceAction({ kind: 'clock_out', payload: { p_client_event_id: 'two' }, id: 'two' })

    removePresenceAction('one')

    expect(getPresenceQueue().map(item => item.id)).toEqual(['two'])
  })
})
