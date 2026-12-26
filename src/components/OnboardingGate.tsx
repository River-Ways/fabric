import { useEffect, useState } from 'react'
import { Navigate } from 'react-router-dom'
import { useAuth, type MembershipState } from '../lib/AuthContext'
import { supabase } from '../lib/supabase'

type Identity = {
  staff_id: string
  business_id: string
  role: string
  active: boolean
}

export type OnboardingGateView = 'loading' | 'login' | 'error' | 'redirect_app' | 'onboarding'

/**
 * The gate's decision, separated from rendering so every branch — including a
 * bypass attempt — can be asserted without mounting the router.
 *
 * This is a routing decision, not an authorization boundary: role, module and
 * workspace entitlements are enforced by RLS and the module gate. A failed
 * identity lookup resolves to 'error', never 'onboarding', so an unverified
 * account is never offered the business-creation wizard.
 */
export function resolveOnboardingGateView(input: {
  membership: MembershipState
  identityChecked: boolean
  identityError: boolean
  hasIdentity: boolean
}): OnboardingGateView {
  const { membership, identityChecked, identityError, hasIdentity } = input
  if (membership === 'loading' || (membership === 'onboarding_required' && !identityChecked)) return 'loading'
  if (membership === 'anonymous') return 'login'
  if (membership === 'error' || identityError) return 'error'
  if (membership === 'member' || membership === 'deactivated' || hasIdentity) return 'redirect_app'
  return 'onboarding'
}

/**
 * The onboarding route is for genuinely new accounts only.
 * AuthContext is normally authoritative, but this gate performs one additional
 * SECURITY DEFINER identity check before rendering the business-creation wizard.
 */
export default function OnboardingGate({ children }: { children: React.ReactNode }) {
  const { membership, refreshStaff } = useAuth()
  const [identity, setIdentity] = useState<Identity | null>(null)
  const [identityChecked, setIdentityChecked] = useState(false)
  const [identityError, setIdentityError] = useState(false)
  const [retryToken, setRetryToken] = useState(0)

  useEffect(() => {
    let cancelled = false

    if (membership !== 'onboarding_required') {
      setIdentity(null)
      setIdentityChecked(true)
      setIdentityError(false)
      return
    }

    setIdentityChecked(false)
    setIdentityError(false)

    // A rejected request must settle the check. Without this the gate stays on
    // the loading branch forever and the visitor has no way out.
    const onRejected = (requestError: unknown) => {
      if (cancelled) return
      console.warn('Onboarding identity resolver request failed:', requestError)
      setIdentityError(true)
      setIdentityChecked(true)
    }

    void supabase.rpc('resolve_current_user_context').then(({ data, error }) => {
      if (cancelled) return
      if (error) {
        console.warn('Onboarding identity resolver failed:', error)
        setIdentityError(true)
        setIdentityChecked(true)
        return
      }

      const row = Array.isArray(data) ? data[0] : data
      if (row?.staff_id && row?.business_id) {
        setIdentity({
          staff_id: row.staff_id,
          business_id: row.business_id,
          role: row.role || 'staff',
          active: row.active !== false,
        })
      } else {
        setIdentity(null)
      }
      setIdentityChecked(true)
    }, onRejected)

    return () => { cancelled = true }
  }, [membership, retryToken])

  const view = resolveOnboardingGateView({
    membership,
    identityChecked,
    identityError,
    hasIdentity: Boolean(identity),
  })

  if (view === 'loading') {
    return (
      <div className="min-h-screen flex items-center justify-center bg-white" aria-busy="true">
        <div role="status" aria-live="polite" className="flex flex-col items-center gap-3 text-center px-6">
          <div className="w-10 h-10 rounded-xl bg-[var(--av-primary)] flex items-center justify-center">
            <span className="text-white font-bold text-lg">A</span>
          </div>
          <div aria-hidden="true" className="w-7 h-7 border-2 border-[var(--av-border)] border-t-[var(--av-primary)] rounded-full animate-spin" />
          <p className="text-sm text-[var(--av-text-muted)]">Restoring your workspace…</p>
        </div>
      </div>
    )
  }

  if (view === 'login') return <Navigate to="/login" replace />

  if (view === 'error') {
    return (
      <div className="min-h-screen flex items-center justify-center bg-white">
        <div className="flex flex-col items-center gap-4 text-center px-4">
          <div className="w-10 h-10 rounded-xl bg-[var(--av-primary)] flex items-center justify-center">
            <span className="text-white font-bold text-lg">A</span>
          </div>
          <p className="text-[var(--av-text)] font-medium">We couldn't verify your account</p>
          <p className="text-sm text-[var(--av-text-muted)]">Your workspace was not changed. Check your connection and try again.</p>
          <button
            onClick={() => {
              setIdentityError(false)
              setIdentityChecked(false)
              setRetryToken(value => value + 1)
              void refreshStaff()
            }}
            className="px-5 py-2 rounded-lg bg-[var(--av-primary)] text-white text-sm hover:bg-[var(--av-primary-hover)]"
          >
            Retry
          </button>
        </div>
      </div>
    )
  }

  if (view === 'redirect_app') return <Navigate to="/app" replace />

  return <>{children}</>
}
