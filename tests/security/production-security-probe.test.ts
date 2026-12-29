import { describe, expect, it } from 'vitest'
import { classifyProductionResponse, REQUIRED_PRODUCTION_HEADERS } from '../../scripts/security/production-probe-classification.mjs'

function headers(extra: Record<string, string> = {}, omit: string[] = []): Headers {
  const values = new Map<string, string>()
  for (const name of REQUIRED_PRODUCTION_HEADERS) {
    if (!omit.includes(name)) values.set(name, 'present')
  }
  for (const [name, value] of Object.entries(extra)) values.set(name.toLowerCase(), value)
  // The classifier only needs the standard Headers.entries() contract.
  return values as unknown as Headers
}

describe('production security probe response classification', () => {
  it('classifies a Cloudflare challenge as blocked, never pass', () => {
    const result = classifyProductionResponse({
      url: 'https://app.avenize.com/app',
      status: 403,
      headers: headers({ 'cf-mitigated': 'challenge', 'cf-ray': 'test-ray-BRU', server: 'cloudflare' }),
    })
    expect(result.state).toBe('blocked')
    expect(result.reason).toMatch(/challenge/i)
    expect(result.reason).toMatch(/does not identify which Cloudflare security product/i)
    expect(result.cfMitigated).toBe('challenge')
    expect(result.cfRay).toBe('test-ray-BRU')
    expect(result.server).toBe('cloudflare')
  })

  it('does not pass an un-followed redirect', () => {
    const result = classifyProductionResponse({
      url: 'https://avenize.com/security',
      status: 302,
      headers: headers({ location: 'https://app.avenize.com/login' }),
    })
    expect(result.state).toBe('blocked')
    expect(result.reason).toMatch(/destination response remains unverified/i)
  })

  it('fails an HTTP error even when security headers are present', () => {
    const result = classifyProductionResponse({
      url: 'https://avenize.com/security',
      status: 404,
      headers: headers(),
    })
    expect(result.state).toBe('fail')
  })

  it('fails when any required security header is missing', () => {
    const result = classifyProductionResponse({
      url: 'https://avenize.com/',
      status: 200,
      headers: headers({}, ['content-security-policy']),
    })
    expect(result.state).toBe('fail')
    expect(result.missing).toContain('content-security-policy')
  })

  it('passes only an observed successful response with every required header', () => {
    const result = classifyProductionResponse({
      url: 'https://avenize.com/',
      status: 200,
      headers: headers(),
    })
    expect(result).toMatchObject({ state: 'pass', status: 200, missing: [] })
  })
})
