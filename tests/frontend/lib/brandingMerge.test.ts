import { describe, expect, it } from 'vitest'
import { mergeBrandingWithDefaults } from '../../../src/lib/BrandingContext'

describe('branding response merge', () => {
  it('preserves valid theme defaults when the API returns null fields', () => {
    const merged = mergeBrandingWithDefaults({
      primary_color: null as unknown as string,
      background_color: null as unknown as string,
      font_family: null as unknown as string,
    })

    expect(merged.primary_color).toBe('rgb(6, 74, 143)')
    expect(merged.background_color).toBe('rgb(247, 249, 252)')
    expect(merged.font_family).toBe('default')
  })

  it('still prefers explicit non-null branding values', () => {
    const merged = mergeBrandingWithDefaults({
      primary_color: '#123456',
      font_family: 'Inter',
    })

    expect(merged.primary_color).toBe('#123456')
    expect(merged.font_family).toBe('Inter')
  })
})
