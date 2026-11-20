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

  it('allows Cloudflare Insights without relaxing executable script policy', () => {
    const scriptSrc = worker.match(/script-src ([^;]+)/)?.[1] ?? ''
    expect(scriptSrc).toContain('https://static.cloudflareinsights.com')
    expect(scriptSrc).not.toContain("'unsafe-inline'")
    expect(scriptSrc).not.toContain("'unsafe-eval'")
  })

  it('keeps untrusted PR verification free of deployment credentials', () => {
    const previewWorkflow = read('.github/workflows/cloudflare-preview.yml')
    expect(previewWorkflow).not.toContain('CLOUDFLARE_API_TOKEN')
    expect(previewWorkflow).not.toContain('CLOUDFLARE_ACCOUNT_ID')
    expect(previewWorkflow).not.toMatch(/wrangler[^\\n]*deploy/)
    expect(previewWorkflow).toContain('actions/upload-artifact@')
    expect(previewWorkflow).toContain('No Cloudflare Worker was deployed')
  })

  it('keeps vercel.json fail-closed with no competing header policy', () => {
    const vercel = read('vercel.json')
    expect(vercel).toContain('"deploymentEnabled": false')
    // A second, contradictory header block is what this guard exists to prevent.
    expect(vercel).not.toContain('Strict-Transport-Security')
  })
})
