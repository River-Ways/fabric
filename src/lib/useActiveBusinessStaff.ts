import { useEffect, useState } from 'react'
import { useAuth } from './AuthContext'
import { useBusiness } from './BusinessContext'
import { supabase } from './supabase'
import type { Role } from './permissions'

export interface ActiveBusinessStaff {
  id: string
  business_id: string
  user_id: string
  role: Role
  full_name?: string | null
  name?: string | null
  email?: string | null
  avatar_url?: string | null
}

/**
 * Resolves the authenticated user's direct staff membership in the selected
 * business. A missing or ambiguous row fails closed; callers must not fall
 * back to the home-business staff identity for writes in another business.
 */
export function useActiveBusinessStaff() {
  const { staff: authStaff } = useAuth()
  const { activeBusinessId, loading: businessLoading } = useBusiness()
  const [activeStaff, setActiveStaff] = useState<ActiveBusinessStaff | null>(null)
  const [resolvedBusinessId, setResolvedBusinessId] = useState<string | null>(null)
  const [membershipLoading, setMembershipLoading] = useState(true)

  useEffect(() => {
    let cancelled = false
    setActiveStaff(null)
    setResolvedBusinessId(null)
    setMembershipLoading(true)

    if (businessLoading) {
      return () => { cancelled = true }
    }

    if (!activeBusinessId || !authStaff?.user_id) {
      setResolvedBusinessId(activeBusinessId ?? null)
      setMembershipLoading(false)
      return () => { cancelled = true }
    }

    const resolve = async () => {
      const { data, error } = await supabase
        .from('staff')
        .select('id,business_id,user_id,role,full_name,name,email,avatar_url')
        .eq('user_id', authStaff.user_id)
        .eq('business_id', activeBusinessId)
        .eq('active', true)
        .eq('is_active', true)
        .limit(2)

      if (cancelled) return
      setActiveStaff(!error && data?.length === 1 ? data[0] as ActiveBusinessStaff : null)
      setResolvedBusinessId(activeBusinessId)
      setMembershipLoading(false)
    }

    void resolve()
    return () => { cancelled = true }
  }, [activeBusinessId, authStaff?.user_id, businessLoading])

  return {
    businessId: activeBusinessId,
    activeStaff,
    loading: businessLoading || membershipLoading || resolvedBusinessId !== (activeBusinessId ?? null),
  }
}
