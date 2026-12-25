import { describe, expect, it } from 'vitest'
import fs from 'node:fs'

const read = (p: string) => fs.readFileSync(p, 'utf8')

describe('Cloudflare production and Vercel preview security headers remain enforced', () => {
  const worker = read('cloudflare/worker.ts')
  const vercel = JSON.parse(read('vercel.json'))
  const REQUIRED = [
    'Strict-Transport-Security',
    'X-Content-Type-Options',
    'X-Frame-Options',
    'Referrer-Policy',
    'Cross-Origin-Opener-Policy',
    'Permissions-Policy',
  ]

  it('enforces the Cloudflare production security header contract', () => {
    for (const header of REQUIRED) expect(worker).toContain(header)
    expect(worker).toContain('https://connect.facebook.net')
  })

  it('defines independent Vercel preview headers and Meta Pixel CSP allowance', () => {
    const headers = vercel.headers.flatMap((entry: { headers: Array<{key:string;value:string}> }) => entry.headers)
    for (const name of REQUIRED) expect(headers.some((header: {key:string}) => header.key === name)).toBe(true)
    const csp = headers.find((header: {key:string}) => header.key === 'Content-Security-Policy')?.value ?? ''
    expect(csp).toContain('https://connect.facebook.net')
    expect(vercel.git.deploymentEnabled.main).toBe(false)
    expect(vercel.git.deploymentEnabled['release/*']).toBe(false)
    expect(vercel.git.deploymentEnabled['hotfix/*']).toBe(false)
    expect(vercel.git.deploymentEnabled['*']).toBe(false)
  })
})
