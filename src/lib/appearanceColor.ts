/**
 * Pure personal-accent color utilities.
 * Product palette values live in the CSS token foundation; this module only
 * validates user-selected accents and computes a contrast-safe variant.
 */
export const DEFAULT_PERSONAL_ACCENT = '#C9FA00'

function contrastRatio(foreground: string, background: string): number {
  const luminance = (hex: string) => {
    const channels = hex.slice(1).match(/.{2}/g)?.map((part) => parseInt(part, 16) / 255) || [0, 0, 0]
    const linear = channels.map((channel) => channel <= 0.04045 ? channel / 12.92 : ((channel + 0.055) / 1.055) ** 2.4)
    return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
  }
  const values = [luminance(foreground), luminance(background)].sort((a, b) => b - a)
  return (values[0] + 0.05) / (values[1] + 0.05)
}

export function accessibleAccent(hex: string, background: string, fallback: string): string {
  if (!/^#[0-9a-fA-F]{6}$/.test(hex)) return fallback
  if (contrastRatio(hex, background) >= 4.5) return hex
  const channels = [1, 3, 5].map((index) => parseInt(hex.slice(index, index + 2), 16))
  const darkenAccent = contrastRatio('#000000', background) > contrastRatio('#FFFFFF', background)
  const target = darkenAccent ? 0 : 255
  let low = 0
  let high = 1
  let best = channels
  for (let iteration = 0; iteration < 18; iteration += 1) {
    const amount = (low + high) / 2
    const candidate = channels.map((channel) => Math.round(channel + (target - channel) * amount))
    const candidateHex = '#' + candidate.map((channel) => channel.toString(16).padStart(2, '0')).join('')
    if (contrastRatio(candidateHex, background) >= 4.5) {
      best = candidate
      high = amount
    } else {
      low = amount
    }
  }
  return '#' + best.map((channel) => channel.toString(16).padStart(2, '0')).join('')
}
