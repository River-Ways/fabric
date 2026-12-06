// Two-flag module access gate. The server is the single authority.
// can_access_module(business_id, module_key) returns can_access = entitled AND ready.
// Client failures must never grant access. Client cache entries are scoped to the
// authenticated user, membership, role, workspace and module: a different member
// in the same workspace must never inherit another member's cached result.

import { useEffect, useState } from 'react'
import { supabase } from './supabase'
import { useAuth } from './AuthContext'

export type ModuleKey =
  | 'finance' | 'chat' | 'crm' | 'tasks' | 'reports' | 'hr' | 'projects'
  | 'inventory' | 'knowledge' | 'approvals' | 'calendar' | 'legal'
  | 'procurement' | 'intelligence' | 'market' | 'memory' | 'reality_gap'
  | 'self_audit' | 'cockpit' | 'wall' | 'automations' | 'sso' | 'api'
  | 'multi_company' | 'security' | 'discovery'

interface ModuleAccess {
  can_access: boolean
  entitled: boolean
  ready: boolean
}

const CLOSED: ModuleAccess = { can_access: false, entitled: false, ready: false }
const MODULE_ACCESS_CACHE_TTL_MS = 30_000
const cache = new Map<string, { access: ModuleAccess; expiresAt: number }>()

/** Stable identity for access decisions; role changes and account switches invalidate old entries. */
export function moduleAccessIdentity(userId: string | null | undefined, staffId: string | null | undefined, role: string | null | undefined, businessId: string | null | undefined): string | null {
  if (!userId || !staffId || !role || !businessId) return null
  return [userId, staffId, role, businessId].join(':')
}

function isRpcMissing(error: any): boolean {
  if (!error) return false
  const code = error.code || ''
  const msg = (error.message || '').toLowerCase()
  return code === 'PGRST202' || code === '404' || msg.includes('could not find the function')
}

export function useModuleAccess(module: ModuleKey) {
  const { staff, session } = useAuth()
  const identity = moduleAccessIdentity(session?.user?.id, staff?.id, staff?.role, staff?.business_id)
  const bid = staff?.business_id
  const key = identity ? `${identity}:${module}` : null
  const [stored, setStored] = useState<{ key: string | null; access: ModuleAccess; loading: boolean }>({
    key: null, access: CLOSED, loading: false,
  })

  // Derive synchronously from the current identity. On an account/workspace/role
  // switch, the previous member's access is closed before the next effect runs.
  const access = key && stored.key === key ? stored.access : CLOSED
  const loading = Boolean(key && (stored.key !== key || stored.loading))

  useEffect(() => {
    if (!key || !bid) {
      setStored({ key: null, access: CLOSED, loading: false })
      return
    }
    const cached = cache.get(key)
    if (cached && cached.expiresAt > Date.now()) {
      setStored({ key, access: cached.access, loading: false })
      return
    }
    if (cached) cache.delete(key)

    let active = true
    setStored({ key, access: CLOSED, loading: true })
    supabase.rpc('can_access_module', { p_business_id: bid, p_module_key: module })
      .then(({ data, error }) => {
        if (!active) return
        if (error || isRpcMissing(error)) {
          cache.set(key, { access: CLOSED, expiresAt: Date.now() + MODULE_ACCESS_CACHE_TTL_MS })
          setStored({ key, access: CLOSED, loading: false })
          return
        }
        const row = (Array.isArray(data) ? data[0] : data) as Partial<ModuleAccess> | null
        const next: ModuleAccess = {
          can_access: row?.can_access === true,
          entitled: row?.entitled === true,
          ready: row?.ready === true,
        }
        cache.set(key, { access: next, expiresAt: Date.now() + MODULE_ACCESS_CACHE_TTL_MS })
        setStored({ key, access: next, loading: false })
      }, () => {
        if (!active) return
        cache.set(key, { access: CLOSED, expiresAt: Date.now() + MODULE_ACCESS_CACHE_TTL_MS })
        setStored({ key, access: CLOSED, loading: false })
      })
    return () => { active = false }
  }, [bid, key, module])

  return { ...access, loading }
}

export function useAccessibleModules() {
  const { staff, session } = useAuth()
  const bid = staff?.business_id
  const identity = moduleAccessIdentity(session?.user?.id, staff?.id, staff?.role, bid)
  const [stored, setStored] = useState<{ identity: string | null; modules: Set<string>; loading: boolean }>({
    identity: null, modules: new Set(), loading: false,
  })

  // Never expose the previous identity's set during the render before effects run.
  const modules = identity && stored.identity === identity ? stored.modules : new Set<string>()
  const loading = Boolean(identity && (stored.identity !== identity || stored.loading))

  useEffect(() => {
    if (!identity || !bid) {
      setStored({ identity: null, modules: new Set(), loading: false })
      return
    }
    let active = true
    setStored({ identity, modules: new Set(), loading: true })
    supabase.rpc('list_accessible_modules', { p_business_id: bid })
      .then(({ data, error }) => {
        if (!active) return
        if (error || isRpcMissing(error)) {
          setStored({ identity, modules: new Set(), loading: false })
          return
        }
        const next = new Set<string>()
        ;(data as any[] | null)?.forEach?.((r: any) => {
          if (r?.can_access === true && r?.entitled === true && r?.ready === true) next.add(r.module_key)
        })
        setStored({ identity, modules: next, loading: false })
      }, () => {
        if (!active) return
        setStored({ identity, modules: new Set(), loading: false })
      })
    return () => { active = false }
  }, [bid, identity])

  return { modules, loading }
}

export function clearModuleAccessCache() { cache.clear() }
