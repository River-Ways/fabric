import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { describe, expect, it } from 'vitest'

const worker = readFileSync(resolve(process.cwd(), 'cloudflare/worker.ts'), 'utf8')
const vercel = JSON.parse(readFileSync(resolve(process.cwd(), 'vercel.json'), 'utf8')) as {
  redirects?: Array<{ source: string; destination: string; permanent?: boolean; has?: Array<{ type: string; value: string }> }>
}

describe('marketing origin redirect parity', () => {
  it('does not serve the legacy two-section security artifact from the Worker manifest', () => {
    const manifest = worker.split('const STATIC_MARKETING_PAGES = new Set([', 1)[1]?.split('])', 1)[0] ?? ''
    expect(manifest).not.toContain("'/security'")
    expect(worker).toContain("securityPath === '/security'")
    expect(worker).toContain("securityPath.startsWith('/security/')")
    expect(worker).toContain('https://avenize.com/answers/avenize-security')
  })

  it('redirects the apex Vercel /security route to the canonical security answer', () => {
    expect(vercel.redirects).toEqual(expect.arrayContaining([
      expect.objectContaining({
        source: '/security',
        destination: '/answers/avenize-security',
        permanent: true,
        has: expect.arrayContaining([expect.objectContaining({ type: 'host', value: 'avenize.com' })]),
      }),
      expect.objectContaining({ source: '/security/:path*', destination: '/answers/avenize-security', permanent: true }),
    ]))
  })

  it('redirects unscoped booking but preserves the business-specific route prefix', () => {
    expect(worker).toContain("url.pathname === '/book' || url.pathname === '/book/'")
    expect(worker).toContain("'/book/'")
  })
})
