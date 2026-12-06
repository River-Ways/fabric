import { describe, expect, it } from 'vitest'
import { clearPendingInvite, readPendingInviteToken, storePendingInviteToken } from '../../../src/lib/pendingInvite'

function createStorage(): Storage {
  const values = new Map<string, string>()
  return {
    get length() { return values.size },
    clear: () => values.clear(),
    key: (index: number) => [...values.keys()][index] ?? null,
    getItem: (key: string) => values.get(key) ?? null,
    setItem: (key: string, value: string) => { values.set(key, value) },
    removeItem: (key: string) => { values.delete(key) },
  } as Storage
}

describe('pending team invitation handoff', () => {
  it('persists and reads an invitation token across the MFA redirect', () => {
    const storage = createStorage()
    expect(storePendingInviteToken('invite-token-123', storage)).toBe(true)
    expect(readPendingInviteToken(storage)).toBe('invite-token-123')
  })

  it('rejects blank tokens and malformed storage', () => {
    const storage = createStorage()
    expect(storePendingInviteToken('   ', storage)).toBe(false)
    storage.setItem('avenize_pending_invite', '{invalid')
    expect(readPendingInviteToken(storage)).toBeNull()
  })

  it('clears a consumed invitation token', () => {
    const storage = createStorage()
    storePendingInviteToken('invite-token-123', storage)
    clearPendingInvite(storage)
    expect(readPendingInviteToken(storage)).toBeNull()
  })
})
