import { describe, it, expect } from 'vitest'

// Executes the real Cloudflare Worker module against a mock ASSETS binding.
// A source-text assertion cannot prove routing behavior; this runs the handler
// so the marketing-host soft-404 guard is verified by execution, not inspection.
// @ts-expect-error — the worker is a Cloudflare module; esbuild resolves the import.
import worker from '../../../cloudflare/worker.ts'

// Minimal asset binding: serves a "shell" for anything, so if the worker fails
// to 404 an unknown path the test observes a 200 — exactly the production bug.
const env = {
  HEALTHCHECK_TOKEN: 'test-healthcheck-token-0123456789abcdef',
  ASSETS: {
    async fetch(_req: Request) {
      return new Response('<html><title>shell</title></html>', {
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
describe('cloudflare worker authenticated healthcheck (executed)', () => {
  it('fails closed when the healthcheck secret is absent or invalid', async () => {
    const request = new Request('https://app.avenize.com/_internal/health')
    const missingSecret = await (worker as any).fetch(request, { ASSETS: env.ASSETS })
    expect(missingSecret.status).toBe(404)
    const invalid = await (worker as any).fetch(new Request(request.url, {
      headers: { Authorization: 'Bearer wrong-token-value-that-is-long-enough-12345' },
    }), env)
    expect(invalid.status).toBe(404)
  })

  it('returns minimal no-store health evidence only with the configured bearer token', async () => {
    const response = await (worker as any).fetch(new Request('https://app.avenize.com/_internal/health', {
      headers: { Authorization: 'Bearer test-healthcheck-token-0123456789abcdef' },
    }), env)
    expect(response.status).toBe(200)
    expect(response.headers.get('cache-control')).toBe('no-store')
    expect(await response.json()).toEqual({ status: 'ok', worker: 'avenize' })
  })

  it('does not expose the healthcheck on the marketing host or non-GET methods', async () => {
    const headers = { Authorization: 'Bearer test-healthcheck-token-0123456789abcdef' }
    const marketing = await (worker as any).fetch(new Request('https://avenize.com/_internal/health', { headers }), env)
    const post = await (worker as any).fetch(new Request('https://app.avenize.com/_internal/health', { method: 'POST', headers }), env)
    expect(marketing.status).toBe(404)
    expect(post.status).toBe(200) // app SPA fallback, not the health endpoint
  })
})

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
