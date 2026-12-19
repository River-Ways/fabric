import { describe, expect, it } from 'vitest'
import { resolveBrandThemeTokens, type BrandThemeInput } from '../../../src/lib/brandTheme'

const branding: BrandThemeInput = {
  theme_mode: 'system',
  primary_color: '#FFFFFF',
  accent_color: '#D9A441',
  background_color: '#F7F7F5',
  surface_color: '#FFFFFF',
  text_color: '#171717',
  dark_primary_color: '#7CA8FF',
  dark_accent_color: '#8EDBC0',
  dark_background_color: '#101114',
  dark_surface_color: '#1A1C21',
  dark_text_color: '#F5F5F5',
}

describe('resolveBrandThemeTokens', () => {
  it('uses the light workspace palette when system preference is light', () => {
    const theme = resolveBrandThemeTokens(branding, false)

    expect(theme.dark).toBe(false)
    expect(theme.primary).toBe('#FFFFFF')
    expect(theme.background).toBe('#F7F7F5')
    expect(theme.surface).toBe('#FFFFFF')
    expect(theme.text).toBe('#171717')
    expect(theme.onPrimary).toBe('#111111')
  })

  it('uses the dark workspace palette when system preference is dark', () => {
    const theme = resolveBrandThemeTokens(branding, true)

    expect(theme.dark).toBe(true)
    expect(theme.primary).toBe('#7CA8FF')
    expect(theme.background).toBe('#101114')
    expect(theme.surface).toBe('#1A1C21')
    expect(theme.text).toBe('#F5F5F5')
    expect(theme.onPrimary).toBe('#111111')
  })

  it('honours explicit light and dark choices over system preference', () => {
    expect(resolveBrandThemeTokens({ ...branding, theme_mode: 'light' }, true).dark).toBe(false)
    expect(resolveBrandThemeTokens({ ...branding, theme_mode: 'dark' }, false).dark).toBe(true)
  })

  it('creates valid semantic colour mixes for accents, borders and surfaces', () => {
    const theme = resolveBrandThemeTokens(branding, true)

    expect(theme.primarySoft).toContain('color-mix(in srgb, #7CA8FF')
    expect(theme.accentSoft).toContain('color-mix(in srgb, #8EDBC0')
    expect(theme.border).toContain('color-mix(in srgb, #F5F5F5')
    expect(theme.textSecondary).toContain('color-mix(in srgb, #F5F5F5')
  })
})
