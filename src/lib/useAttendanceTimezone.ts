import { useEffect, useState } from 'react'
import { supabase } from './supabase'
import { DEFAULT_BUSINESS_TIMEZONE, resolveBusinessTimezone } from './businessTimezone'

/**
 * Reads the authoritative attendance timezone for a business.
 *
 * `attendance_policies.timezone` is the column `clock_in_staff` /
 * `clock_out_staff` read (via `coalesce(policy.timezone, 'Africa/Lagos')`)
 * when they decide which calendar day a clock event belongs to. The client
 * must mirror that exact source, otherwise the UI selects a different
 * attendance row than the server wrote.
 *
 * Best-effort: returns the canonical default until the policy resolves, and
 * permanently falls back if the read fails (missing policy row, offline, or
 * an unauthenticated view). It never throws and never blocks the clock action.
 */
export function useAttendanceTimezone(businessId?: string | null): string {
  const [timezone, setTimezone] = useState<string>(DEFAULT_BUSINESS_TIMEZONE)

  useEffect(() => {
    if (!businessId) {
      setTimezone(DEFAULT_BUSINESS_TIMEZONE)
      return
    }
    let alive = true
    void (async () => {
      try {
        const { data, error } = await supabase
          .from('attendance_policies')
          .select('timezone')
          .eq('business_id', businessId)
          .maybeSingle()
        if (!alive) return
        if (error) {
          setTimezone(DEFAULT_BUSINESS_TIMEZONE)
          return
        }
        setTimezone(resolveBusinessTimezone(data?.timezone))
      } catch {
        if (alive) setTimezone(DEFAULT_BUSINESS_TIMEZONE)
      }
    })()
    return () => {
      alive = false
    }
  }, [businessId])

  return timezone
}
