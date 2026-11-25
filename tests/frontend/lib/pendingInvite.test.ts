import { describe, expect, it, beforeEach, afterEach } from 'vitest'
import {
  PENDING_INVITE_TTL_MS,
  clearPendingInvite,
  readPendingInvite,
  rememberPendingInvite,
} from '../../../src/lib/pendingInvite'

const KEY = 'avenize_pending_invite'

describe('pendingInvite record', () => {
  beforeEach(() => window.localStorage.clear())
  afterEach(() => window.localStorage.clear())

  it('round-trips the invite token and its context', () => {
    rememberPendingInvite({ token: 'tok_1234567890', businessName: 'Ada Works', role: 'staff' })

    const record = readPendingInvite()
    expect(record?.token).toBe('tok_1234567890')
    expect(record?.businessName).toBe('Ada Works')
    expect(record?.role).toBe('staff')
  })

  it('stores no credential beyond the single-use token', () => {
    rememberPendingInvite({ token: 'tok_1234567890', businessName: 'Ada Works', role: 'staff' })

    const raw = window.localStorage.getItem(KEY) ?? ''
    for (const forbidden of ['password', 'access_token', 'refresh_token', 'session', 'jwt']) {
      expect(raw.toLowerCase()).not.toContain(forbidden)
    }
  })

  it('uses localStorage so the record survives the new tab an emailed link opens', () => {
    // sessionStorage is per-tab; an invite confirmed from a mail client lands in a
    // tab that never saw Join.tsx, so the record has to outlive the tab.
    rememberPendingInvite({ token: 'tok_1234567890' })
    expect(window.localStorage.getItem(KEY)).not.toBeNull()
    expect(window.sessionStorage.getItem(KEY)).toBeNull()
  })

  it('ignores a blank token', () => {
    rememberPendingInvite({ token: '   ' })
    expect(readPendingInvite()).toBeNull()
  })

  it('expires a stale record and clears it', () => {
    rememberPendingInvite({ token: 'tok_1234567890' }, 1_000)
    expect(readPendingInvite(1_000 + PENDING_INVITE_TTL_MS + 1)).toBeNull()
    expect(window.localStorage.getItem(KEY)).toBeNull()
  })

  it('treats a foreign record version as absent and clears it', () => {
    window.localStorage.setItem(KEY, JSON.stringify({ v: 1, token: 'tok_old', recordedAt: Date.now() }))
    expect(readPendingInvite()).toBeNull()
    expect(window.localStorage.getItem(KEY)).toBeNull()
  })

  it('treats corrupt JSON as absent and clears it', () => {
    window.localStorage.setItem(KEY, '{not json')
    expect(readPendingInvite()).toBeNull()
    expect(window.localStorage.getItem(KEY)).toBeNull()
  })

  it('treats a malformed record as absent and clears it', () => {
    window.localStorage.setItem(KEY, JSON.stringify({ v: 2, token: '', recordedAt: 'soon' }))
    expect(readPendingInvite()).toBeNull()
    expect(window.localStorage.getItem(KEY)).toBeNull()
  })

  it('clears the record on demand', () => {
    rememberPendingInvite({ token: 'tok_1234567890' })
    clearPendingInvite()
    expect(readPendingInvite()).toBeNull()
  })
})
