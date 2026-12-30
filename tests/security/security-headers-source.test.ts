import { describe, expect, it } from 'vitest'
import fs from 'node:fs'

const read = (p: string) => fs.readFileSync(p, 'utf8')

// The Cloudflare Worker remains the production header source. Vercel is
// enabled only for fail-closed PR Preview builds; automatic aliases and
// competing response-header policies remain disabled.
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

  it('keeps Vercel PR previews isolated from production headers and domains', () => {
    const vercel = JSON.parse(read('vercel.json'))
    expect(vercel.git.deploymentEnabled).toBe(true)
    expect(vercel.github.autoAlias).toBe(false)
    expect(vercel.ignoreCommand).toBe('node scripts/vercel-ignore-command.mjs')
    expect(vercel.buildCommand).toBe('node scripts/vercel-build.mjs')
    expect(vercel.headers).toBeUndefined()
    const policy = read('scripts/vercel-preview-policy.mjs')
    expect(policy).toContain("environment === 'preview'")
    expect(policy).toContain("branch !== 'main'")
    expect(policy).toContain('VERCEL_GIT_PULL_REQUEST_ID')
  })
})
