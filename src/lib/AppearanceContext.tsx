import { createContext, useCallback, useContext, useEffect, useMemo, useState, type ReactNode } from 'react'

/**
 * Personal appearance — the USER's preference, separate from both avenize's
 * permanent identity and any workspace branding.
 *
 * Responsibilities:
 *   - own `data-theme` (light | dark) on <html>, resolved from
 *     light | dark | system;
 *   - own `data-appearance` (the raw preference, including `system`);
 *   - keep `<meta name="theme-color">` in step with the resolved theme;
 *   - follow the OS while the preference is `system`.
 *
 * It never writes a palette token. `light` and `dark` are both fully specified
 * by avenize-design-constitution.css, so switching appearance cannot change
 * the brand — only which of the two approved brand themes is active.
 */
export type Appearance = 'light' | 'dark' | 'system'
export type ResolvedTheme = 'light' | 'dark'

export const APPEARANCE_STORAGE_KEY = 'avenize-appearance'
export const APPEARANCE_OPTIONS: { value: Appearance; label: string; hint: string }[] = [
  { value: 'light', label: 'Light', hint: 'Paper surfaces, obsidian ink.' },
  { value: 'dark', label: 'Dark', hint: 'Obsidian surfaces, lime accent.' },
  { value: 'system', label: 'System', hint: 'Follow your device setting.' },
]

// The browser chrome colour is the identity surface, so it is READ from the
// token rather than duplicated here. No literal colour lives in this module.
function themeColorFor(): string {
  if (typeof window === 'undefined') return ''
  return getComputedStyle(document.documentElement)
    .getPropertyValue('--av-surface')
    .trim()
}

export function resolveAppearance(appearance: Appearance, prefersDark: boolean): ResolvedTheme {
  if (appearance === 'system') return prefersDark ? 'dark' : 'light'
  return appearance
}

export function readStoredAppearance(): Appearance {
  try {
    const stored = localStorage.getItem(APPEARANCE_STORAGE_KEY)
    if (stored === 'light' || stored === 'dark' || stored === 'system') return stored
  } catch {
    /* storage blocked — fall through to system */
  }
  return 'system'
}

function prefersDarkNow(): boolean {
  return typeof window !== 'undefined' && window.matchMedia
    ? window.matchMedia('(prefers-color-scheme: dark)').matches
    : false
}

/** Apply a resolved theme to the document. Exported for the pre-paint script's contract tests. */
export function applyResolvedTheme(theme: ResolvedTheme, appearance: Appearance) {
  if (typeof document === 'undefined') return
  const root = document.documentElement
  root.setAttribute('data-theme', theme)
  root.setAttribute('data-appearance', appearance)
  root.classList.toggle('dark', theme === 'dark')
  const meta = document.querySelector<HTMLMetaElement>('meta[name="theme-color"]:not([media])')
  if (meta) meta.content = themeColorFor() || meta.content
}

type AppearanceContextValue = {
  appearance: Appearance
  resolvedTheme: ResolvedTheme
  setAppearance: (next: Appearance) => void
}

const AppearanceContext = createContext<AppearanceContextValue | undefined>(undefined)

export function AppearanceProvider({ children }: { children: ReactNode }) {
  const [appearance, setAppearanceState] = useState<Appearance>(() =>
    typeof window === 'undefined' ? 'system' : readStoredAppearance(),
  )
  const [resolvedTheme, setResolvedTheme] = useState<ResolvedTheme>(() =>
    resolveAppearance(
      typeof window === 'undefined' ? 'system' : readStoredAppearance(),
      prefersDarkNow(),
    ),
  )

  useEffect(() => {
    const theme = resolveAppearance(appearance, prefersDarkNow())
    setResolvedTheme(theme)
    applyResolvedTheme(theme, appearance)
  }, [appearance])

  useEffect(() => {
    if (appearance !== 'system' || typeof window === 'undefined' || !window.matchMedia) return
    const media = window.matchMedia('(prefers-color-scheme: dark)')
    const onChange = () => {
      const theme = resolveAppearance('system', media.matches)
      setResolvedTheme(theme)
      applyResolvedTheme(theme, 'system')
    }
    media.addEventListener?.('change', onChange)
    return () => media.removeEventListener?.('change', onChange)
  }, [appearance])

  const setAppearance = useCallback((next: Appearance) => {
    setAppearanceState(next)
    try {
      localStorage.setItem(APPEARANCE_STORAGE_KEY, next)
    } catch {
      /* storage blocked — the preference still applies for this session */
    }
  }, [])

  const value = useMemo(
    () => ({ appearance, resolvedTheme, setAppearance }),
    [appearance, resolvedTheme, setAppearance],
  )

  return <AppearanceContext.Provider value={value}>{children}</AppearanceContext.Provider>
}

export function useAppearance(): AppearanceContextValue {
  const ctx = useContext(AppearanceContext)
  if (!ctx) {
    return {
      appearance: 'system',
      resolvedTheme: prefersDarkNow() ? 'dark' : 'light',
      setAppearance: () => undefined,
    }
  }
  return ctx
}
