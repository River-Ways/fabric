import { describe, expect, it } from 'vitest'
import fs from 'node:fs'

const read = (p: string) => fs.readFileSync(p, 'utf8')

// The Cloudflare Worker remains the production header source until an
// explicitly approved cutover. Vercel is Preview-only: main stays disabled,
// auto-aliasing stays off, and no competing header policy is declared here.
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
