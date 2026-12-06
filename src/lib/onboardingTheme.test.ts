import { describe, expect, it } from 'vitest'
import { getOnboardingTheme, resolveOnboardingThemePreset } from './onboardingTheme'

describe('onboarding appearance presets', () => {
  it('exposes the three supported theme palettes', () => {
    expect(getOnboardingTheme('midnight')?.background).toBe('#111827')
    expect(getOnboardingTheme('slate')?.surface).toBe('#1E293B')
    expect(getOnboardingTheme('midnight')?.surfaceElevated).toBe('#1F2937')
    expect(getOnboardingTheme('cloud')?.text).toBe('#111827')
  })

  it('rejects unknown or tampered theme identifiers', () => {
    expect(getOnboardingTheme('url(javascript:alert(1))')).toBeNull()
    expect(resolveOnboardingThemePreset('unknown')).toBeNull()
  })

  it('recovers presets saved by the previous onboarding implementation', () => {
    expect(resolveOnboardingThemePreset(null, '#111827', '#FFFFFF')).toBe('midnight')
    expect(resolveOnboardingThemePreset(null, '#0f172a', '#ffffff')).toBe('slate')
    expect(resolveOnboardingThemePreset(null, '#FFFFFF', '#111827')).toBe('cloud')
  })

  it('prefers the validated preset over legacy values', () => {
    expect(resolveOnboardingThemePreset('slate', '#FFFFFF', '#111827')).toBe('slate')
  })
})
