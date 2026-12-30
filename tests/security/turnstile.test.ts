import { describe, expect, it, vi } from 'vitest'
import { verifyTurnstileToken } from '../../supabase/functions/_shared/turnstile'

describe('Turnstile server verification', () => {
  it('fails closed when the token or secret is missing', async () => {
    const fetcher = vi.fn()
    await expect(verifyTurnstileToken('', 'secret', '203.0.113.9', fetcher)).resolves.toBe(false)
    await expect(verifyTurnstileToken('token', '', '203.0.113.9', fetcher)).resolves.toBe(false)
    expect(fetcher).not.toHaveBeenCalled()
  })

  it('posts the token, secret and trusted edge IP to Siteverify', async () => {
    const fetcher = vi.fn().mockResolvedValue(new Response(
      JSON.stringify({ success: true }),
      { status: 200, headers: { 'Content-Type': 'application/json' } },
    ))
    await expect(verifyTurnstileToken('turnstile-token', 'server-secret', '203.0.113.9', fetcher)).resolves.toBe(true)
    const [url, init] = fetcher.mock.calls[0] as [string, RequestInit]
    expect(url).toBe('https://challenges.cloudflare.com/turnstile/v0/siteverify')
    expect(init.method).toBe('POST')
    const body = init.body as URLSearchParams
    expect(body.get('secret')).toBe('server-secret')
    expect(body.get('response')).toBe('turnstile-token')
    expect(body.get('remoteip')).toBe('203.0.113.9')
  })

  it('rejects unsuccessful Siteverify responses', async () => {
    const fetcher = vi.fn().mockResolvedValue(new Response(
      JSON.stringify({ success: false, 'error-codes': ['invalid-input-response'] }),
      { status: 200, headers: { 'Content-Type': 'application/json' } },
    ))
    await expect(verifyTurnstileToken('invalid-token', 'server-secret', null, fetcher)).resolves.toBe(false)
  })

  it('fails closed on HTTP errors and network failures', async () => {
    const httpError = vi.fn().mockResolvedValue(new Response('unavailable', { status: 503 }))
    const networkError = vi.fn().mockRejectedValue(new Error('network unavailable'))
    await expect(verifyTurnstileToken('token', 'secret', null, httpError)).resolves.toBe(false)
    await expect(verifyTurnstileToken('token', 'secret', null, networkError)).resolves.toBe(false)
  })
})
