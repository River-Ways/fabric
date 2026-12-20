import { useCallback, useEffect, useState } from 'react'
import { supabase } from './supabase'

export interface FeatureInterestResult {
  ok: boolean
  reason?: 'unavailable' | 'error'
  message?: string
}

function isMissingRpc(error: { code?: string; message?: string } | null): boolean {
  if (!error) return false
  const code = error.code ?? ''
  const message = (error.message ?? '').toLowerCase()
  return (
    code === 'PGRST202' ||
    code === '42883' ||
    message.includes('could not find the function') ||
    message.includes('no matches were found') ||
    message.includes('schema cache')
  )
}

/**
 * The feature keys this person has registered interest in for one business.
 *
 * `businessId` is the active business, not "the user's business": a person can
 * belong to several, and the server verifies membership before reading. When
 * it is null the answer is unknown, so the UI must show "unavailable" — never
 * "no interest".
 */
export async function fetchMyFeatureInterest(businessId: string | null): Promise<Set<string> | null> {
  if (!businessId) return null
  try {
    const { data, error } = await supabase.rpc('my_feature_interest', { p_business_id: businessId })
    if (error) return null
    const rows = (data ?? []) as Array<{ feature_key?: string }>
    return new Set(rows.map((row) => row.feature_key).filter((key): key is string => Boolean(key)))
  } catch {
    return null
  }
}

/**
 * Record interest in an unreleased feature for the active business. A failure
 * is reported as a failure: there is no optimistic success path, because
 * "I'm interested" that silently does nothing is worse than a visible error.
 */
export async function registerFeatureInterest(
  featureKey: string,
  businessId: string | null,
  note?: string,
): Promise<FeatureInterestResult> {
  if (!businessId) {
    return { ok: false, reason: 'error', message: 'No active business to record this against.' }
  }
  try {
    const { error } = await supabase.rpc('register_feature_interest', {
      p_feature_key: featureKey,
      p_note: note ?? null,
      p_business_id: businessId,
    })
    if (error) {
      return isMissingRpc(error)
        ? { ok: false, reason: 'unavailable', message: 'Interest registration is not enabled yet.' }
        : { ok: false, reason: 'error', message: error.message }
    }
    return { ok: true }
  } catch {
    return { ok: false, reason: 'error', message: 'Interest registration failed. Please try again.' }
  }
}

interface InterestState {
  businessId: string | null
  registered: Set<string>
  available: boolean | null
  pending: string | null
  error: string | null
}

function emptyInterestState(businessId: string | null): InterestState {
  return {
    businessId,
    registered: new Set(),
    // Without a business there is no tenant to record against, so the action
    // is unavailable rather than "nothing registered".
    available: businessId ? null : false,
    pending: null,
    error: null,
  }
}

export function useFeatureInterest(businessId: string | null) {
  const [state, setState] = useState<InterestState>(() => emptyInterestState(businessId))

  // State is keyed by business. When the active business changes, the previous
  // business's keys are ignored during render — before the new fetch resolves —
  // so a capability never shows "Interest recorded" for the wrong tenant.
  const current = state.businessId === businessId ? state : emptyInterestState(businessId)

  useEffect(() => {
    let active = true
    if (!businessId) return () => { active = false }
    fetchMyFeatureInterest(businessId).then((keys) => {
      if (!active) return
      setState({
        businessId,
        registered: keys ?? new Set(),
        available: keys !== null,
        pending: null,
        error: null,
      })
    })
    return () => { active = false }
  }, [businessId])

  const register = useCallback(
    async (featureKey: string) => {
      setState((previous) => ({
        ...(previous.businessId === businessId ? previous : emptyInterestState(businessId)),
        pending: featureKey,
        error: null,
      }))

      const result = await registerFeatureInterest(featureKey, businessId)

      setState((previous) => {
        const base = previous.businessId === businessId ? previous : emptyInterestState(businessId)
        if (result.ok) {
          return {
            ...base,
            registered: new Set(base.registered).add(featureKey),
            pending: null,
            error: null,
          }
        }
        return {
          ...base,
          available: result.reason === 'unavailable' ? false : base.available,
          pending: null,
          error: result.message ?? 'Interest registration failed.',
        }
      })

      return result
    },
    [businessId],
  )

  return {
    registered: current.registered,
    available: current.available,
    pending: current.pending,
    error: current.error,
    register,
  }
}
