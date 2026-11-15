/**
 * BusinessContext — the active-subsidiary context.
 *
 * The org hierarchy allows one user to belong to multiple businesses under one
 * organization. This context exposes the selected business for UI query
 * scoping; Postgres RLS and the canonical membership RPCs remain authoritative.
 *
 * SECURITY: this context never grants access. Every selected id must be present
 * in the server-returned accessible-business set, and the database independently
 * enforces membership for every read/write.
 */
import { createContext, useContext, useEffect, useState, useMemo, useRef, useCallback, type ReactNode } from 'react'
import { supabase } from './supabase'
import { useAuth, type Staff } from './AuthContext'
import { clearExperienceContextCache } from './experienceContextCache'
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
  /** The subsidiary the user is currently operating in; null until verified. */
  activeBusinessId: string | null
  /** Unique businesses returned by the server-side access resolver. */
  accessibleBusinesses: AccessibleBusiness[]
  /** Whether the switcher should be shown (>1 unique accessible business). */
  canSwitch: boolean
  /** Switch only to a business in the current server-resolved accessible set. */
  setActiveBusiness: (businessId: string) => void
  /** Reload the accessible list (after creating a subsidiary). */
  refresh: () => Promise<void>
  loading: boolean
  error: string | null
}

const BusinessContext = createContext<BusinessContextValue | null>(null)

const STORAGE_KEY = (userId: string) => `avenize_active_business_${userId}`

function compareIds(a: string, b: string): number {
  return a < b ? -1 : a > b ? 1 : 0
}

/**
 * The SQL UNION may return both a direct-membership row and an organization-
 * scope row for the same business. Collapse those rows before exposing the
 * switcher; prefer the direct role for the business-level display.
 */
export function normalizeAccessibleBusinesses(rows: AccessibleBusiness[]): AccessibleBusiness[] {
  const byBusiness = new Map<string, AccessibleBusiness>()
  for (const row of rows) {
    if (!row?.business_id) continue
    const current = byBusiness.get(row.business_id)
    if (!current
      || (current.access_reason !== 'direct_membership' && row.access_reason === 'direct_membership')
      || (current.access_reason === row.access_reason && compareIds(row.access_role, current.access_role) < 0)) {
      byBusiness.set(row.business_id, row)
    }
  }
  return [...byBusiness.values()].sort((a, b) => compareIds(a.business_id, b.business_id))
}

/** Saved choice > authenticated staff default > stable accessible fallback. */
export function resolveActiveBusinessId(
  businesses: AccessibleBusiness[],
  savedBusinessId: string | null,
  defaultBusinessId: string | null,
): string | null {
  const available = new Set(businesses.map((business) => business.business_id))
  if (savedBusinessId && available.has(savedBusinessId)) return savedBusinessId
  if (defaultBusinessId && available.has(defaultBusinessId)) return defaultBusinessId
  return businesses[0]?.business_id ?? null
}

async function loadAccessibleBusinesses(): Promise<{ rows: AccessibleBusiness[]; error: string | null }> {
  try {
    const { data, error: rpcError } = await supabase.rpc('get_current_accessible_businesses')
    if (rpcError) throw rpcError

    const rows = normalizeAccessibleBusinesses((Array.isArray(data) ? data : []) as AccessibleBusiness[])
    if (!rows.length) return { rows, error: null }

    // Business names are display metadata only. The access set comes solely
    // from the authenticated server-side RPC above.
    const ids = rows.map((row) => row.business_id)
    const { data: businesses, error: businessError } = await supabase
      .from('businesses')
      .select('id, name, entity_type')
      .in('id', ids)
    if (businessError) {
      console.warn('Business display metadata lookup failed:', businessError)
    }
    const nameMap = new Map((businesses ?? []).map((business: any) => [business.id, business] as const))
    return {
      rows: rows.map((row) => ({
        ...row,
        name: nameMap.get(row.business_id)?.name,
        entity_type: nameMap.get(row.business_id)?.entity_type,
      })),
      error: null,
    }
  } catch (lookupError) {
    console.error('Accessible business lookup failed:', lookupError)
    return { rows: [], error: 'Your business memberships could not be verified. Retry before continuing.' }
  }
}

export function BusinessProvider({ children }: { children: ReactNode }) {
  const { staff, session } = useAuth()
  const userId = staff?.user_id ?? session?.user?.id ?? null
  const defaultBid = staff?.business_id ?? null

  const [accessible, setAccessible] = useState<AccessibleBusiness[]>([])
  const [activeBusinessId, setActiveBusinessId] = useState<string | null>(null)
  const [resolvedUserId, setResolvedUserId] = useState<string | null>(null)
  const [loading, setLoading] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const loadGeneration = useRef(0)

  const refresh = useCallback(async () => {
    if (!userId) return
    const generation = ++loadGeneration.current
    setLoading(true)
    const result = await loadAccessibleBusinesses()
    if (generation !== loadGeneration.current) return
    setAccessible(result.rows)
    setError(result.error)

    let saved: string | null = null
    try {
      saved = window.localStorage.getItem(STORAGE_KEY(userId))
    } catch {
      // Storage is optional; the server membership set remains authoritative.
    }
    setActiveBusinessId(resolveActiveBusinessId(result.rows, saved, defaultBid))
    setResolvedUserId(userId)
    setLoading(false)
  }, [userId, defaultBid])

  useEffect(() => {
    const generation = ++loadGeneration.current
    let mounted = true

    // Clear the previous account's workspace immediately. The render below
    // also hides old state until resolvedUserId matches the current identity.
    setAccessible([])
    setActiveBusinessId(null)
    setResolvedUserId(null)
    setError(null)

    if (!userId) {
      setResolvedUserId(userId)
      setLoading(false)
      return () => {
        mounted = false
        if (loadGeneration.current === generation) loadGeneration.current++
      }
    }

    setLoading(true)
    ;(async () => {
      const result = await loadAccessibleBusinesses()
      if (!mounted || generation !== loadGeneration.current) return
      setAccessible(result.rows)
      setError(result.error)

      let saved: string | null = null
      try {
        saved = window.localStorage.getItem(STORAGE_KEY(userId))
      } catch {
        // Storage is optional; the server membership set remains authoritative.
      }
      setActiveBusinessId(resolveActiveBusinessId(result.rows, saved, defaultBid))
      setResolvedUserId(userId)
      setLoading(false)
    })()

    return () => {
      mounted = false
      if (loadGeneration.current === generation) loadGeneration.current++
    }
  }, [userId, defaultBid])

  const identityResolved = resolvedUserId === userId
  const visibleAccessible = userId && identityResolved ? accessible : []
  const visibleActiveBusinessId = userId && identityResolved ? activeBusinessId : null
  const visibleLoading = userId ? (!identityResolved || loading) : false
  const visibleError = userId && identityResolved ? error : null

  useEffect(() => {
    auditLogger.setBusinessContext(visibleActiveBusinessId, userId)
  }, [visibleActiveBusinessId, userId])

  const setActiveBusiness = useCallback((businessId: string) => {
    if (!userId || !identityResolved || !accessible.some((business) => business.business_id === businessId)) return
    setActiveBusinessId(businessId)
    try {
      window.localStorage.setItem(STORAGE_KEY(userId), businessId)
    } catch {
      // A failed preference write must not block an authorized workspace switch.
    }
    clearExperienceContextCache()
  }, [userId, identityResolved, accessible])

  const value = useMemo<BusinessContextValue>(() => ({
    activeBusinessId: visibleActiveBusinessId,
    accessibleBusinesses: visibleAccessible,
    canSwitch: new Set(visibleAccessible.map((business) => business.business_id)).size > 1,
    setActiveBusiness,
    refresh,
    loading: visibleLoading,
    error: visibleError,
  }), [
    visibleActiveBusinessId,
    visibleAccessible,
    setActiveBusiness,
    refresh,
    visibleLoading,
    visibleError,
  ])

  return <BusinessContext.Provider value={value}>{children}</BusinessContext.Provider>
}

export function useBusiness(): BusinessContextValue {
  const ctx = useContext(BusinessContext)
  if (!ctx) throw new Error('useBusiness must be used within a BusinessProvider')
  return ctx
}

/**
 * Resolve the effective business id for a page. If the provider is mounted,
 * its verified selection is authoritative even while null/loading; only pages
 * outside the provider retain the legacy staff.business_id fallback.
 */
export function useActiveBusinessId(staff: Staff | null | undefined): string | null {
  const ctx = useContext(BusinessContext)
  return ctx ? ctx.activeBusinessId : staff?.business_id ?? null
}
