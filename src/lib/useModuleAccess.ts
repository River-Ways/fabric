// Two-flag module access gate. The server is the single authority.
// can_access_module(business_id, module_key) returns can_access = entitled AND ready.
// Client failures must never grant access. The requested business is always the
// verified active workspace; the AuthContext home-business row is not a fallback.

import { useEffect, useState } from 'react'
import { supabase } from './supabase'
import { useBusiness } from './BusinessContext'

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
const cache = new Map<string, ModuleAccess>()

function isRpcMissing(error: any): boolean {
  if (!error) return false
  const code = error.code || ''
  const msg = (error.message || '').toLowerCase()
  return code === 'PGRST202' || code === '404' || msg.includes('could not find the function')
}

export function useModuleAccess(module: ModuleKey) {
  const { activeBusinessId, loading: businessLoading } = useBusiness()
  const key = activeBusinessId ? `${activeBusinessId}:${module}` : ''
  const [resolved, setResolved] = useState<{ key: string; access: ModuleAccess } | null>(
    () => key && cache.has(key) ? { key, access: cache.get(key)! } : null,
  )

  useEffect(() => {
    if (businessLoading) return
    if (!activeBusinessId || !key) {
      setResolved(null)
      return
    }
    const cached = cache.get(key)
    if (cached) {
      setResolved({ key, access: cached })
      return
    }

    let active = true
    setResolved(null)
    supabase.rpc('can_access_module', { p_business_id: activeBusinessId, p_module_key: module })
      .then(({ data, error }) => {
        if (!active) return
        if (error || isRpcMissing(error)) {
          cache.set(key, CLOSED)
          setResolved({ key, access: CLOSED })
          return
        }
        const row = (Array.isArray(data) ? data[0] : data) as Partial<ModuleAccess> | null
        const next: ModuleAccess = {
          can_access: row?.can_access === true,
          entitled: row?.entitled === true,
          ready: row?.ready === true,
        }
        cache.set(key, next)
        setResolved({ key, access: next })
      }, () => {
        if (!active) return
        cache.set(key, CLOSED)
        setResolved({ key, access: CLOSED })
      })
    return () => { active = false }
  }, [activeBusinessId, businessLoading, key, module])

  const access = resolved?.key === key ? resolved.access : CLOSED
  return { ...access, loading: businessLoading || (!!key && resolved?.key !== key) }
}

export function useAccessibleModules() {
  const { activeBusinessId, loading: businessLoading } = useBusiness()
  const [resolved, setResolved] = useState<{ businessId: string; modules: Set<string> } | null>(null)

  useEffect(() => {
    if (businessLoading) return
    if (!activeBusinessId) {
      setResolved(null)
      return
    }
    let active = true
    setResolved(null)
    supabase.rpc('list_accessible_modules', { p_business_id: activeBusinessId })
      .then(({ data, error }) => {
        if (!active) return
        if (error || isRpcMissing(error)) {
          setResolved({ businessId: activeBusinessId, modules: new Set() })
          return
        }
        const next = new Set<string>()
        ;(data as any[] | null)?.forEach?.((r: any) => {
          if (r?.can_access === true && r?.entitled === true && r?.ready === true) next.add(r.module_key)
        })
        setResolved({ businessId: activeBusinessId, modules: next })
      }, () => {
        if (active) setResolved({ businessId: activeBusinessId, modules: new Set() })
      })
    return () => { active = false }
  }, [activeBusinessId, businessLoading])

  const modules = resolved?.businessId === activeBusinessId ? resolved.modules : new Set<string>()
  return { modules, loading: businessLoading || (!!activeBusinessId && resolved?.businessId !== activeBusinessId) }
}

export function clearModuleAccessCache() { cache.clear() }
