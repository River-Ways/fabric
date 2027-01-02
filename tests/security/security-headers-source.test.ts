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
    const config = JSON.parse(vercel)
    expect(config.git?.deploymentEnabled?.main).toBe(false)
    expect(config.github?.autoAlias).toBe(false)
    expect(config.ignoreCommand).toBe('node scripts/vercel-ignore-command.mjs')
    // A second, contradictory header block is what this guard exists to prevent.
    expect(vercel).not.toContain('Strict-Transport-Security')
  })
})
