// Two-flag module access gate. The server is the single authority.
// can_access_module(business_id, module_key) returns can_access = entitled AND ready.
// Client failures must never grant access — and they must not be mistaken for a
// verified entitlement denial either.

import { useCallback, useEffect, useRef, useState } from 'react'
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

export type ModuleAccessErrorKind = 'missing' | 'transient'

export interface ModuleAccessState extends ModuleAccess {
  loading: boolean
  error: string | null
  errorKind: ModuleAccessErrorKind | null
  retry: () => void
}

const CLOSED: ModuleAccess = { can_access: false, entitled: false, ready: false }
const cache = new Map<string, ModuleAccess>()
const inflight = new Map<string, Promise<ModuleAccessLookup>>()
const accessibleInflight = new Map<string, Promise<AccessibleModulesLookup>>()

type LookupFailure = {
  ok: false
  kind: ModuleAccessErrorKind
  message: string
}

type ModuleAccessLookup =
  | { ok: true; access: ModuleAccess }
  | LookupFailure

type AccessibleModulesLookup =
  | { ok: true; modules: Set<string> }
  | LookupFailure

function isRpcMissing(error: any): boolean {
  if (!error) return false
  const code = error.code || ''
  const msg = (error.message || '').toLowerCase()
  return code === 'PGRST202' || code === '404' || msg.includes('could not find the function')
}

function failureMessage(kind: ModuleAccessErrorKind): string {
  return kind === 'missing'
    ? 'The module access service is not available in this workspace yet.'
    : 'The module access check did not complete. This is usually temporary.'
}

function errorKindFor(error: any): ModuleAccessErrorKind {
  return isRpcMissing(error) ? 'missing' : 'transient'
}

function fetchModuleAccess(businessId: string, module: ModuleKey): Promise<ModuleAccessLookup> {
  const cacheKey = `${businessId}:${module}`
  const existing = inflight.get(cacheKey)
  if (existing) return existing

  let promise: Promise<ModuleAccessLookup>
  promise = Promise.resolve(supabase
    .rpc('can_access_module', { p_business_id: businessId, p_module_key: module }))
    .then(({ data, error }) => {
      if (error) {
        const kind = errorKindFor(error)
        return { ok: false, kind, message: failureMessage(kind) } as LookupFailure
      }
      const row = (Array.isArray(data) ? data[0] : data) as Partial<ModuleAccess> | null
      if (
        !row
        || typeof row.can_access !== 'boolean'
        || typeof row.entitled !== 'boolean'
        || typeof row.ready !== 'boolean'
      ) {
        return {
          ok: false,
          kind: 'transient',
          message: 'The module access response was incomplete. This is usually temporary.',
        } as LookupFailure
      }
      return {
        ok: true,
        access: {
          can_access: row.can_access,
          entitled: row.entitled,
          ready: row.ready,
        },
      } as ModuleAccessLookup
    })
    .catch(() => ({
      ok: false,
      kind: 'transient',
      message: failureMessage('transient'),
    } as LookupFailure))
    .finally(() => {
      if (inflight.get(cacheKey) === promise) inflight.delete(cacheKey)
    })

  inflight.set(cacheKey, promise)
  return promise
}

export function useModuleAccess(module: ModuleKey): ModuleAccessState {
  const { staff } = useAuth()
  const bid = staff?.business_id
  const key = bid ? `${bid}:${module}` : ''
  const [access, setAccess] = useState<ModuleAccess>(() => (key ? cache.get(key) ?? CLOSED : CLOSED))
  const [error, setError] = useState<string | null>(null)
  const [errorKind, setErrorKind] = useState<ModuleAccessErrorKind | null>(null)
  const [loading, setLoading] = useState(Boolean(bid && !cache.has(key)))
  const [retryNonce, setRetryNonce] = useState(0)
  const autoAttemptRef = useRef(0)
  const retryTimerRef = useRef<number | null>(null)

  const retry = useCallback(() => {
    autoAttemptRef.current = 0
    setRetryNonce((current) => current + 1)
  }, [])

  useEffect(() => {
    if (!bid) {
      setLoading(false)
      setAccess(CLOSED)
      setError(null)
      setErrorKind(null)
      return
    }

    const cacheKey = `${bid}:${module}`
    const cached = cache.get(cacheKey)
    if (cached) {
      setAccess(cached)
      setError(null)
      setErrorKind(null)
      setLoading(false)
      return
    }

    let active = true
    setLoading(true)
    setError(null)
    setErrorKind(null)

    void fetchModuleAccess(bid, module).then((result) => {
      if (!active) return
      if (result.ok) {
        cache.set(cacheKey, result.access)
        setAccess(result.access)
        setError(null)
        setErrorKind(null)
        setLoading(false)
        autoAttemptRef.current = 0
        return
      }

      // Never cache a failure as an entitlement decision. A transient failure
      // is shown as an error with retry, not as "needs a higher plan".
      setAccess(CLOSED)
      setError(result.message)
      setErrorKind(result.kind)
      setLoading(false)

      if (
        result.kind === 'transient'
        && autoAttemptRef.current < 2
        && (typeof navigator === 'undefined' || navigator.onLine !== false)
      ) {
        const attempt = autoAttemptRef.current
        retryTimerRef.current = window.setTimeout(() => {
          autoAttemptRef.current = attempt + 1
          setRetryNonce((current) => current + 1)
        }, 500 * 2 ** attempt)
      }
    })

    return () => {
      active = false
      if (retryTimerRef.current !== null) {
        window.clearTimeout(retryTimerRef.current)
        retryTimerRef.current = null
      }
    }
  }, [bid, module, retryNonce])

  // A browser that comes back online should recover without a reload.
  useEffect(() => {
    if (typeof window === 'undefined') return
    const onOnline = () => {
      if (errorKind) retry()
    }
    window.addEventListener('online', onOnline)
    return () => window.removeEventListener('online', onOnline)
  }, [errorKind, retry])

  return { ...access, loading, error, errorKind, retry }
}

function fetchAccessibleModules(businessId: string): Promise<AccessibleModulesLookup> {
  const existing = accessibleInflight.get(businessId)
  if (existing) return existing

  let promise: Promise<AccessibleModulesLookup>
  promise = Promise.resolve(supabase
    .rpc('list_accessible_modules', { p_business_id: businessId }))
    .then(({ data, error }) => {
      if (error) {
        const kind = errorKindFor(error)
        return { ok: false, kind, message: failureMessage(kind) } as LookupFailure
      }
      const next = new Set<string>()
      ;(data as any[] | null)?.forEach?.((row: any) => {
        // The canonical migration returns entitled + ready; the live deployment
        // also returns can_access. Accept both shapes without weakening the
        // decision: when can_access is present it must be true.
        const canAccess = row?.can_access === undefined
          ? row?.entitled === true && row?.ready === true
          : row?.can_access === true
        if (canAccess && row?.entitled === true && row?.ready === true) {
          next.add(row.module_key)
        }
      })
      return { ok: true, modules: next } as AccessibleModulesLookup
    })
    .catch(() => ({
      ok: false,
      kind: 'transient',
      message: failureMessage('transient'),
    } as LookupFailure))
    .finally(() => {
      if (accessibleInflight.get(businessId) === promise) accessibleInflight.delete(businessId)
    })

  accessibleInflight.set(businessId, promise)
  return promise
}

export function useAccessibleModules() {
  const { staff } = useAuth()
  const bid = staff?.business_id
  const [modules, setModules] = useState<Set<string>>(new Set())
  const [loading, setLoading] = useState(Boolean(bid))
  const [error, setError] = useState<string | null>(null)
  const [errorKind, setErrorKind] = useState<ModuleAccessErrorKind | null>(null)
  const [retryNonce, setRetryNonce] = useState(0)
  const autoAttemptRef = useRef(0)
  const retryTimerRef = useRef<number | null>(null)

  const retry = useCallback(() => {
    autoAttemptRef.current = 0
    setRetryNonce((current) => current + 1)
  }, [])

  useEffect(() => {
    if (!bid) {
      setModules(new Set())
      setLoading(false)
      setError(null)
      setErrorKind(null)
      return
    }

    let active = true
    setLoading(true)
    setError(null)
    setErrorKind(null)

    void fetchAccessibleModules(bid).then((result) => {
      if (!active) return
      if (result.ok) {
        setModules(result.modules)
        setError(null)
        setErrorKind(null)
        setLoading(false)
        autoAttemptRef.current = 0
        return
      }

      setModules(new Set())
      setError(result.message)
      setErrorKind(result.kind)
      setLoading(false)

      if (
        result.kind === 'transient'
        && autoAttemptRef.current < 2
        && (typeof navigator === 'undefined' || navigator.onLine !== false)
      ) {
        const attempt = autoAttemptRef.current
        retryTimerRef.current = window.setTimeout(() => {
          autoAttemptRef.current = attempt + 1
          setRetryNonce((current) => current + 1)
        }, 500 * 2 ** attempt)
      }
    })

    return () => {
      active = false
      if (retryTimerRef.current !== null) {
        window.clearTimeout(retryTimerRef.current)
        retryTimerRef.current = null
      }
    }
  }, [bid, retryNonce])

  useEffect(() => {
    if (typeof window === 'undefined') return
    const onOnline = () => {
      if (errorKind) retry()
    }
    window.addEventListener('online', onOnline)
    return () => window.removeEventListener('online', onOnline)
  }, [errorKind, retry])

  return { modules, loading, error, errorKind, retry }
}

export function clearModuleAccessCache() {
  cache.clear()
  inflight.clear()
  accessibleInflight.clear()
}
