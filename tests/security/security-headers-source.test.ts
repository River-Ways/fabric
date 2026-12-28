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

  it('keeps Vercel Preview-only with production disabled and no competing header policy', () => {
    const vercel = JSON.parse(read('vercel.json'))
    expect(vercel.git.deploymentEnabled).toEqual({ main: false })
    expect(vercel.github.autoAlias).toBe(false)
    expect(vercel.ignoreCommand).toContain('vercel-ignore-command.mjs')
    expect(vercel.headers).toBeUndefined()
    expect(JSON.stringify(vercel)).not.toContain('Strict-Transport-Security')
  })
})
