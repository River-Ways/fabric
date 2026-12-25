import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'

describe('Turnstile content-security-policy contract', () => {
  it('allows the Cloudflare challenge script and frame without unsafe-inline', () => {
    const worker = readFileSync('cloudflare/worker.ts', 'utf8')
    const match = worker.match(/headers\.set\('Content-Security-Policy',\s*"([^"]+)"/)
    expect(match?.[1]).toBeTruthy()
    expect(match?.[1]).toMatch(/script-src[^;]*https:\/\/challenges\.cloudflare\.com/)
    expect(match?.[1]).toMatch(/frame-src[^;]*https:\/\/challenges\.cloudflare\.com/)
    expect(match?.[1]).toMatch(/connect-src[^;]*https:\/\/challenges\.cloudflare\.com/)
    expect(match?.[1]).not.toMatch(/script-src[^;]*unsafe-inline/)
  })
})
