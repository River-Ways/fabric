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

  it('keeps the Worker first in the request path for non-asset routes', () => {
    expect(wrangler.assets.run_worker_first).toContain('/*')
    expect(wrangler.assets.run_worker_first).toContain('!/assets/*')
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
})
