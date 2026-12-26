import { describe, expect, it } from 'vitest'
import worker from '../../../cloudflare/worker'

type TestEnv = {
  ASSETS: {
    fetch: (request: Request) => Promise<Response>
  }
}

const handler = worker as unknown as {
  fetch: (request: Request, env: TestEnv) => Promise<Response>
}

function testEnv(): TestEnv {
  return {
    ASSETS: {
      fetch: async () => new Response('<html>preview</html>', {
        headers: { 'Content-Type': 'text/html; charset=utf-8' },
      }),
    },
  }
}

describe('Cloudflare Worker host security headers', () => {
  it('marks public Workers Preview hosts noindex and no-store', async () => {
    const response = await handler.fetch(
      new Request('https://avenize-pr-1120.example.workers.dev/'),
      testEnv(),
    )

    expect(response.headers.get('X-Robots-Tag')).toBe('noindex, nofollow')
    expect(response.headers.get('Cache-Control')).toContain('no-store')
  })

  it('keeps the canonical marketing host indexable and cacheable', async () => {
    const response = await handler.fetch(
      new Request('https://avenize.com/'),
      testEnv(),
    )

    expect(response.headers.get('X-Robots-Tag')).toBeNull()
    expect(response.headers.get('Cache-Control')).toContain('max-age=300')
  })
})
