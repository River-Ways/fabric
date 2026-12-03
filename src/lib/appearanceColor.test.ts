import { describe, expect, it } from 'vitest'
import { accessibleAccent, DEFAULT_PERSONAL_ACCENT } from './appearanceColor'

function contrastRatio(foreground: string, background: string): number {
  const luminance = (hex: string) => {
    const channels = hex.slice(1).match(/.{2}/g)!.map((part) => parseInt(part, 16) / 255)
    const linear = channels.map((channel) => channel <= 0.04045 ? channel / 12.92 : ((channel + 0.055) / 1.055) ** 2.4)
    return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
  }
  const values = [luminance(foreground), luminance(background)].sort((a, b) => b - a)
  return (values[0] + 0.05) / (values[1] + 0.05)
}

describe('accessible personal accent', () => {
  it('uses the canonical default for malformed stored values', () => {
    expect(accessibleAccent('lime', '#FFFFFF', DEFAULT_PERSONAL_ACCENT)).toBe(DEFAULT_PERSONAL_ACCENT)
  })

  it('preserves a user accent that already meets contrast', () => {
    expect(accessibleAccent('#C9FA00', '#08070C', DEFAULT_PERSONAL_ACCENT)).toBe('#C9FA00')
  })

  it('adjusts a low-contrast accent to meet the minimum contrast ratio', () => {
    const adjusted = accessibleAccent('#C9FA00', '#FFFFFF', DEFAULT_PERSONAL_ACCENT)
    expect(adjusted).not.toBe('#C9FA00')
    expect(contrastRatio(adjusted, '#FFFFFF')).toBeGreaterThanOrEqual(4.5)
  })
})
