export type UserAppearance = {
  theme: 'workspace' | 'light' | 'dark' | 'system'
  accentColor: string | null
  borderRadius: 'workspace' | 'sm' | 'md' | 'lg' | 'xl'
  density: 'comfortable' | 'compact'
  reducedMotion: boolean
}

export const DEFAULT_USER_APPEARANCE: UserAppearance = {
  theme: 'workspace',
  accentColor: null,
  borderRadius: 'workspace',
  density: 'comfortable',
  reducedMotion: false,
}

export function isDefaultUserAppearance(value: UserAppearance): boolean {
  return value.theme === 'workspace' &&
    value.accentColor === null &&
    value.borderRadius === 'workspace' &&
    value.density === 'comfortable' &&
    value.reducedMotion === false
}

export function normalizeUserAppearance(value: unknown): UserAppearance {
  const raw = value && typeof value === 'object' ? value as Record<string, unknown> : {}
  const themeValue = raw.appearance_theme_mode ?? raw.theme
  const radiusValue = raw.appearance_border_radius ?? raw.borderRadius
  const densityValue = raw.appearance_density ?? raw.density
  const accentValue = raw.appearance_accent_color ?? raw.accentColor

  return {
    theme: ['workspace', 'light', 'dark', 'system'].includes(String(themeValue))
      ? themeValue as UserAppearance['theme'] : 'workspace',
    accentColor: typeof accentValue === 'string' && /^#[0-9a-f]{6}$/i.test(accentValue)
      ? accentValue : null,
    borderRadius: ['workspace', 'sm', 'md', 'lg', 'xl'].includes(String(radiusValue))
      ? radiusValue as UserAppearance['borderRadius'] : 'workspace',
    density: ['comfortable', 'compact'].includes(String(densityValue))
      ? densityValue as UserAppearance['density'] : 'comfortable',
    reducedMotion: typeof (raw.reduced_motion ?? raw.reducedMotion) === 'boolean'
      ? Boolean(raw.reduced_motion ?? raw.reducedMotion) : false,
  }
}
