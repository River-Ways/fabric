import { describe, expect, it } from 'vitest'
import { handleMetricsGateway } from '../../cloudflare/metricsGateway'

describe('Cloudflare first-party measurement gateway', () => {
  it('forwards only to fps.goog and strips direct identifiers and private headers', async () => {
    let calledUrl = ''
    let calledInit: RequestInit | undefined
    const fetcher: typeof fetch = async (input, init) => {
      calledUrl = String(input)
      calledInit = init
      return new Response('measurement-ok', { status: 200, headers: { 'content-type': 'text/plain' } })
    }
    const page = 'https://avenize.com/sign/opaque-token?email=person%40example.com&utm_source=blog'
    const query = new URLSearchParams({
      v: '2',
      tid: 'G-Y3Z19CEEP8',
      en: 'page_view',
      dl: page,
      email: 'person@example.com',
    })
    const request = new Request(`https://avenize.com/metrics/g/collect?${query}`, {
      headers: {
        accept: '*/*',
        'user-agent': 'Avenize-Test',
        cookie: 'session=private',
        authorization: 'Bearer private',
        referer: 'https://private.example/',
        'x-forwarded-for': '192.0.2.1',
      },
    })

    const response = await handleMetricsGateway(request, fetcher)
    expect(response.status).toBe(200)
    expect(await response.text()).toBe('measurement-ok')

    const target = new URL(calledUrl)
    expect(target.origin).toBe('https://fps.goog')
    expect(target.pathname).toBe('/metrics/g/collect')
    expect(target.searchParams.has('path')).toBe(false)
    expect(target.searchParams.has('email')).toBe(false)
    expect(target.searchParams.get('dl')).toBe('https://avenize.com/sign/?utm_source=blog')

    const headers = new Headers(calledInit?.headers)
    expect(headers.get('accept')).toBe('*/*')
    expect(headers.get('user-agent')).toBe('Avenize-Test')
    expect(headers.get('cookie')).toBeNull()
    expect(headers.get('authorization')).toBeNull()
    expect(headers.get('referer')).toBeNull()
    expect(headers.get('x-forwarded-for')).toBeNull()
    expect(headers.get('x-gtg-implementation')).toBe('Snippet')
    expect(headers.get('x-gtg-tag-id')).toBe('G-Y3Z19CEEP8')
    expect(response.headers.get('cache-control')).toBe('no-store')
    expect(response.headers.get('x-robots-tag')).toBe('noindex, nofollow')
  })

  it('sanitizes JSON POST bodies before forwarding', async () => {
    let forwardedBody = ''
    const fetcher: typeof fetch = async (_input, init) => {
      forwardedBody = String(init?.body ?? '')
      return new Response(null, { status: 204 })
    }
    const request = new Request('https://app.avenize.com/metrics/g/collect?v=2&tid=G-Y3Z19CEEP8', {
      method: 'POST',
      headers: { 'content-type': 'application/json', cookie: 'private=1' },
      body: JSON.stringify({
        event_name: 'page_view',
        email: 'person@example.com',
        page_location: 'https://avenize.com/quote/opaque-token?email=person%40example.com&utm_source=partner',
      }),
    })

    const response = await handleMetricsGateway(request, fetcher)
    const payload = JSON.parse(forwardedBody)
    expect(response.status).toBe(204)
    expect(payload.email).toBeUndefined()
    expect(payload.page_location).toBe('https://avenize.com/quote/?utm_source=partner')
  })

  it('rejects unsupported methods, encodings, oversized bodies and invalid gateway paths', async () => {
    const neverFetch: typeof fetch = async () => {
      throw new Error('must not reach upstream')
    }
    const method = await handleMetricsGateway(new Request('https://avenize.com/metrics/g/collect', { method: 'PUT' }), neverFetch)
    expect(method.status).toBe(405)
    expect(method.headers.get('allow')).toBe('GET, POST, HEAD')

    const encoding = await handleMetricsGateway(new Request('https://avenize.com/metrics/g/collect', {
      method: 'POST',
      headers: { 'content-type': 'application/octet-stream' },
      body: 'raw',
    }), neverFetch)
    expect(encoding.status).toBe(415)

    const oversized = await handleMetricsGateway(new Request('https://avenize.com/metrics/g/collect', {
      method: 'POST',
      headers: { 'content-type': 'text/plain' },
      body: 'x'.repeat(1_000_001),
    }), neverFetch)
    expect(oversized.status).toBe(413)

    const invalid = await handleMetricsGateway(new Request('https://avenize.com/metrics/?id=wrong'), neverFetch)
    expect(invalid.status).toBe(404)
  })

  it('rejects upstream redirects and reports upstream failures without leaking details', async () => {
    const redirecting: typeof fetch = async () => new Response(null, {
      status: 302,
      headers: { location: 'https://attacker.example/' },
    })
    const redirected = await handleMetricsGateway(new Request('https://avenize.com/metrics/g/collect?v=2'), redirecting)
    expect(redirected.status).toBe(502)
    expect(await redirected.text()).toBe('Measurement Gateway Redirect Rejected')

    const failing: typeof fetch = async () => { throw new Error('private upstream detail') }
    const failed = await handleMetricsGateway(new Request('https://avenize.com/metrics/g/collect?v=2'), failing)
    expect(failed.status).toBe(502)
    expect(await failed.text()).toBe('Measurement Gateway Unavailable')
  })
})
