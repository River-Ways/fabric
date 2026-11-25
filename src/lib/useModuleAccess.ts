// Two-flag module access gate. The server is the single authority.
// can_access_module(business_id, module_key) returns can_access = entitled AND ready.
// Client failures must never grant access.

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
const cache = new Map<string, ModuleAccess>()

type ModuleAccessState = { key: string; access: ModuleAccess; loading: boolean }
type AccessibleModulesState = { businessId: string; modules: Set<string>; loading: boolean }

export function selectModuleAccessState(
  state: ModuleAccessState,
  currentKey: string,
  hasBusiness: boolean,
): Pick<ModuleAccessState, 'access' | 'loading'> {
  if (!hasBusiness) return { access: CLOSED, loading: false }
  // A previous business/module's answer must never authorize the first render
  // after the active context changes and before the new RPC has resolved.
  if (state.key !== currentKey) return { access: CLOSED, loading: true }
  return { access: state.access, loading: state.loading }
}

export function selectAccessibleModulesState(
  state: AccessibleModulesState,
  currentBusinessId: string,
): Pick<AccessibleModulesState, 'modules' | 'loading'> {
  if (!currentBusinessId) return { modules: new Set<string>(), loading: false }
  if (state.businessId !== currentBusinessId) return { modules: new Set<string>(), loading: true }
  return { modules: state.modules, loading: state.loading }
}

function isRpcMissing(error: any): boolean {
  if (!error) return false
  const code = error.code || ''
  const msg = (error.message || '').toLowerCase()
  return code === 'PGRST202' || code === '404' || msg.includes('could not find the function')
}

export function useModuleAccess(module: ModuleKey) {
  const { staff } = useAuth()
  const bid = staff?.business_id
  const key = bid ? `${bid}:${module}` : ''
  const [state, setState] = useState<ModuleAccessState>(() => ({
    key,
    access: key ? (cache.get(key) ?? CLOSED) : CLOSED,
    loading: Boolean(bid && !cache.has(key)),
  }))

  useEffect(() => {
    if (!bid) {
      setState({ key: '', access: CLOSED, loading: false })
      return
    }
    const cacheKey = `${bid}:${module}`
    const cached = cache.get(cacheKey)
    if (cached) {
      setState({ key: cacheKey, access: cached, loading: false })
      return
    }
    let active = true
    setState({ key: cacheKey, access: CLOSED, loading: true })
    supabase.rpc('can_access_module', { p_business_id: bid, p_module_key: module })
      .then(({ data, error }) => {
        if (!active) return
        if (error || isRpcMissing(error)) {
          cache.set(cacheKey, CLOSED)
          setState({ key: cacheKey, access: CLOSED, loading: false })
          return
        }
        const row = (Array.isArray(data) ? data[0] : data) as Partial<ModuleAccess> | null
        const next: ModuleAccess = {
          can_access: row?.can_access === true,
          entitled: row?.entitled === true,
          ready: row?.ready === true,
        }
        cache.set(cacheKey, next)
        setState({ key: cacheKey, access: next, loading: false })
      }, () => {
        if (!active) return
        cache.set(cacheKey, CLOSED)
        setState({ key: cacheKey, access: CLOSED, loading: false })
      })
    return () => { active = false }
  }, [bid, module])

  return selectModuleAccessState(state, key, Boolean(bid))
}

export function useAccessibleModules() {
  const { staff } = useAuth()
  const bid = staff?.business_id
  const [state, setState] = useState<AccessibleModulesState>(() => ({
    businessId: bid ?? '',
    modules: new Set<string>(),
    loading: Boolean(bid),
  }))

  useEffect(() => {
    if (!bid) {
      setState({ businessId: '', modules: new Set<string>(), loading: false })
      return
    }
    let active = true
    setState({ businessId: bid, modules: new Set<string>(), loading: true })
    supabase.rpc('list_accessible_modules', { p_business_id: bid })
      .then(({ data, error }) => {
        if (!active) return
        if (error || isRpcMissing(error)) {
          setState({ businessId: bid, modules: new Set<string>(), loading: false })
          return
        }
        const next = new Set<string>()
        ;(data as any[] | null)?.forEach?.((r: any) => {
          if (r?.can_access === true && r?.entitled === true && r?.ready === true) next.add(r.module_key)
        })
        setState({ businessId: bid, modules: next, loading: false })
      }, () => {
        if (!active) return
        setState({ businessId: bid, modules: new Set<string>(), loading: false })
      })
    return () => { active = false }
  }, [bid])

  return selectAccessibleModulesState(state, bid ?? '')
}

export function clearModuleAccessCache() { cache.clear() }
