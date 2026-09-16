import { useEffect } from 'react'
import { useAuth } from '../lib/AuthContext'
import { setUserLocalization } from '../lib/localization'

/**
 * Records IP-derived country as a non-authoritative detection signal.
 * Business/user-confirmed jurisdiction remains authoritative in the database.
 */
export default function RegionalContextRuntime() {
  const { session } = useAuth()

  useEffect(() => {
    if (!session?.user?.id) return
    let cancelled = false

    const hydrate = async () => {
      try {
        const response = await fetch('/api/region', { headers: { Accept: 'application/json' } })
        if (!response.ok) return
        const payload = (await response.json()) as { country_code?: string | null; source?: string }
        const countryCode = payload.country_code?.trim().toUpperCase()
        if (cancelled || !countryCode || !/^[A-Z]{2}$/.test(countryCode)) return

        await setUserLocalization({
          countryCode,
          countryConfirmed: false,
          countrySource: 'ip',
        })
      } catch {
        // Region detection is advisory. Never block the application on it.
      }
    }

    void hydrate()
    return () => { cancelled = true }
  }, [session?.user?.id])

  return null
}
