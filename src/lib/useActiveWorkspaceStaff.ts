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
  const [staffMembershipCount, setStaffMembershipCount] = useState(0)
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
    setStaffMembershipCount(0)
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
    supabase.from('staff').select('id, business_id')
      .eq('user_id', session.user.id)
      .eq('active', true)
      .eq('is_active', true)
      .order('id')
      .then(({ data, error: queryError }) => {
        if (cancelled) return
        if (queryError) {
          console.error('Active workspace employee lookup failed:', queryError)
          setError('Your employee profile could not be verified in this workspace.')
          setActiveStaff(null)
        } else {
          const memberships = data ?? []
          setStaffMembershipCount(memberships.length)
          const matches = memberships.filter(row => row.business_id === activeBusinessId)
          if (matches.length > 1) {
            setError('Multiple active employee profiles were found in this workspace. Ask an administrator to resolve the duplicate.')
            setActiveStaff(null)
          } else {
            setActiveStaff(matches[0] ? { businessId: activeBusinessId, id: matches[0].id } : null)
          }
        }
        setLoading(false)
      }, (queryError: unknown) => {
        if (cancelled) return
        console.error('Active workspace employee lookup failed:', queryError)
        setError('Your employee profile could not be verified in this workspace.')
        setActiveStaff(null)
        setStaffMembershipCount(0)
        setLoading(false)
      })

    return () => { cancelled = true }
  }, [activeBusinessId, businessLoading, session?.user?.id])

  return {
    businessId: activeBusinessId ?? null,
    activeStaffId: activeStaff?.businessId === activeBusinessId ? activeStaff.id : null,
    staffMembershipCount,
    activeRole,
    loading: businessLoading || loading,
    error,
  }
}
