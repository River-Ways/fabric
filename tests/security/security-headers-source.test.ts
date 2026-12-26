import { describe, expect, it } from 'vitest'
import fs from 'node:fs'

const read = (p: string) => fs.readFileSync(p, 'utf8')

// The Cloudflare Worker is the production header source. vercel.json is a
// Preview-only validation config with no header block. A launch-audit that
// reads only vercel.json must not report it as the production enforcement point
// for "Add security headers" or "Force HTTPS". These assertions pin the Worker
// as the production source of truth while preserving the Preview safety boundary.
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
    const config = JSON.parse(vercel) as {
      git?: { deploymentEnabled?: Record<string, boolean> }
      headers?: unknown
    }
    expect(config.git?.deploymentEnabled).toEqual({ main: false })
    expect(config.headers).toBeUndefined()
    expect(config).not.toHaveProperty('ignoreCommand')
    // A second, contradictory header block is what this guard exists to prevent.
    expect(vercel).not.toContain('Strict-Transport-Security')
  })
})
