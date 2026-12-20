import { describe, expect, it } from 'vitest'
import { toBusinessBrandingPayload } from '../../../src/lib/brandingPersistence'

describe('workspace branding persistence', () => {
  it('maps editor values to the supported business_branding schema', () => {
    const payload = toBusinessBrandingPayload('business-1', {
      brand_name: 'Avenize Client',
      tagline: 'Work better',
      custom_name: 'Client Workspace',
      custom_tagline: null,
      logo_url: '/logo.png',
      favicon_url: '/favicon.png',
      og_image_url: '/og.png',
      primary_color: '#111111',
      accent_color: '#C6FF00',
      font_family: 'Hanken Grotesk Variable',
      button_style: 'rounded',
      website: 'https://example.com',
      phone: '+2348000000000',
      email: 'hello@example.com',
      address: 'Lagos',
      social_links: { linkedin: 'https://linkedin.com/company/example' },
    }, '2026-12-04T12:00:00.000Z')

    expect(payload).toEqual({
      business_id: 'business-1',
      brand_name: 'Client Workspace',
      tagline: 'Work better',
      logo_url: '/logo.png',
      favicon_url: '/favicon.png',
      og_image_url: '/og.png',
      primary_color: '#111111',
      secondary_color: '#C6FF00',
      heading_font: 'Hanken Grotesk Variable',
      button_style: 'rounded',
      website: 'https://example.com',
      phone: '+2348000000000',
      email: 'hello@example.com',
      address: 'Lagos',
      social_links: { linkedin: 'https://linkedin.com/company/example' },
      updated_at: '2026-12-04T12:00:00.000Z',
    })
    expect(payload).not.toHaveProperty('theme_mode')
    expect(payload).not.toHaveProperty('background_color')
    expect(payload).not.toHaveProperty('border_radius')
    expect(payload).not.toHaveProperty('logo_dark_url')
  })

  it('clears the heading font when the default font is selected', () => {
    const payload = toBusinessBrandingPayload('business-1', {
      brand_name: null, tagline: null, custom_name: null, custom_tagline: null,
      logo_url: null, favicon_url: null, og_image_url: null,
      primary_color: '#111111', accent_color: '#C6FF00',
      font_family: 'default', button_style: 'rounded',
      website: null, phone: null, email: null, address: null, social_links: {},
    }, '2026-12-04T12:00:00.000Z')
    expect(payload.heading_font).toBeNull()
  })
})
