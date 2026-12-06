import { createContext, useCallback, useContext, useEffect, useMemo, useState, type ReactNode } from 'react'
import { useAuth } from './AuthContext'

export const PERSONAL_ACCENTS = [
  { id: 'lime', label: 'Electric lime', value: '#B7F34A', focus: '#587A18' },
  { id: 'blue', label: 'Ocean blue', value: '#3987E8', focus: '#1D5FA8' },
  { id: 'violet', label: 'Violet', value: '#8B6BE8', focus: '#6440B5' },
  { id: 'orange', label: 'Warm orange', value: '#E58A42', focus: '#8B4A10' },
  { id: 'rose', label: 'Rose', value: '#D96B83', focus: '#9C3850' },
] as const
export type PersonalAccent = typeof PERSONAL_ACCENTS[number]['id']
type PersonalTheme = 'workspace' | 'system' | 'light' | 'dark'
type Preferences = { accent: PersonalAccent; reduceMotion: boolean; theme: PersonalTheme }
const DEFAULTS: Preferences = { accent: 'lime', reduceMotion: false, theme: 'workspace' }
type AppearanceContextValue = Preferences & {
  setAccent: (accent: PersonalAccent) => void
  setReduceMotion: (value: boolean) => void
  setTheme: (theme: PersonalTheme) => void
  resetAppearance: () => void
}
const AppearanceContext = createContext<AppearanceContextValue | undefined>(undefined)

function readPreferences(userId: string): Preferences {
  try {
    const raw = localStorage.getItem(`avenize.appearance.${userId}`)
    if (!raw) return DEFAULTS
    const parsed = JSON.parse(raw) as Partial<Preferences>
    return {
      accent: PERSONAL_ACCENTS.some((item) => item.id === parsed.accent) ? parsed.accent as PersonalAccent : DEFAULTS.accent,
      reduceMotion: typeof parsed.reduceMotion === 'boolean' ? parsed.reduceMotion : DEFAULTS.reduceMotion,
      theme: parsed.theme === 'workspace' || parsed.theme === 'light' || parsed.theme === 'dark' || parsed.theme === 'system' ? parsed.theme : DEFAULTS.theme,
    }
  } catch {
    return DEFAULTS
  }
}

export function AppearanceProvider({ children }: { children: ReactNode }) {
  const { session } = useAuth()
  const userId = session?.user?.id ?? null
  const [storedState, setStoredState] = useState<{ userId: string | null; preferences: Preferences }>({ userId: null, preferences: DEFAULTS })
  const preferences = storedState.userId === userId ? storedState.preferences : DEFAULTS

  useEffect(() => {
    setStoredState({ userId, preferences: userId ? readPreferences(userId) : DEFAULTS })
  }, [userId])

  useEffect(() => {
    const root = document.documentElement
    const accent = PERSONAL_ACCENTS.find((item) => item.id === preferences.accent) ?? PERSONAL_ACCENTS[0]
    root.style.setProperty('--av-user-accent', accent.value)
    root.style.setProperty('--av-user-accent-focus', accent.focus)
    root.dataset.userMotion = preferences.reduceMotion ? 'reduced' : 'system'
    root.dataset.userTheme = preferences.theme
    const systemDark = window.matchMedia('(prefers-color-scheme: dark)').matches
    const workspaceTheme = root.dataset.brandTheme === 'light' || root.dataset.brandTheme === 'dark' || root.dataset.brandTheme === 'system' ? root.dataset.brandTheme : 'system'
    const effectiveTheme = preferences.theme === 'workspace' ? workspaceTheme : preferences.theme
    const dark = effectiveTheme === 'dark' || (effectiveTheme === 'system' && systemDark)
    root.classList.toggle('dark', dark)
    root.dataset.appearanceTheme = dark ? 'dark' : 'light'
    window.dispatchEvent(new CustomEvent('avenize:appearance-change'))
    // Do not persist defaults or a previous account's values during account switches.
    if (userId && storedState.userId === userId) {
      try {
        localStorage.setItem(`avenize.appearance.${userId}`, JSON.stringify(preferences))
      } catch {
        // Private browsing or storage quotas must not prevent the app from working.
      }
    }
  }, [preferences, userId, storedState.userId])

  useEffect(() => {
    const media = window.matchMedia('(prefers-color-scheme: dark)')
    const syncSystemTheme = () => {
      const root = document.documentElement
      const followsSystem = preferences.theme === 'system' || (preferences.theme === 'workspace' && root.dataset.brandTheme === 'system')
      if (!followsSystem) return
      root.classList.toggle('dark', media.matches)
      root.dataset.appearanceTheme = media.matches ? 'dark' : 'light'
      window.dispatchEvent(new CustomEvent('avenize:appearance-change'))
    }
    media.addEventListener?.('change', syncSystemTheme)
    return () => media.removeEventListener?.('change', syncSystemTheme)
  }, [preferences.theme])

  const setAccent = useCallback((accent: PersonalAccent) => {
    if (PERSONAL_ACCENTS.some((item) => item.id === accent) && userId) {
      setStoredState((current) => ({ userId, preferences: { ...(current.userId === userId ? current.preferences : DEFAULTS), accent } }))
    }
  }, [userId])
  const setReduceMotion = useCallback((reduceMotion: boolean) => {
    if (userId) setStoredState((current) => ({ userId, preferences: { ...(current.userId === userId ? current.preferences : DEFAULTS), reduceMotion } }))
  }, [userId])
  const setTheme = useCallback((theme: PersonalTheme) => {
    if (theme === 'workspace' || theme === 'system' || theme === 'light' || theme === 'dark') {
      if (userId) setStoredState((current) => ({ userId, preferences: { ...(current.userId === userId ? current.preferences : DEFAULTS), theme } }))
    }
  }, [userId])
  const resetAppearance = useCallback(() => { if (userId) setStoredState({ userId, preferences: DEFAULTS }) }, [userId])
  const value = useMemo(() => ({ ...preferences, setAccent, setReduceMotion, setTheme, resetAppearance }), [preferences, setAccent, setReduceMotion, setTheme, resetAppearance])

  return <AppearanceContext.Provider value={value}>{children}</AppearanceContext.Provider>
}

export function useAppearance() {
  const context = useContext(AppearanceContext)
  if (!context) throw new Error('useAppearance must be used within AppearanceProvider')
  return context
}
