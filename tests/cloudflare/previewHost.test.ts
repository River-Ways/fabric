import { describe, expect, it, vi } from 'vitest'
import worker from '../../cloudflare/worker'

function makeEnv() {
  const requests: Request[] = []
  const env = {
    ASSETS: {
      fetch: vi.fn(async (request: Request) => {
        requests.push(request)
        return new Response('preview asset', { status: 200 })
      }),
    },
  }
  return { env, requests }
}

describe('Cloudflare Workers.dev preview routing', () => {
  it('serves the real public marketing homepage without redirecting to production', async () => {
    const { env, requests } = makeEnv()
    const response = await worker.fetch(new Request('https://branch.fabric.workers.dev/'), env as never)

    expect(response.status).toBe(200)
    expect(requests).toHaveLength(1)
    expect(new URL(requests[0].url).pathname).toBe('/marketing/index.html')
    expect(response.headers.get('X-Robots-Tag')).toBe('noindex, nofollow')
    expect(response.headers.get('Cache-Control')).toContain('no-store')
    expect(response.headers.get('Location')).toBeNull()
  })

  it('serves the interactive product explorer from the SPA shell on the preview origin', async () => {
    const { env, requests } = makeEnv()
    const response = await worker.fetch(
      new Request('https://branch.fabric.workers.dev/experience'),
      env as never,
    )

    expect(response.status).toBe(200)
    expect(new URL(requests[0].url).pathname).toBe('/index.html')
    expect(response.headers.get('X-Robots-Tag')).toBe('noindex, nofollow')
  })

  it('keeps preview sign-in routes on the preview origin', async () => {
    const { env, requests } = makeEnv()
    const response = await worker.fetch(
      new Request('https://branch.fabric.workers.dev/login'),
      env as never,
    )

    expect(response.status).toBe(200)
    expect(new URL(requests[0].url).pathname).toBe('/index.html')
    expect(response.headers.get('Location')).toBeNull()
  })

  it('allows the Cloudflare Web Analytics beacon without weakening inline-script policy', async () => {
    const { env } = makeEnv()
    const response = await worker.fetch(new Request('https://branch.fabric.workers.dev/'), env as never)
    const policy = response.headers.get('Content-Security-Policy') ?? ''

    const scriptSrc = policy.split(';').map((part) => part.trim()).find((part) => part.startsWith('script-src ')) ?? ''
    expect(scriptSrc).toContain('https://static.cloudflareinsights.com')
    expect(scriptSrc).not.toContain("'unsafe-inline'")
  })

  it('returns a real 404 for unknown preview paths', async () => {
    const { env, requests } = makeEnv()
    const response = await worker.fetch(
      new Request('https://branch.fabric.workers.dev/not-a-real-route'),
      env as never,
    )

    expect(response.status).toBe(404)
    expect(requests).toHaveLength(0)
    expect(response.headers.get('X-Robots-Tag')).toBe('noindex, nofollow')
  })
})
