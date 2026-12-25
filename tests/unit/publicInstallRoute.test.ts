// @vitest-environment node
import { describe, expect, it, vi } from 'vitest'
import worker from '../../cloudflare/worker'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

describe('public installation routes', () => {
  const env = () => ({
    ASSETS: {
      fetch: vi.fn(async (request: Request) => new Response(new URL(request.url).pathname)),
    },
  })

  it('serves /download and /download/ from the official static download page', async () => {
    for (const path of ['/download', '/download/']) {
      const assets = env()
      const response = await worker.fetch!(new Request(`https://avenize.com${path}`), assets as never, {} as never)
      expect(response.status).toBe(200)
      expect(await response.text()).toBe('/download/index.html')
      expect(response.headers.get('X-Frame-Options')).toBe('DENY')
    }
  })

  it('redirects the marketing install URL to the public app install route', async () => {
    const response = await worker.fetch!(
      new Request('https://avenize.com/install?source=download'),
      env() as never,
      {} as never,
    )
    expect(response.status).toBe(308)
    expect(response.headers.get('Location')).toBe('https://app.avenize.com/install?source=download')
  })

  it('serves the app shell for the install route without requiring a login redirect', async () => {
    const assets = env()
    const response = await worker.fetch!(
      new Request('https://app.avenize.com/install'),
      assets as never,
      {} as never,
    )
    expect(response.status).toBe(200)
    expect(await response.text()).toBe('/index.html')
  })

  it('keeps the install instructions public and the download page canonical', () => {
    const app = readFileSync(resolve(process.cwd(), 'src/App.tsx'), 'utf8')
    const download = readFileSync(resolve(process.cwd(), 'public/download/index.html'), 'utf8')
    expect(app).toContain('<Route path="/install" element={<InstallPage />} />')
    expect(app).not.toContain('<Route path="/install" element={guarded(<InstallPage />)} />')
    expect(download).toContain('<link rel="canonical" href="https://avenize.com/download">')
    expect(download).toContain('https://app.avenize.com/install')
  })
})
