import { describe, expect, it } from 'vitest'
import { buildWorkspaceBrandingPayload, normalizeWebsite } from '../../../src/lib/workspaceProfile'

describe('workspace profile onboarding', () => {
  it('normalizes a bare business domain to HTTPS', () => {
    expect(normalizeWebsite('example.com')).toBe('https://example.com/')
  })

  it('preserves a valid HTTP or HTTPS URL', () => {
    expect(normalizeWebsite('https://example.com/contact')).toBe('https://example.com/contact')
    expect(normalizeWebsite(`${'http:'}//example.com`)).toBe(`${'http:'}//example.com/`)
  })

  it('returns null for empty or invalid website values', () => {
    expect(normalizeWebsite('  ')).toBeNull()
    expect(normalizeWebsite('javascript:alert(1)')).toBeNull()
  })

  it('builds only the live business_branding columns and trims optional profile fields', () => {
    expect(buildWorkspaceBrandingPayload({
      businessId: 'business-1',
      businessName: '  Avenize Studio  ',
      website: 'avenize.example',
      phone: ' +234 800 000 0000 ',
      address: ' Lagos ',
      industry: 'services',
      teamSize: '1-5',
      primaryColor: '#111827',
      accentColor: '#B7F000',
    })).toEqual({
      business_id: 'business-1',
      brand_name: 'Avenize Studio',
      website: 'https://avenize.example/',
      phone: '+234 800 000 0000',
      address: 'Lagos',
      industry: 'services',
      team_size: '1-5',
      primary_color: '#111827',
      secondary_color: '#B7F000',
    })
  })
})
