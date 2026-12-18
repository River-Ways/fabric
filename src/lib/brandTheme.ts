export type BrandThemeMode = 'light' | 'dark' | 'system'

export interface BrandThemeInput {
  theme_mode: BrandThemeMode
  primary_color: string
  accent_color: string
  background_color: string
  surface_color: string
  text_color: string
  dark_primary_color: string
  dark_accent_color: string
  dark_background_color: string
  dark_surface_color: string
  dark_text_color: string
}

export interface ResolvedBrandTheme {
  dark: boolean
  primary: string
  accent: string
  background: string
  surface: string
  text: string
  onPrimary: string
  primarySoft: string
  primarySubtle: string
  accentSoft: string
  border: string
  borderStrong: string
  textSecondary: string
  textMuted: string
}

export function resolveBrandThemeTokens(
  branding: BrandThemeInput,
  systemPrefersDark: boolean,
): ResolvedBrandTheme {
  const dark = branding.theme_mode === 'dark' || (branding.theme_mode === 'system' && systemPrefersDark)
  const primary = dark ? branding.dark_primary_color : branding.primary_color
  const accent = dark ? branding.dark_accent_color : branding.accent_color
  const background = dark ? branding.dark_background_color : branding.background_color
  const surface = dark ? branding.dark_surface_color : branding.surface_color
  const text = dark ? branding.dark_text_color : branding.text_color

  return {
    dark,
    primary,
    accent,
    background,
    surface,
    text,
    onPrimary: getReadableForeground(primary, dark),
    primarySoft: `color-mix(in srgb, ${primary} 10%, transparent)`,
    primarySubtle: `color-mix(in srgb, ${primary} 5%, transparent)`,
    accentSoft: `color-mix(in srgb, ${accent} 10%, transparent)`,
    border: `color-mix(in srgb, ${text} 20%, transparent)`,
    borderStrong: `color-mix(in srgb, ${text} 32%, transparent)`,
    textSecondary: `color-mix(in srgb, ${text} 72%, transparent)`,
    textMuted: `color-mix(in srgb, ${text} 52%, transparent)`,
  }
}

function getReadableForeground(color: string, dark: boolean): string {
  const rgb = parseColor(color)
  if (!rgb) return dark ? '#FFFFFF' : '#111111'
  const [r, g, b] = rgb.map((channel) => {
    const value = channel / 255
    return value <= 0.04045 ? value / 12.92 : ((value + 0.055) / 1.055) ** 2.4
  })
  const luminance = 0.2126 * r + 0.7152 * g + 0.0722 * b
  return luminance > 0.179 ? '#111111' : '#FFFFFF'
}

function parseColor(color: string): [number, number, number] | null {
  const hex = color.trim().match(/^#([0-9a-f]{3}|[0-9a-f]{6})$/i)
  if (hex) {
    const value = hex[1].length === 3
      ? hex[1].split('').map((part) => part + part).join('')
      : hex[1]
    return [0, 2, 4].map((index) => Number.parseInt(value.slice(index, index + 2), 16)) as [number, number, number]
  }
  const rgb = color.match(/^rgba?\(\s*(\d+(?:\.\d+)?)\s*,\s*(\d+(?:\.\d+)?)\s*,\s*(\d+(?:\.\d+)?)/i)
  if (rgb) return [Number(rgb[1]), Number(rgb[2]), Number(rgb[3])]
  return null
}
