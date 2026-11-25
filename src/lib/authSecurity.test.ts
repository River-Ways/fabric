import { beforeEach, describe, expect, it, vi } from 'vitest'

const rpc = vi.hoisted(() => vi.fn())
vi.mock('./supabase', () => ({ supabase: { rpc } }))

const flush = async () => {
  await Promise.resolve()
  await Promise.resolve()
}

describe('security event logging diagnostics', () => {
  beforeEach(() => {
    rpc.mockReset()
    vi.restoreAllMocks()
    vi.resetModules()
  })

  it('renders safe lockout messages for invalid retry intervals', async () => {
    const { rateLimitMessage } = await import('./authSecurity')
    expect(rateLimitMessage({ allowed: false, attempts: 5, retryAfterSeconds: Infinity }, 'login'))
      .toBe('Too many login attempts. Try again in 1 minute.')
    expect(rateLimitMessage({ allowed: false, attempts: 5, retryAfterSeconds: Number.NaN }, 'login'))
      .toBe('Too many login attempts. Try again in 1 minute.')
    expect(rateLimitMessage({ allowed: false, attempts: 5, retryAfterSeconds: -30 }, 'login'))
      .toBe('Too many login attempts. Try again in 1 minute.')
  })

  it('does not reuse a mutable fallback verdict between requests', async () => {
    vi.spyOn(console, 'warn').mockImplementation(() => {})
    rpc.mockResolvedValue({ data: null, error: { message: 'unavailable' } })
    const { checkAuthRateLimit } = await import('./authSecurity')
    const opts = { maxAttempts: 5, windowSeconds: 60, lockoutSeconds: 300 }
    const first = await checkAuthRateLimit('first@example.com', 'login', opts)
    first.allowed = false
    first.attempts = 999
    const second = await checkAuthRateLimit('second@example.com', 'login', opts)
    expect(second).toEqual({ allowed: true, attempts: 0, retryAfterSeconds: 0 })
    expect(second).not.toBe(first)
  })

  it('preserves a valid lockout verdict returned as a PostgREST row array', async () => {
    rpc.mockResolvedValue({ data: [{ allowed: false, attempts: 5, retry_after: 120 }], error: null })
    const warning = vi.spyOn(console, 'warn').mockImplementation(() => {})
    const { checkAuthRateLimit, rateLimitMessage } = await import('./authSecurity')
    const result = await checkAuthRateLimit('person@example.com', 'login', {
      maxAttempts: 5, windowSeconds: 60, lockoutSeconds: 300,
    })
    expect(result).toEqual({ allowed: false, attempts: 5, retryAfterSeconds: 120 })
    expect(rateLimitMessage(result, 'login')).toContain('2 minutes')
    expect(warning).not.toHaveBeenCalled()
  })

  it('preserves a lockout returned by failure recording', async () => {
    const warning = vi.spyOn(console, 'warn').mockImplementation(() => {})
    rpc.mockResolvedValue({ data: [{ allowed: false, attempts: 6, retry_after: 300 }], error: null })
    const { recordAuthFailure } = await import('./authSecurity')
    const result = await recordAuthFailure('person@example.com', 'login', {
      maxAttempts: 5, windowSeconds: 60, lockoutSeconds: 300,
    })
    expect(result).toEqual({ allowed: false, attempts: 6, retryAfterSeconds: 300 })
    expect(warning).not.toHaveBeenCalled()
  })

  it('rejects ambiguous multi-row security verdicts', async () => {
    const { normalizeRateLimitRows } = await import('./authSecurity')
    expect(normalizeRateLimitRows([
      { allowed: true, attempts: 0, retry_after: 0 },
      { allowed: false, attempts: 5, retry_after: 300 },
    ])).toBeNull()
  })

  it('normalizes malformed rate-limit counters to safe display values', async () => {
    const { normalizeRateLimitRows } = await import('./authSecurity')
    expect(normalizeRateLimitRows([{ allowed: false, attempts: -1, retry_after: Number.NaN }])).toEqual({
      allowed: false, attempts: 0, retryAfterSeconds: 0,
    })
    expect(normalizeRateLimitRows({ allowed: false, attempts: Infinity, retry_after: -10 })).toEqual({
      allowed: false, attempts: 0, retryAfterSeconds: 0,
    })
    expect(normalizeRateLimitRows([])).toBeNull()
  })

  it('diagnoses malformed check RPC responses without exposing the identifier', async () => {
    const warning = vi.spyOn(console, 'warn').mockImplementation(() => {})
    rpc.mockResolvedValue({ data: [{ allowed: 'invalid' }], error: null })
    const { checkAuthRateLimit } = await import('./authSecurity')
    const result = await checkAuthRateLimit('private@example.com', 'login', {
      maxAttempts: 5, windowSeconds: 60, lockoutSeconds: 300,
    })
    expect(result.allowed).toBe(true)
    expect(warning).toHaveBeenCalledOnce()
    expect(warning.mock.calls.flat().join(' ')).not.toContain('private@example.com')
  })

  it('diagnoses malformed failure-record RPC responses', async () => {
    const warning = vi.spyOn(console, 'warn').mockImplementation(() => {})
    rpc.mockResolvedValue({ data: [], error: null })
    const { recordAuthFailure } = await import('./authSecurity')
    const result = await recordAuthFailure('private@example.com', 'login', {
      maxAttempts: 5, windowSeconds: 60, lockoutSeconds: 300,
    })
    expect(result.allowed).toBe(true)
    expect(warning).toHaveBeenCalledOnce()
    expect(warning.mock.calls.flat().join(' ')).not.toContain('private@example.com')
  })

  it('redacts and deduplicates failed rate-limit checks', async () => {
    const warning = vi.spyOn(console, 'warn').mockImplementation(() => {})
    rpc.mockResolvedValue({ data: null, error: { message: 'secret database detail' } })
    const { checkAuthRateLimit } = await import('./authSecurity')
    const opts = { maxAttempts: 5, windowSeconds: 60, lockoutSeconds: 300 }
    const first = await checkAuthRateLimit('private@example.com', 'login', opts)
    const second = await checkAuthRateLimit('private@example.com', 'login', opts)
    expect(first.allowed).toBe(true)
    expect(second.allowed).toBe(true)
    expect(warning).toHaveBeenCalledOnce()
    const output = warning.mock.calls.flat().join(' ')
    expect(output).not.toContain('secret database detail')
    expect(output).not.toContain('private@example.com')
  })

  it('reports reset RPC response errors without interrupting authentication', async () => {
    const warning = vi.spyOn(console, 'warn').mockImplementation(() => {})
    rpc.mockResolvedValue({ data: null, error: { message: 'private reset details' } })
    const { resetAuthRateLimit } = await import('./authSecurity')
    await expect(resetAuthRateLimit('private@example.com', 'login')).resolves.toBeUndefined()
    expect(warning).toHaveBeenCalledOnce()
    const output = warning.mock.calls.flat().join(' ')
    expect(output).not.toContain('private reset details')
    expect(output).not.toContain('private@example.com')
  })

  it('reports rejected reset RPC requests without throwing', async () => {
    const warning = vi.spyOn(console, 'warn').mockImplementation(() => {})
    rpc.mockRejectedValue(new Error('private reset rejection'))
    const { resetAuthRateLimit } = await import('./authSecurity')
    await expect(resetAuthRateLimit('private@example.com', 'login')).resolves.toBeUndefined()
    expect(warning).toHaveBeenCalledOnce()
    expect(warning.mock.calls.flat().join(' ')).not.toContain('private reset rejection')
  })

  it('does not warn when the RPC succeeds', async () => {
    const warning = vi.spyOn(console, 'warn').mockImplementation(() => {})
    rpc.mockResolvedValue({ data: null, error: null })
    const { logSecurityEvent } = await import('./authSecurity')
    logSecurityEvent('login_failed', 'person@example.com', false)
    await flush()
    expect(rpc).toHaveBeenCalledWith('log_security_event', expect.objectContaining({
      p_event_type: 'login_failed', p_success: false,
    }))
    expect(warning).not.toHaveBeenCalled()
  })

  it('warns without leaking caller email or server error on RPC failure', async () => {
    const warning = vi.spyOn(console, 'warn').mockImplementation(() => {})
    rpc.mockResolvedValue({ data: null, error: { message: 'private server details' } })
    const { logSecurityEvent } = await import('./authSecurity')
    logSecurityEvent('login_failed', 'private@example.com', false, { token: 'secret-value' })
    await flush()
    expect(warning).toHaveBeenCalled()
    const output = warning.mock.calls.flat().join(' ')
    expect(output).not.toContain('private@example.com')
    expect(output).not.toContain('private server details')
    expect(output).not.toContain('secret-value')
  })

  it('limits repeated audit failure warnings to one per page load', async () => {
    const warning = vi.spyOn(console, 'warn').mockImplementation(() => {})
    rpc.mockResolvedValue({ data: null, error: { message: 'private server details' } })
    const { logSecurityEvent } = await import('./authSecurity')
    logSecurityEvent('login_failed', 'one@example.com', false)
    logSecurityEvent('login_failed', 'two@example.com', false)
    await flush()
    expect(rpc).toHaveBeenCalledTimes(2)
    expect(warning).toHaveBeenCalledOnce()
  })

  it('handles an empty audit RPC response without an unhandled rejection', async () => {
    const warning = vi.spyOn(console, 'warn').mockImplementation(() => {})
    rpc.mockResolvedValue(null)
    const { logSecurityEvent } = await import('./authSecurity')
    expect(() => logSecurityEvent('login_failed', 'private@example.com', false)).not.toThrow()
    await flush()
    expect(warning).toHaveBeenCalledOnce()
    expect(warning.mock.calls.flat().join(' ')).not.toContain('private@example.com')
  })

  it('handles synchronous RPC invocation failures without exposing details', async () => {
    const warning = vi.spyOn(console, 'warn').mockImplementation(() => {})
    rpc.mockImplementation(() => { throw new Error('private synchronous details') })
    const { logSecurityEvent } = await import('./authSecurity')
    expect(() => logSecurityEvent('login_failed', 'private@example.com', false)).not.toThrow()
    expect(warning).toHaveBeenCalledOnce()
    expect(warning.mock.calls.flat().join(' ')).not.toContain('private synchronous details')
    expect(warning.mock.calls.flat().join(' ')).not.toContain('private@example.com')
  })

  it('handles rejected RPC requests without an unhandled rejection', async () => {
    const warning = vi.spyOn(console, 'warn').mockImplementation(() => {})
    rpc.mockRejectedValue(new Error('private rejected details'))
    const { logSecurityEvent } = await import('./authSecurity')
    expect(() => logSecurityEvent('login_failed', 'person@example.com', false)).not.toThrow()
    await flush()
    expect(warning).toHaveBeenCalledOnce()
    expect(warning.mock.calls.flat().join(' ')).not.toContain('private rejected details')
  })
})
