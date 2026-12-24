import { describe, it, expect, vi, afterEach } from 'vitest'

// Executes the real Cloudflare Worker module against a mock ASSETS binding.
// This proves host routing, consent-asset injection, and the first-party tag
// proxy behavior rather than relying on source-text assertions.
// @ts-expect-error — the worker is a Cloudflare module; esbuild resolves the import.
import worker from '../../../cloudflare/worker.ts'

const html = '<!doctype html><html><head><title>shell</title></head><body></body></html>'
const makeEnv = (pixelId?: string) => ({
  META_PIXEL_ID: pixelId,
  ASSETS: {
    async fetch(_req: Request) {
      return new Response(html, {
        status: 200,
        headers: { 'Content-Type': 'text/html; charset=utf-8' },
      })
    },
  },
}) as any

async function status(path: string, host = 'avenize.com', env = makeEnv()) {
  const res = await (worker as any).fetch(new Request(`https://${host}${path}`), env)
  return res.status
}

afterEach(() => {
  vi.unstubAllGlobals()
})

describe('cloudflare worker marketing-host routing (executed)', () => {
  it('404s an unknown marketing path instead of serving the SPA shell', async () => {
    expect(await status('/this-does-not-exist-xyz')).toBe(404)
    expect(await status('/features/nonexistent')).toBe(404)
    expect(await status('/answers/nope')).toBe(404)
    expect(await status('/alternatives/nope')).toBe(404)
    expect(await status('/compare/nope')).toBe(404)
  })

  it('still serves the root and known static marketing pages', async () => {
    expect(await status('/')).toBe(200)
    expect(await status('/pricing')).toBe(200)
    expect(await status('/features/crm')).toBe(200)
    expect(await status('/answers/what-is-avenize')).toBe(200)
    expect(await status('/compare/avenize-vs-zoho')).toBe(200)
  })

  it('injects consent UI and only a validated public Pixel ID into static marketing HTML', async () => {
    const res = await (worker as any).fetch(new Request('https://avenize.com/'), makeEnv('1234567890'))
    const body = await res.text()
    expect(body).toContain('<meta name="meta-pixel-id" content="1234567890">')
    expect(body).toContain('/marketing-consent.css')
    expect(body).toContain('/marketing-consent.js')
    expect(body).not.toContain('GTM-P5V9QWQX')
    expect(body).not.toContain('static.cloudflareinsights.com')
    expect(res.headers.get('content-security-policy')).toContain("script-src 'self' https://connect.facebook.net")
    expect(res.headers.get('content-security-policy')).not.toContain('www.googletagmanager.com')
  })

  it('does not inject an invalid Pixel ID into static marketing HTML', async () => {
    const res = await (worker as any).fetch(new Request('https://avenize.com/'), makeEnv('not-a-pixel-id'))
    const body = await res.text()
    expect(body).not.toContain('meta-pixel-id')
    expect(body).toContain('/marketing-consent.js')
  })

  it('keeps legitimate public SPA routes reachable on the marketing host', async () => {
    for (const path of ['/book', '/leads', '/growth', '/resources', '/knowledge', '/contact', '/privacy', '/terms', '/cookies', '/download']) {
      expect(await status(path), path).toBe(200)
    }
  })

  it('keeps token-bearing customer links reachable', async () => {
    expect(await status('/sign/abc123')).toBe(200)
    expect(await status('/join/invite1')).toBe(200)
    expect(await status('/portal/invite/tok')).toBe(200)
    expect(await status('/quote/tok')).toBe(200)
    expect(await status('/book/my-slug')).toBe(200)
    expect(await status('/industry/retail')).toBe(200)
  })

  it('never 404s real build artifacts', async () => {
    expect(await status('/assets/index-abc.js')).toBe(200)
    expect(await status('/robots.txt')).toBe(200)
    expect(await status('/sitemap.xml')).toBe(200)
    expect(await status('/favicon.svg')).toBe(200)
    expect(await status('/manifest.json')).toBe(200)
    expect(await status('/tesseract/worker.min.js')).toBe(200)
    expect(await status('/delete-account.html')).toBe(200)
  })

  it('redirects app paths on the marketing host to the app host', async () => {
    const res = await (worker as any).fetch(new Request('https://avenize.com/signup'), makeEnv())
    expect([307, 308]).toContain(res.status)
    expect(res.headers.get('location')).toContain('app.avenize.com')
  })

  it('does not apply the marketing 404 guard on the app host', async () => {
    expect(await status('/app/anything', 'app.avenize.com')).toBe(200)
  })

  it('proxies the first-party Google tag without forwarding cookies, credentials, IP or geolocation', async () => {
    const upstream = vi.fn(async (_request: Request) => new Response('ok', { status: 200, headers: { 'Content-Type': 'application/javascript' } }))
    vi.stubGlobal('fetch', upstream)
    const request = new Request('https://app.avenize.com/metrics/?id=G-Y3Z19CEEP8', {
      headers: {
        Accept: '*/*',
        'Content-Type': 'application/x-www-form-urlencoded',
        'User-Agent': 'Avenize-Test',
        Cookie: 'session=private',
        Authorization: 'Bearer private',
        'CF-Connecting-IP': '203.0.113.7',
        'X-Forwarded-For': '203.0.113.7',
        'X-Forwarded-Geolocation': 'lat=6.5;long=3.3',
      },
    })
    const response = await (worker as any).fetch(request, makeEnv())
    expect(response.status).toBe(200)
    expect(upstream).toHaveBeenCalledTimes(1)
    const upstreamRequest = upstream.mock.calls[0][0] as Request
    expect(new URL(upstreamRequest.url).hostname).toBe('fps.goog')
    expect(upstreamRequest.headers.get('x-gtg-tag-id')).toBe('G-Y3Z19CEEP8')
    expect(upstreamRequest.headers.get('x-gtg-implementation')).toBe('Snippet')
    for (const header of ['cookie', 'authorization', 'cf-connecting-ip', 'x-forwarded-for', 'x-forwarded-geolocation']) {
      expect(upstreamRequest.headers.has(header), header).toBe(false)
    }
  })

  it('redacts sensitive page URLs and direct-identity fields before forwarding measurement', async () => {
    const upstream = vi.fn(async (_request: Request) => new Response('ok', { status: 200 }))
    vi.stubGlobal('fetch', upstream)
    const pageLocation = 'https://app.avenize.com/auth/callback?token=invite-secret&utm_source=email&utm_campaign=private%40example.com&email=private%40example.com#fragment'
    const referrer = 'https://mail.example.com/?email=private%40example.com'
    const tokenPathLocation = 'https://app.avenize.com/portal/invite/opaque-token?token=path-secret&utm_source=email'
    const query = new URLSearchParams({
      en: 'page_view',
      dl: pageLocation,
      dr: referrer,
      'ep.email': 'private@example.com',
    })
    const body = new URLSearchParams({
      en: 'page_view',
      dl: pageLocation,
      dr: referrer,
      'ep.phone': '+2348000000000',
      'ep.user_id': 'internal-user-uuid',
      'ep.page_location': tokenPathLocation,
    })
    const request = new Request(\`https://app.avenize.com/metrics/g/collect?\${query.toString()}\`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/x-www-form-urlencoded', Cookie: 'session=private' },
      body: body.toString(),
    })

    const response = await (worker as any).fetch(request, makeEnv())
    expect(response.status).toBe(200)
    expect(upstream).toHaveBeenCalledTimes(1)
    const upstreamRequest = upstream.mock.calls[0][0] as Request
    const queryParams = new URL(upstreamRequest.url).searchParams
    expect(queryParams.get('dl')).toBe('https://app.avenize.com/auth/callback?utm_source=email')
    expect(queryParams.get('dr')).toBe('https://mail.example.com/')
    expect(queryParams.has('ep.email')).toBe(false)

    const bodyParams = new URLSearchParams(await upstreamRequest.text())
    expect(bodyParams.get('dl')).toBe('https://app.avenize.com/auth/callback?utm_source=email')
    expect(bodyParams.get('dr')).toBe('https://mail.example.com/')
    expect(bodyParams.get('ep.page_location')).toBe('https://app.avenize.com/portal/?utm_source=email')
    expect(bodyParams.has('ep.phone')).toBe(false)
    expect(bodyParams.has('ep.user_id')).toBe(false)
    expect(upstreamRequest.headers.has('cookie')).toBe(false)
  })

  it('fails closed on unknown measurement body encodings', async () => {
    const upstream = vi.fn(async (_request: Request) => new Response('ok'))
    vi.stubGlobal('fetch', upstream)
    const request = new Request('https://app.avenize.com/metrics/g/collect', {
      method: 'POST',
      headers: { 'Content-Type': 'application/octet-stream' },
      body: 'uninspectable-private-payload',
    })
    const response = await (worker as any).fetch(request, makeEnv())
    expect(response.status).toBe(415)
    expect(upstream).not.toHaveBeenCalled()
  })

  it('rejects an unexpected measurement ID and unsupported proxy methods', async () => {
    const upstream = vi.fn(async (_request: Request) => new Response('ok'))
    vi.stubGlobal('fetch', upstream)
    const invalid = await (worker as any).fetch(new Request('https://app.avenize.com/metrics/?id=G-OTHER'), makeEnv())
    const unsupported = await (worker as any).fetch(new Request('https://app.avenize.com/metrics/?id=G-Y3Z19CEEP8', { method: 'PUT' }), makeEnv())
    expect(invalid.status).toBe(404)
    expect(unsupported.status).toBe(405)
    expect(upstream).not.toHaveBeenCalled()
  })
})
