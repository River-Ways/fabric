import { describe, it, expect, vi } from 'vitest'

// Executes the real Cloudflare Worker module against a mock ASSETS binding.
// A source-text assertion cannot prove routing behavior; this runs the handler
// so the marketing-host soft-404 guard is verified by execution, not inspection.
// @ts-expect-error — the worker is a Cloudflare module; esbuild resolves the import.
import worker from '../../../cloudflare/worker.ts'

// Minimal asset binding: serves a "shell" for anything, so if the worker fails
// to 404 an unknown path the test observes a 200 — exactly the production bug.
const env = {
  ASSETS: {
    async fetch(_req: Request) {
      return new Response('<html><head></head><body><title>shell</title></body></html>', {
        status: 200,
        headers: { 'Content-Type': 'text/html' },
      })
    },
  },
} as any

async function status(path: string, host = 'avenize.com') {
  const res = await (worker as any).fetch(new Request(`https://${host}${path}`), env)
  return res.status
}

describe('cloudflare worker marketing-host routing (executed)', () => {
  it('404s an unknown marketing path instead of serving the SPA shell', async () => {
    expect(await status('/this-does-not-exist-xyz')).toBe(404)
    expect(await status('/features/nonexistent')).toBe(404)
    expect(await status('/answers/nope')).toBe(404)
    expect(await status('/alternatives/nope')).toBe(404)
    expect(await status('/compare/nope')).toBe(404)
  })

  it('proxies Google Tag Gateway requests to fps.goog with the configured tag ID', async () => {
    const upstream = vi.fn(async (_request: Request) => new Response('ok', { status: 200 }))
    vi.stubGlobal('fetch', upstream)
    try {
      const res = await (worker as any).fetch(new Request('https://avenize.com/metrics/healthy', { headers: { Cookie: 'sb-auth-token=synthetic-secret', Authorization: 'Bearer synthetic-secret', 'Proxy-Authorization': 'Basic synthetic-secret' } }), env)
      expect(res.status).toBe(200)
      expect(await res.text()).toBe('ok')
      const forwarded = upstream.mock.calls[0][0]
      expect(new URL(forwarded.url).hostname).toBe('fps.goog')
      expect(forwarded.headers.get('X-Gtg-Implementation')).toBe('Snippet')
      expect(forwarded.headers.get('X-Gtg-Tag-Id')).toBe('G-Y3Z19CEEP8')
      expect(forwarded.headers.get('Cookie')).toBeNull()
      expect(forwarded.headers.get('Authorization')).toBeNull()
      expect(forwarded.headers.get('Proxy-Authorization')).toBeNull()
      expect(res.headers.get('Cache-Control')).toBe('no-store')
    } finally {
      vi.unstubAllGlobals()
    }
  })

  it('removes stale byte and validator headers when consent assets are already present', async () => {
    const assets = {
      ASSETS: {
        async fetch() {
          return new Response('<html><head><script src="/marketing-consent.js"></script></head></html>', {
            status: 200,
            headers: {
              'Content-Type': 'text/html',
              'Content-Length': '999',
              'Content-Encoding': 'gzip',
              ETag: '"stale"',
              'Content-MD5': 'stale',
            },
          })
        },
      },
    }
    const res = await (worker as any).fetch(new Request('https://avenize.com/'), assets)
    expect(await res.text()).toContain('/marketing-consent.js')
    expect(res.headers.get('Content-Length')).toBeNull()
    expect(res.headers.get('Content-Encoding')).toBeNull()
    expect(res.headers.get('ETag')).toBeNull()
    expect(res.headers.get('Content-MD5')).toBeNull()
  })

  it('injects the first-party consent UI into static marketing HTML', async () => {
    const res = await (worker as any).fetch(new Request('https://avenize.com/'), env)
    const html = await res.text()
    expect(html).toContain('/marketing-consent.js')
    expect(html).toContain('/marketing-consent.css')
  })

  it('does not inject the static consent UI into React SPA routes', async () => {
    const res = await (worker as any).fetch(new Request('https://avenize.com/book'), env)
    const html = await res.text()
    expect(html).not.toContain('/marketing-consent.js')
  })

  it('still serves the root and known static marketing pages', async () => {
    expect(await status('/')).toBe(200)
    expect(await status('/pricing')).toBe(200)
    expect(await status('/features/crm')).toBe(200)
    expect(await status('/answers/what-is-avenize')).toBe(200)
    expect(await status('/compare/avenize-vs-zoho')).toBe(200)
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
    const res = await (worker as any).fetch(new Request('https://avenize.com/signup'), env)
    expect([307, 308]).toContain(res.status)
    expect(res.headers.get('location')).toContain('app.avenize.com')
  })

  it('does not apply the marketing 404 guard on the app host', async () => {
    expect(await status('/app/anything', 'app.avenize.com')).toBe(200)
  })
})
