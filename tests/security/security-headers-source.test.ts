import { describe, expect, it } from 'vitest'
import fs from 'node:fs'

const read = (p: string) => fs.readFileSync(p, 'utf8')

// The Cloudflare Worker is the production header source. vercel.json is a
// fail-closed legacy stub with no header block. A launch-audit that read only
// vercel.json therefore reported a false FAIL for "Add security headers" and
// "Force HTTPS". These assertions pin the real source of truth so the audit
// cannot silently drift back to the retired host.
describe('production security headers are owned by the Cloudflare Worker', () => {
  const worker = read('cloudflare/worker.ts')

  const REQUIRED = [
    'Strict-Transport-Security',
    'X-Content-Type-Options',
    'X-Frame-Options',
    'Referrer-Policy',
    'Cross-Origin-Opener-Policy',
    'Permissions-Policy',
  ]

  it('declares every required production security header', () => {
    for (const header of REQUIRED) expect(worker).toContain(header)
  })

  it('keeps vercel.json fail-closed with no competing header policy', () => {
    const vercel = read('vercel.json')
    expect(vercel).toContain('"deploymentEnabled": false')
    // A second, contradictory header block is what this guard exists to prevent.
    expect(vercel).not.toContain('Strict-Transport-Security')
  })
  it('allows the Cloudflare Web Analytics beacon without weakening the script policy', () => {
    const csp = worker.match(/Content-Security-Policy', "([^"]+)"/)?.[1] ?? ''
    expect(csp).toContain("script-src 'self' https://www.googletagmanager.com https://static.cloudflareinsights.com")
    expect(csp).not.toContain("script-src 'self' https:")
    expect(csp).toContain("connect-src 'self' https: wss:")
  })

})


describe('static HTML is compatible with the production script-src policy', () => {
  it('keeps executable marketing and download scripts external', () => {
    for (const path of ['public/marketing/index.html', 'public/download/index.html']) {
      const html = read(path)
      const executableInline = [...html.matchAll(/<script\\b([^>]*)>([\\s\\S]*?)<\\/script>/gi)]
        .filter((match) => !/\\bsrc\\s*=/.test(match[1]))
        .filter((match) => !/\\btype\\s*=\\s*["']application\\/ld\\+json["']/i.test(match[1]))
      expect(executableInline, path).toHaveLength(0)
    }
  })

  it('loads the extracted behavior from same-origin assets', () => {
    expect(read('public/marketing/index.html')).toContain('src="/marketing/relationships.js"')
    expect(read('public/download/index.html')).toContain('src="/download/install.js"')
  })
})
