import { describe, expect, it } from 'vitest'
import worker, { isDiscoveryContentPath, withSecurityHeaders } from '../../cloudflare/worker'

describe('Cloudflare public discovery Content Signals', () => {
  it.each([
    '/',
    '/pricing',
    '/security',
    '/features/crm',
    '/answers/what-is-avenize',
    '/alternatives/odoo',
    '/compare/avenize-vs-zoho',
    '/resources/business-operating-system',
    '/answers/what-is-avenize/',
  ])('recognises an explicitly published marketing route: %s', (pathname) => {
    expect(isDiscoveryContentPath(pathname)).toBe(true)
  })

  it.each([
    '/features/not-a-published-page',
    '/answers/not-a-published-page',
    '/industry/not-a-published-page',
    '/app',
    '/onboarding',
    '/join/invitation-token',
    '/sign/document-token',
    '/portal/client-token',
    '/quote/private-token',
    '/api/private',
    '/auth/callback',
  ])('does not classify unknown, authenticated, or token-bearing routes: %s', (pathname) => {
    expect(isDiscoveryContentPath(pathname)).toBe(false)
  })

  it('adds Content-Signal to a known public marketing response', () => {
    const response = withSecurityHeaders(new Response('ok'), 'avenize.com', '/answers/what-is-avenize')
    expect(response.headers.get('Content-Signal')).toBe('search=yes, ai-input=yes, ai-train=no')
  })

  it('does not add Content-Signal on the authenticated app host', () => {
    const response = withSecurityHeaders(new Response('ok'), 'app.avenize.com', '/answers/what-is-avenize')
    expect(response.headers.has('Content-Signal')).toBe(false)
  })

  it('does not add Content-Signal to an unknown marketing path', () => {
    const response = withSecurityHeaders(new Response('ok'), 'avenize.com', '/features/not-a-published-page')
    expect(response.headers.has('Content-Signal')).toBe(false)
  })
})

describe('host-specific crawler policy', () => {
  it('keeps the authenticated app hostname disallowed from crawling', async () => {
    const response = await worker.fetch(
      new Request('https://app.avenize.com/robots.txt'),
      { ASSETS: { fetch: async () => new Response('unexpected shared robots file') } },
      {} as never,
    )
    expect(response.status).toBe(200)
    expect(await response.text()).toContain('User-agent: *\\nDisallow: /')
    expect(response.headers.get('X-Robots-Tag')).toBe('noindex, nofollow')
    expect(response.headers.has('Content-Signal')).toBe(false)
  })
})
