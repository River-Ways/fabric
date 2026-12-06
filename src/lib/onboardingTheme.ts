export type OnboardingThemePreset = 'midnight' | 'slate' | 'cloud'

interface ThemeDefinition {
  background: string
  surface: string
  surfaceMuted: string
  surfaceElevated: string
  text: string
  textSecondary: string
  textMuted: string
  border: string
}

const THEMES: Record<OnboardingThemePreset, ThemeDefinition> = {
  midnight: {
    background: '#111827',
    surface: '#1F2937',
    surfaceMuted: '#374151',
    surfaceElevated: '#1F2937',
    text: '#FFFFFF',
    textSecondary: '#D1D5DB',
    textMuted: '#9CA3AF',
    border: '#4B5563',
  },
  slate: {
    background: '#0F172A',
    surface: '#1E293B',
    surfaceMuted: '#334155',
    surfaceElevated: '#1E293B',
    text: '#FFFFFF',
    textSecondary: '#CBD5E1',
    textMuted: '#94A3B8',
    border: '#475569',
  },
  cloud: {
    background: '#FFFFFF',
    surface: '#F9FAFB',
    surfaceMuted: '#F3F4F6',
    surfaceElevated: '#FFFFFF',
    text: '#111827',
    textSecondary: '#4B5563',
    textMuted: '#6B7280',
    border: '#E5E7EB',
  },
}

export function getOnboardingTheme(value: string | null | undefined): ThemeDefinition | null {
  if (!value || !Object.prototype.hasOwnProperty.call(THEMES, value)) return null
  return THEMES[value as OnboardingThemePreset]
}

export function resolveOnboardingThemePreset(
  preset: string | null | undefined,
  legacyBackground?: string | null,
  legacyText?: string | null,
): OnboardingThemePreset | null {
  if (preset && Object.prototype.hasOwnProperty.call(THEMES, preset)) return preset as OnboardingThemePreset
  if (legacyBackground === '#111827' && legacyText === '#FFFFFF') return 'midnight'
  if (legacyBackground?.toLowerCase() === '#0f172a' && legacyText?.toLowerCase() === '#ffffff') return 'slate'
  if (legacyBackground?.toLowerCase() === '#ffffff' && legacyText?.toLowerCase() === '#111827') return 'cloud'
  return null
}

export function applyOnboardingTheme(root: HTMLElement, preset: string | null | undefined): void {
  const theme = getOnboardingTheme(preset)
  if (!theme || !preset) {
    root.removeAttribute('data-avenize-theme')
    for (const key of ['--av-home-bg', '--av-bg', '--av-surface', '--av-surface-2', '--av-surface-elevated', '--av-text', '--av-text-secondary', '--av-text-muted', '--av-border']) {
      root.style.removeProperty(key)
    }
    return
  }

  root.setAttribute('data-avenize-theme', preset)
  root.style.setProperty('--av-home-bg', theme.background)
  root.style.setProperty('--av-bg', theme.background)
  root.style.setProperty('--av-surface', theme.surface)
  root.style.setProperty('--av-surface-2', theme.surfaceMuted)
  root.style.setProperty('--av-surface-elevated', theme.surfaceElevated)
  root.style.setProperty('--av-text', theme.text)
  root.style.setProperty('--av-text-secondary', theme.textSecondary)
  root.style.setProperty('--av-text-muted', theme.textMuted)
  root.style.setProperty('--av-border', theme.border)
}
