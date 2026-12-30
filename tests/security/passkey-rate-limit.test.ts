import { describe, expect, it, vi } from 'vitest'
import { consumePasskeyRateLimit } from '../../supabase/functions/_shared/passkey-rate-limit'

describe('passkey IP rate limiter', () => {
  it('hashes the trusted client IP and does not persist a raw address', async () => {
    const rpc = vi.fn().mockResolvedValue({ data: [{ allowed: true, attempts: 1, retry_after: 0 }], error: null })
    const result = await consumePasskeyRateLimit(
      new Headers({ 'cf-connecting-ip': '203.0.113.9' }),
      { rpc },
      'passkey_login',
      { maxAttempts: 10, windowSeconds: 300, lockoutSeconds: 900 },
    )
    expect(result.allowed).toBe(true)
    const args = rpc.mock.calls[0][1] as { p_identifier: string }
    expect(args.p_identifier).not.toContain('203.0.113.9')
    expect(args.p_identifier).toMatch(/^passkey-ip-v1:[0-9a-f]{64}$/)
  })

  it('fails closed if a trusted edge IP is missing or malformed', async () => {
    const rpc = vi.fn()
    const absent = await consumePasskeyRateLimit(new Headers(), { rpc }, 'passkey_login', {
      maxAttempts: 10, windowSeconds: 300, lockoutSeconds: 900,
    })
    const malformed = await consumePasskeyRateLimit(new Headers({ 'cf-connecting-ip': '1.2.3.4, 5.6.7.8' }), { rpc }, 'passkey_login', {
      maxAttempts: 10, windowSeconds: 300, lockoutSeconds: 900,
    })
    expect(absent).toMatchObject({ allowed: false, status: 503 })
    expect(malformed).toMatchObject({ allowed: false, status: 503 })
    expect(rpc).not.toHaveBeenCalled()
  })

  it('never trusts a client-supplied X-Forwarded-For address', async () => {
    const rpc = vi.fn()
    const result = await consumePasskeyRateLimit(
      new Headers({ 'x-forwarded-for': '203.0.113.9' }),
      { rpc },
      'passkey_login',
      { maxAttempts: 10, windowSeconds: 300, lockoutSeconds: 900 },
    )
    expect(result).toMatchObject({ allowed: false, status: 503 })
    expect(rpc).not.toHaveBeenCalled()
  })

  it('fails closed on RPC errors and malformed rows', async () => {
    const denied = await consumePasskeyRateLimit(new Headers({ 'cf-connecting-ip': '203.0.113.9' }), {
      rpc: vi.fn().mockResolvedValue({ data: [{ allowed: false, retry_after: 120 }], error: null }),
    }, 'passkey_login', { maxAttempts: 10, windowSeconds: 300, lockoutSeconds: 900 })
    expect(denied).toMatchObject({ allowed: false, status: 429, retryAfter: 120 })

    const error = await consumePasskeyRateLimit(new Headers({ 'cf-connecting-ip': '203.0.113.9' }), {
      rpc: vi.fn().mockResolvedValue({ data: null, error: new Error('database unavailable') }),
    }, 'passkey_login', { maxAttempts: 10, windowSeconds: 300, lockoutSeconds: 900 })
    expect(error).toMatchObject({ allowed: false, status: 503 })
  })
})
