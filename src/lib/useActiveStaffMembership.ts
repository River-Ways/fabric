import { useEffect, useState } from 'react'
import { useAuth } from './AuthContext'
import { useActiveBusinessId } from './BusinessContext'
import { supabase } from './supabase'

export interface ActiveStaffMembership {
  id: string
  user_id: string
  business_id: string
  role: string
  is_active: boolean
}

/**
 * Resolve the authenticated user's exact active staff row for the currently
 * selected business. Never reuse AuthContext.staff.id/role across subsidiaries.
 */
export function useActiveStaffMembership() {
  const { staff } = useAuth()
  const businessId = useActiveBusinessId(staff)
  const [membership, setMembership] = useState<ActiveStaffMembership | null>(null)
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState<string | null>(null)

  useEffect(() => {
    let cancelled = false
    setMembership(null)
    setError(null)

    if (!staff?.user_id || !businessId) {
      setLoading(false)
      return () => { cancelled = true }
    }

    setLoading(true)
    supabase
      .from('staff')
      .select('id,user_id,business_id,role,is_active')
      .eq('user_id', staff.user_id)
      .eq('business_id', businessId)
      .eq('is_active', true)
      .maybeSingle()
      .then(({ data, error: queryError }) => {
        if (cancelled) return
        if (queryError) {
          setMembership(null)
          setError(queryError.message)
        } else {
          setMembership(data as ActiveStaffMembership | null)
          if (!data) setError('No active membership exists for the selected business')
        }
        setLoading(false)
      })

    return () => { cancelled = true }
  }, [staff?.user_id, businessId])

  return {
    businessId,
    membership,
    staffId: membership?.id ?? null,
    role: membership?.role ?? null,
    loading,
    error,
  }
}
