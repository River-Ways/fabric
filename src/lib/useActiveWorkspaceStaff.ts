import { useEffect, useState } from 'react'
import { useAuth } from './AuthContext'
import { useBusiness } from './BusinessContext'
import { supabase } from './supabase'
import type { UserRole } from './AuthContext'

const USER_ROLES: UserRole[] = ['owner', 'admin', 'manager', 'team_lead', 'staff']

export function useActiveWorkspaceStaff() {
  const { staff, session } = useAuth()
  const { activeBusinessId, accessibleBusinesses, loading: businessLoading } = useBusiness()
  const [activeStaff, setActiveStaff] = useState<{ businessId: string; id: string } | null>(null)
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState<string | null>(null)

  const membership = accessibleBusinesses.find(item => item.business_id === activeBusinessId)
  const roleFromWorkspace = membership?.access_role
  const activeRole = USER_ROLES.includes(roleFromWorkspace as UserRole)
    ? roleFromWorkspace as UserRole
    : staff?.business_id === activeBusinessId ? staff.role : null

  useEffect(() => {
    let cancelled = false
    setActiveStaff(null)
    setError(null)

    if (businessLoading) {
      setLoading(true)
      return () => { cancelled = true }
    }
    if (!activeBusinessId || !session?.user?.id) {
      setLoading(false)
      setError('Choose an active business workspace to continue.')
      return () => { cancelled = true }
    }

    setLoading(true)
    supabase.from('staff').select('id')
      .eq('business_id', activeBusinessId)
      .eq('user_id', session.user.id)
      .eq('active', true)
      .eq('is_active', true)
      .maybeSingle()
      .then(({ data, error: queryError }) => {
        if (cancelled) return
        if (queryError) {
          console.error('Active workspace employee lookup failed:', queryError)
          setError('Your employee profile could not be verified in this workspace.')
          setActiveStaff(null)
        } else {
          setActiveStaff(data?.id ? { businessId: activeBusinessId, id: data.id } : null)
        }
        setLoading(false)
      }, (queryError: unknown) => {
        if (cancelled) return
        console.error('Active workspace employee lookup failed:', queryError)
        setError('Your employee profile could not be verified in this workspace.')
        setActiveStaff(null)
        setLoading(false)
      })

    return () => { cancelled = true }
  }, [activeBusinessId, businessLoading, session?.user?.id])

  return {
    businessId: activeBusinessId ?? null,
    activeStaffId: activeStaff?.businessId === activeBusinessId ? activeStaff.id : null,
    activeRole,
    loading: businessLoading || loading,
    error,
  }
}
