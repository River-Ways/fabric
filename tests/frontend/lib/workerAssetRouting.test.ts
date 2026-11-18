import { describe, it, expect } from 'vitest'
import { readFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { dirname, resolve } from 'node:path'
// @ts-expect-error — the worker is a Cloudflare module; esbuild resolves the import.
import worker from '../../../cloudflare/worker.ts'

const here = dirname(fileURLToPath(import.meta.url))
const wrangler = JSON.parse(readFileSync(resolve(here, '../../../wrangler.jsonc'), 'utf8'))

// Records every asset path the Worker asks the ASSETS binding for, so the test
// can prove the Worker resolves static pages and the SPA shell itself rather
// than relying on Cloudflare's implicit asset fallback.
function recordingEnv() {
  const requested: string[] = []
  return {
    requested,
    env: {
      ASSETS: {
        async fetch(req: Request) {
          const url = new URL(req.url)
          requested.push(url.pathname)
          return new Response('<html><title>shell</title></html>', {
            status: 200,
            headers: { 'Content-Type': 'text/html' },
          })
        },
      },
    } as any,
  }
}

async function run(path: string, host: string) {
  const { requested, env } = recordingEnv()
  const res = await (worker as any).fetch(new Request(`https://${host}${path}`), env)
  return { res, requested }
}

// The live production defect (2026-10-13): Cloudflare's default html_handling
// canonicalises an explicit `/x/index.html` asset fetch into a 307 to `/x/`.
// The Worker's marketing fetch requests `/x/index.html`, so every SEO route
// 307'd to itself (an infinite loop) and `/` 307'd to `/marketing/`, which does
// not exist (404). Disabling html_handling is what removes the redirect; these
// assertions lock that config and the Worker behaviour that depends on it.
describe('cloudflare asset handling (regression guard)', () => {
  it('disables implicit html_handling so explicit /index.html fetches are never 307-canonicalised', () => {
    expect(wrangler.assets.html_handling).toBe('none')
  })

  it('keeps the Worker first in the request path for every route, including /assets/*', () => {
    // The Worker is what assigns `Cache-Control: public, max-age=31536000,
    // immutable` to content-hashed assets. Excluding `/assets/*` from
    // run_worker_first hands those requests straight to the asset server, which
    // serves `max-age=0, must-revalidate` -- a repeat visitor then re-downloads
    // the entire JS/CSS bundle on every page load. The Worker must see them.
    expect(wrangler.assets.run_worker_first).toContain('/*')
    expect(wrangler.assets.run_worker_first).not.toContain('!/assets/*')
  })

  it('applies the immutable cache policy to content-hashed assets', async () => {
    const { res } = await run('/assets/index-abc123.js', 'avenize.com')
    expect(res.headers.get('cache-control')).toBe('public, max-age=31536000, immutable')
  })

  it('keeps hashed assets cacheable on the app host while the shell stays fresh', async () => {
    const asset = await run('/assets/index-abc123.js', 'app.avenize.com')
    expect(asset.res.headers.get('cache-control')).toBe('public, max-age=31536000, immutable')
    // The shell must not be cached, or a new deployment would not be picked up.
    const shell = await run('/app/crm', 'app.avenize.com')
    expect(shell.res.headers.get('cache-control')).toBe('private, no-cache, no-store, must-revalidate')
  })

  it('keeps the app host noindex and its security headers on asset responses', async () => {
    const { res } = await run('/assets/index-abc123.js', 'app.avenize.com')
    // Caching an asset must never relax the host-level indexing or security policy.
    expect(res.headers.get('x-robots-tag')).toBe('noindex, nofollow')
    expect(res.headers.get('x-frame-options')).toBe('DENY')
    expect(res.headers.get('strict-transport-security')).toContain('max-age=')
  })

  it('resolves a marketing SEO page by fetching its own /index.html asset', async () => {
    const { res, requested } = await run('/pricing', 'avenize.com')
    expect(res.status).toBe(200)
    expect(requested).toContain('/pricing/index.html')
  })

  it('resolves the marketing homepage from /marketing/index.html', async () => {
    const { requested } = await run('/', 'avenize.com')
    expect(requested).toContain('/marketing/index.html')
  })

  it('serves the SPA shell explicitly on the app host instead of the implicit fallback', async () => {
    const { res, requested } = await run('/app/crm', 'app.avenize.com')
    expect(res.status).toBe(200)
    expect(requested).toContain('/index.html')
  })

  // The Experience Atelier is a public SPA route on the marketing host. If it
  // is ever dropped from the Worker's SPA allowlist the route silently becomes
  // a hard 404 for every visitor arriving from an ad or a shared link — the
  // exact soft-404 class this guard exists to prevent.
  it('resolves /experience on the marketing host (served the SPA shell, not a 404)', async () => {
    const { res } = await run('/experience', 'avenize.com')
    // The marketing host hands a known SPA route to the asset server, whose
    // single-page-application fallback returns the shell. The property that
    // matters is that it is NOT the hard 404 the unknown-path guard produces.
    expect(res.status).toBe(200)
  })

  it('still 404s an unknown marketing-host path (no soft-404 regression)', async () => {
    const { res } = await run('/definitely-not-a-page', 'avenize.com')
    expect(res.status).toBe(404)
  })
})
