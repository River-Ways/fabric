import { createContext, useCallback, useContext, useEffect, useMemo, useState, type ReactNode } from 'react'
import { useAuth } from './AuthContext'

export const PERSONAL_ACCENTS = [
  { id: 'lime', label: 'Electric lime', value: '#B7F34A' },
  { id: 'blue', label: 'Ocean blue', value: '#3987E8' },
  { id: 'violet', label: 'Violet', value: '#8B6BE8' },
  { id: 'orange', label: 'Warm orange', value: '#E58A42' },
  { id: 'rose', label: 'Rose', value: '#D96B83' },
] as const
export type PersonalAccent = typeof PERSONAL_ACCENTS[number]['id']
type Preferences = { accent: PersonalAccent; reduceMotion: boolean }
const DEFAULTS: Preferences = { accent: 'lime', reduceMotion: false }
type AppearanceContextValue = Preferences & {
  setAccent: (accent: PersonalAccent) => void
  setReduceMotion: (value: boolean) => void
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
    }
  } catch {
    return DEFAULTS
  }
}

export function AppearanceProvider({ children }: { children: ReactNode }) {
  const { session } = useAuth()
  const userId = session?.user?.id ?? null
  const [preferences, setPreferences] = useState<Preferences>(DEFAULTS)

  useEffect(() => {
    setPreferences(userId ? readPreferences(userId) : DEFAULTS)
  }, [userId])

  useEffect(() => {
    const root = document.documentElement
    const accent = PERSONAL_ACCENTS.find((item) => item.id === preferences.accent) ?? PERSONAL_ACCENTS[0]
    root.style.setProperty('--av-user-accent', accent.value)
    root.dataset.userMotion = preferences.reduceMotion ? 'reduced' : 'system'
    if (userId) {
      try {
        localStorage.setItem(`avenize.appearance.${userId}`, JSON.stringify(preferences))
      } catch {
        // Private browsing or storage quotas must not prevent the app from working.
      }
    }
  }, [preferences, userId])

  const setAccent = useCallback((accent: PersonalAccent) => {
    if (PERSONAL_ACCENTS.some((item) => item.id === accent)) {
      setPreferences((current) => ({ ...current, accent }))
    }
  }, [])
  const setReduceMotion = useCallback((reduceMotion: boolean) => {
    setPreferences((current) => ({ ...current, reduceMotion }))
  }, [])
  const resetAppearance = useCallback(() => setPreferences(DEFAULTS), [])
  const value = useMemo(() => ({ ...preferences, setAccent, setReduceMotion, resetAppearance }), [preferences, setAccent, setReduceMotion, resetAppearance])

  return <AppearanceContext.Provider value={value}>{children}</AppearanceContext.Provider>
}

export function useAppearance() {
  const context = useContext(AppearanceContext)
  if (!context) throw new Error('useAppearance must be used within AppearanceProvider')
  return context
}
