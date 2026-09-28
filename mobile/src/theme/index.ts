// Avenize mobile theme — canonical neutral-first product language.
// Mirrors the web visual-system roles while preserving existing component tokens.

export const colors = {
  primary: '#111111',
  primaryHover: '#000000',
  primaryActive: '#000000',
  primarySoft: 'rgba(17, 17, 17, 0.08)',

  surface: '#FFFFFF',
  surface2: '#F5F5F5',
  surface3: '#EAEAEA',
  surfaceInverse: '#111111',

  text: '#111111',
  textSecondary: '#3F3F46',
  textTertiary: '#71717A',
  textDisabled: '#A1A1AA',

  border: '#E4E4E7',
  borderStrong: '#D4D4D8',

  success: '#157342',
  successSoft: 'rgba(21, 115, 66, 0.08)',
  warning: '#845400',
  warningSoft: 'rgba(132, 84, 0, 0.08)',
  danger: '#B3261E',
  dangerSoft: 'rgba(179, 38, 30, 0.08)',
  info: '#3F3F46',

  accent: '#52525B',
  accentHr: '#52525B',
  accentSales: '#111111',
  accentFinance: '#157342',
  accentProjects: '#845400',
  accentComms: '#3F3F46',
} as const

// 4px base. Semantic names remain stable for existing mobile components.
export const spacing = {
  xs: 4, sm: 8, md: 12, lg: 16, xl: 24, xxl: 32,
  section: 48, chapter: 64,
} as const

export const radius = {
  sm: 8, md: 12, lg: 16, xl: 24, pill: 9999,
} as const

export const density = {
  explore: 32,
  work: 16,
  operate: 12,
  focus: 24,
} as const

export const fontSize = {
  xs: 11, sm: 13, md: 15, lg: 18, xl: 22, xxl: 28,
} as const

export const fontWeight = {
  regular: '400' as const,
  medium: '500' as const,
  semibold: '600' as const,
  bold: '700' as const,
}

export const shadows = {
  elevation1: {
    shadowColor: '#000',
    shadowOffset: { width: 0, height: 1 },
    shadowOpacity: 0.06,
    shadowRadius: 3,
    elevation: 1,
  },
  elevation2: {
    shadowColor: '#000',
    shadowOffset: { width: 0, height: 2 },
    shadowOpacity: 0.08,
    shadowRadius: 5,
    elevation: 2,
  },
  elevation3: {
    shadowColor: '#000',
    shadowOffset: { width: 0, height: 4 },
    shadowOpacity: 0.1,
    shadowRadius: 8,
    elevation: 4,
  },
}
