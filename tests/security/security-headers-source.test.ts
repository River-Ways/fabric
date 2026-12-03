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
})

describe('consent-gated measurement CSP', () => {
  const worker = read('cloudflare/worker.ts')
  const csp = worker.match(/Content-Security-Policy', "([^"]+)"/)?.[1] ?? ''

  it('permits only the explicitly required analytics and marketing script origins', () => {
    const scriptSrc = csp.split(';').map((directive) => directive.trim())
      .find((directive) => directive.startsWith('script-src '))
      ?.split(/\\s+/).slice(1) ?? []
    expect(scriptSrc).toEqual([
      "'self'",
      'https://www.googletagmanager.com',
      'https://static.cloudflareinsights.com',
      'https://connect.facebook.net',
    ])
  })

  it('does not weaken connect-src beyond the existing policy', () => {
    expect(csp).toContain("connect-src 'self' https: wss:")
  })
})

describe('Cloudflare analytics production build wiring', () => {
  it('passes the public site token only into the trusted production build', () => {
    const workflow = read('.github/workflows/cloudflare-production.yml')
    const tokenLine = 'VITE_CLOUDFLARE_WEB_ANALYTICS_TOKEN: ${{ secrets.VITE_CLOUDFLARE_WEB_ANALYTICS_TOKEN }}'
    expect(workflow.split(tokenLine)).toHaveLength(2)
  })
})
