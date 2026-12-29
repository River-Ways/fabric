import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { describe, expect, it } from 'vitest'

describe('Vercel production deployment guard', () => {
  it('keeps main production deployment disabled while Preview branches remain eligible', () => {
    const config = JSON.parse(readFileSync(resolve(process.cwd(), 'vercel.json'), 'utf8'))

    expect(config.git?.deploymentEnabled).toEqual({ main: false })
  })

  it('checks the actual Vercel deploymentEnabled.main setting in the Cloudflare verifier', () => {
    const verifier = readFileSync(
      resolve(process.cwd(), 'scripts/verify-cloudflare-production.mjs'),
      'utf8',
    )

    expect(verifier).toContain('vercelConfig?.git?.deploymentEnabled?.main === false')
    expect(verifier).toContain('Vercel main-branch Git deployments are disabled')
  })
})
