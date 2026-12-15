/**
 * BusinessContext — the active-subsidiary context.
 *
 * The org hierarchy (migration 20260817150000) lets one user belong to
 * multiple businesses under one organization (a group owner/admin can see
 * every subsidiary). But the frontend had no concept of "which subsidiary am
 * I viewing right now" — every page read `staff.business_id` as a single
 * fixed context, so a group owner was stuck on the subsidiary their staff row
 * belonged to.
 *
 * This context provides `activeBusinessId` — the subsidiary the user is
 * currently operating in. It defaults to `staff.business_id` (so
 * single-business users see ZERO behavior change), and becomes switchable
 * when `get_current_accessible_businesses()` returns >1 business.
 *
 * SECURITY: the context only switches which business_id the UI READS. RLS
 * remains the authority — `get_current_accessible_businesses()` is the
 * server-side gate that decides which businesses the user may access at all.
 * A user cannot switch to a business they are not a member of; the switcher
 * only offers businesses the RPC returned. Setting `activeBusinessId` to an
 * inaccessible business yields empty data (RLS denies the reads) — no leak.
 *
 * Migration path: pages adopt `useBusiness().activeBusinessId` incrementally.
 * Pages that haven't migrated keep reading `staff.business_id` (their
 * original subsidiary) — no breakage. The home + CRM adopt it first (the
 * user's explicit per-subsidiary examples).
 */
import { createContext, useContext, useEffect, useState, useMemo, useCallback, useRef, type ReactNode } from 'react'
import { supabase } from './supabase'
import { useAuth, type Staff } from './AuthContext'
import { clearExperienceContextCache } from './useExperienceContext'
import { auditLogger } from './auditLogger'

export interface AccessibleBusiness {
  business_id: string
  organization_id: string | null
  access_role: string
  access_reason: string
  /** joined business name for display */
  name?: string
  entity_type?: string
}

interface BusinessContextValue {
  /** The subsidiary the user is currently operating in. */
  activeBusinessId: string | null
  /** All businesses the user may access (from get_current_accessible_businesses). */
  accessibleBusinesses: AccessibleBusiness[]
  /** Whether the switcher should be shown (>1 accessible business). */
  canSwitch: boolean
  /** Switch the active subsidiary. No-op if the id isn't in accessibleBusinesses. */
  setActiveBusiness: (businessId: string) => void
  /** Reload the accessible list (after creating a subsidiary). */
  refresh: () => Promise<void>
  loading: boolean
}

const BusinessContext = createContext<BusinessContextValue | null>(null)

const STORAGE_KEY = (userId: string) => `avenize_active_business_${userId}`

export function BusinessProvider({ children }: { children: ReactNode }) {
  const { staff, session } = useAuth()
  const userId = staff?.user_id ?? session?.user?.id ?? null
  const userIdRef = useRef<string | null>(userId)
  userIdRef.current = userId
  const defaultBid = staff?.business_id ?? null

  const [accessible, setAccessible] = useState<AccessibleBusiness[]>([])
  const [activeBusinessId, setActiveBusinessId] = useState<string | null>(defaultBid)
  const [loading, setLoading] = useState(true)
  const [loadedUserId, setLoadedUserId] = useState<string | null>(null)

  const loadAccessible = async (_uid: string): Promise<AccessibleBusiness[]> => {
    try {
      const { data, error } = await supabase.rpc('get_current_accessible_businesses')
      if (error || !data) return []
      const rows = data as Array<Omit<AccessibleBusiness, 'name' | 'entity_type'>>
      if (!rows.length) return []
      const byBusiness = new Map<string, Omit<AccessibleBusiness, 'name' | 'entity_type'>>()
      for (const row of rows) {
        const current = byBusiness.get(row.business_id)
        if (!current || (row.access_reason === 'direct_membership' && current.access_reason !== 'direct_membership')) {
          byBusiness.set(row.business_id, row)
        }
      }
      const uniqueRows = [...byBusiness.values()]
      // Names are presentation only; authorization comes exclusively from the RPC.
      const ids = uniqueRows.map(r => r.business_id)
      const { data: biz } = await supabase
        .from('businesses')
        .select('id, name, entity_type')
        .in('id', ids)
      const nameMap = new Map((biz ?? []).map((b: any) => [b.id, b] as const))
      return uniqueRows.map(r => ({
        ...r,
        name: nameMap.get(r.business_id)?.name,
        entity_type: nameMap.get(r.business_id)?.entity_type,
      }))
    } catch {
      return []
    }
  }

  const refresh = useCallback(async () => {
    const refreshUserId = userIdRef.current
    if (!refreshUserId || loadedUserId !== refreshUserId) return
    const list = await loadAccessible(refreshUserId)
    if (userIdRef.current !== refreshUserId) return
    setAccessible(list)
    if (!activeBusinessId || !list.some(b => b.business_id === activeBusinessId)) {
      setActiveBusinessId(list.some(b => b.business_id === defaultBid) ? defaultBid : list[0]?.business_id ?? null)
    }
  }, [loadedUserId, activeBusinessId, defaultBid])

  useEffect(() => {
    if (!userId) {
      setAccessible([])
      setActiveBusinessId(defaultBid)
      setLoadedUserId(userId)
      setLoading(false)
      return
    }
    let active = true
    setAccessible([])
    setActiveBusinessId(defaultBid)
    setLoading(true);
    (async () => {
      const list = await loadAccessible(userId)
      if (!active) return
      setAccessible(list)
      setLoadedUserId(userId)
      // Restore a previously-chosen subsidiary if still accessible.
      let saved: string | null = null
      try { saved = localStorage.getItem(STORAGE_KEY(userId)) } catch { /* storage may be unavailable */ }
      if (saved && list.some(b => b.business_id === saved)) {
        setActiveBusinessId(saved)
      } else if (list.some(b => b.business_id === defaultBid)) {
        setActiveBusinessId(defaultBid)
      } else {
        setActiveBusinessId(list[0]?.business_id ?? null)
      }
      setLoading(false)
    })()
    return () => { active = false }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [userId, defaultBid])

  const setActiveBusiness = useCallback((businessId: string) => {
    const currentUserId = userIdRef.current
    if (!currentUserId || loadedUserId !== currentUserId) return
    if (!accessible.some(b => b.business_id === businessId)) return
    setActiveBusinessId(businessId)
    try { localStorage.setItem(STORAGE_KEY(currentUserId), businessId) } catch { /* storage may be unavailable */ }
    // The experience context caches by business_id; switching subsidiaries
    // invalidates that cache so the home adapts to the new business.
    clearExperienceContextCache()
  }, [loadedUserId, accessible])

  const contextReady = loadedUserId === userId
  const visibleAccessible = contextReady ? accessible : []
  const visibleActiveBusinessId = contextReady ? activeBusinessId : null
  const visibleLoading = Boolean(userId) && (!contextReady || loading)

  // Audit events snapshot the active tenant at enqueue time. Updating this
  // whenever the verified workspace changes prevents delayed writes from
  // being attributed to a different subsidiary after a switch.
  useEffect(() => {
    auditLogger.setBusinessContext(visibleActiveBusinessId, userId)
  }, [visibleActiveBusinessId, userId])

  const value = useMemo<BusinessContextValue>(() => ({
    activeBusinessId: visibleActiveBusinessId,
    accessibleBusinesses: visibleAccessible,
    canSwitch: visibleAccessible.length > 1,
    setActiveBusiness,
    refresh,
    loading: visibleLoading,
  }), [visibleActiveBusinessId, visibleAccessible, visibleLoading, setActiveBusiness, refresh])

  return <BusinessContext.Provider value={value}>{children}</BusinessContext.Provider>
}

export function useBusiness(): BusinessContextValue {
  const ctx = useContext(BusinessContext)
  if (!ctx) throw new Error('useBusiness must be used within a BusinessProvider')
  return ctx
}

/**
 * Resolve the effective business id for a page. Falls back to the staff's
 * own business_id when the BusinessProvider isn't mounted (backward compat
 * for pages that haven't migrated). Pages that HAVE migrated should call
 * useBusiness() directly.
 */
export function useActiveBusinessId(staff: Staff | null | undefined): string | null {
  // Only fall back when no BusinessProvider exists. If a provider is present
  // but has not verified a selected business, null must remain null.
  const ctx = useContext(BusinessContext)
  return ctx ? ctx.activeBusinessId : staff?.business_id ?? null
}

/**
 * Resolve the authenticated user's direct staff row for the selected business.
 * Organization-scope access may legitimately have no direct staff row; callers
 * that require staff.id must fail closed when activeStaff is null.
 */
export function useActiveStaff() {
  const { staff, session } = useAuth()
  const userId = staff?.user_id ?? session?.user?.id ?? null
  const businessId = useActiveBusinessId(staff)
  const [activeStaff, setActiveStaff] = useState<Staff | null>(null)
  const [loading, setLoading] = useState(true)

  useEffect(() => {
    if (!businessId || !userId) {
      setActiveStaff(null)
      setLoading(false)
      return
    }
    let cancelled = false
    setLoading(true)
    supabase.from('staff').select('*')
      .eq('user_id', userId)
      .eq('business_id', businessId)
      .then(({ data, error }) => {
        if (cancelled) return
        // Match SQL's COALESCE(active, true) AND COALESCE(is_active, true)
        // contract for legacy rows; duplicate active rows remain fail-closed.
        const activeRows = (Array.isArray(data) ? data : [])
          .filter((row: any) => row.active !== false && row.is_active !== false)
        setActiveStaff(error || activeRows.length !== 1 ? null : (activeRows[0] as Staff))
        setLoading(false)
      })
      .catch(() => {
        if (cancelled) return
        setActiveStaff(null)
        setLoading(false)
      })
    return () => { cancelled = true }
  }, [businessId, userId])

  return { activeStaff: activeStaff?.business_id === businessId && activeStaff?.user_id === userId ? activeStaff : null, businessId, loading }
}
