import { describe, expect, it, beforeEach, vi, afterEach } from 'vitest'
import {
  PENDING_VERIFICATION_TTL_MS,
  clearPendingVerification,
  readPendingVerification,
  rememberPendingVerification,
} from '../../../src/lib/signupVerificationRecovery'

const KEY = 'avenize_pending_verification'

describe('signupVerificationRecovery', () => {
  beforeEach(() => {
    window.sessionStorage.clear()
    vi.restoreAllMocks()
  })

  afterEach(() => {
    window.sessionStorage.clear()
  })

  it('restores the address and workspace name after a refresh', () => {
    rememberPendingVerification({ email: 'ada@example.com', businessName: 'Ada Works' }, 1_000)

    const record = readPendingVerification(1_000)

    expect(record?.email).toBe('ada@example.com')
    expect(record?.businessName).toBe('Ada Works')
  })

  it('stores only the address and workspace name — never a credential', () => {
    rememberPendingVerification({ email: 'ada@example.com', businessName: 'Ada Works' }, 1_000)

    const raw = window.sessionStorage.getItem(KEY) ?? ''
    const parsed = JSON.parse(raw)

    expect(Object.keys(parsed).sort()).toEqual(['businessName', 'email', 'recordedAt', 'v'])
    expect(raw).not.toMatch(/password|token|session|secret|otp|pin/i)
  })

  it('ignores extra properties a caller tries to smuggle in', () => {
    rememberPendingVerification(
      { email: 'ada@example.com', businessName: 'Ada Works', password: 'hunter2' } as never,
      1_000,
    )

    expect(window.sessionStorage.getItem(KEY)).not.toMatch(/hunter2/)
    expect(Object.keys(JSON.parse(window.sessionStorage.getItem(KEY) ?? '{}')).sort()).toEqual([
      'businessName',
      'email',
      'recordedAt',
      'v',
    ])
  })

  it('trims the address so a stray space cannot break resend', () => {
    rememberPendingVerification({ email: '  ada@example.com  ', businessName: ' Ada Works ' }, 1_000)

    expect(readPendingVerification(1_000)?.email).toBe('ada@example.com')
    expect(readPendingVerification(1_000)?.businessName).toBe('Ada Works')
  })

  it('expires the record after 24 hours and clears it', () => {
    rememberPendingVerification({ email: 'ada@example.com', businessName: 'Ada Works' }, 1_000)

    expect(readPendingVerification(1_000 + PENDING_VERIFICATION_TTL_MS)).not.toBeNull()
    expect(readPendingVerification(1_000 + PENDING_VERIFICATION_TTL_MS + 1)).toBeNull()
    expect(window.sessionStorage.getItem(KEY)).toBeNull()
  })

  it('discards a corrupt record and clears the slot', () => {
    window.sessionStorage.setItem(KEY, '{not json')

    expect(readPendingVerification(1_000)).toBeNull()
    expect(window.sessionStorage.getItem(KEY)).toBeNull()
  })

  it('discards a record from a foreign schema version', () => {
    window.sessionStorage.setItem(
      KEY,
      JSON.stringify({ v: 99, email: 'ada@example.com', businessName: 'Ada Works', recordedAt: 1_000 }),
    )

    expect(readPendingVerification(1_000)).toBeNull()
    expect(window.sessionStorage.getItem(KEY)).toBeNull()
  })

  it('discards a record missing its required fields', () => {
    window.sessionStorage.setItem(KEY, JSON.stringify({ v: 1, email: 'ada@example.com', recordedAt: 1_000 }))

    expect(readPendingVerification(1_000)).toBeNull()
  })

  it('clears the record on request', () => {
    rememberPendingVerification({ email: 'ada@example.com', businessName: 'Ada Works' }, 1_000)
    clearPendingVerification()

    expect(readPendingVerification(1_000)).toBeNull()
  })

  it('never throws when storage is unavailable', () => {
    const getItem = vi.spyOn(Storage.prototype, 'getItem').mockImplementation(() => {
      throw new Error('SecurityError')
    })
    const setItem = vi.spyOn(Storage.prototype, 'setItem').mockImplementation(() => {
      throw new Error('SecurityError')
    })
    const removeItem = vi.spyOn(Storage.prototype, 'removeItem').mockImplementation(() => {
      throw new Error('SecurityError')
    })

    expect(() => rememberPendingVerification({ email: 'ada@example.com', businessName: 'X' }, 1_000)).not.toThrow()
    expect(readPendingVerification(1_000)).toBeNull()
    expect(() => clearPendingVerification()).not.toThrow()

    getItem.mockRestore()
    setItem.mockRestore()
    removeItem.mockRestore()
  })

  it('does not record an empty address, which could never be resent', () => {
    rememberPendingVerification({ email: '   ', businessName: 'Ada Works' }, 1_000)

    expect(window.sessionStorage.getItem(KEY)).toBeNull()
  })

  it('scopes the record to the browser session, not persistent storage', () => {
    window.localStorage.clear()
    rememberPendingVerification({ email: 'ada@example.com', businessName: 'Ada Works' }, 1_000)

    expect(window.localStorage.getItem(KEY)).toBeNull()
    expect(window.sessionStorage.getItem(KEY)).not.toBeNull()
  })
})
