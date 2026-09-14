import { describe, expect, it } from 'vitest'
import { getCorsHeaders, isAllowedOrigin } from '../../supabase/functions/_shared/cors'

describe('Avenize edge CORS policy', () => {
  it('allows the canonical application origin', () => {
    const req = new Request('https://edge.example', { headers: { Origin: 'https://app.avenize.com' } })
    expect(isAllowedOrigin(req)).toBe(true)
    expect(getCorsHeaders(req)['Access-Control-Allow-Origin']).toBe('https://app.avenize.com')
  })

  it('does not allow arbitrary origins', () => {
    const req = new Request('https://edge.example', { headers: { Origin: 'https://evil.example' } })
    expect(isAllowedOrigin(req)).toBe(false)
  })

  it('never emits a comma-separated Allow-Origin value', () => {
    const value = getCorsHeaders(new Request('https://edge.example'))['Access-Control-Allow-Origin']
    expect(value).not.toContain(',')
  })
})
