import { useEffect, useState, type FormEvent, type ReactNode } from 'react'
import { Link } from 'react-router-dom'
import { supabase } from '../../lib/supabase'
import { useAuth } from '../../lib/AuthContext'

type AdminScope = 'platform' | 'riverways'
type GateState = 'checking' | 'denied' | 'enroll-required' | 'enroll' | 'challenge' | 'ready' | 'error'

interface PlatformAdminMfaGateProps {
  children: ReactNode
  scope: AdminScope
}

export default function PlatformAdminMfaGate({ children, scope }: PlatformAdminMfaGateProps) {
  const { session } = useAuth()
  const [state, setState] = useState<GateState>('checking')
  const [factorId, setFactorId] = useState<string | null>(null)
  const [challengeId, setChallengeId] = useState<string | null>(null)
  const [qrCode, setQrCode] = useState<string | null>(null)
  const [secret, setSecret] = useState<string | null>(null)
  const [code, setCode] = useState('')
  const [error, setError] = useState<string | null>(null)
  const [busy, setBusy] = useState(false)
  const [retry, setRetry] = useState(0)

  const title = scope === 'platform' ? 'Avenize platform administrator' : 'Riverways platform administrator'
  const identityRpc = scope === 'platform' ? 'is_platform_admin_identity' : 'is_riverways_admin_identity'

  useEffect(() => {
    let cancelled = false

    const checkAccess = async () => {
      setState('checking')
      setError(null)

      try {
        if (!session?.user?.id) throw new Error('An authenticated session is required.')

        const { data: isAdmin, error: identityError } = await supabase.rpc(identityRpc)
        if (identityError) throw identityError
        if (isAdmin !== true) {
          if (!cancelled) setState('denied')
          return
        }

        const { data: assurance, error: assuranceError } =
          await supabase.auth.mfa.getAuthenticatorAssuranceLevel()
        if (assuranceError) throw assuranceError
        if (assurance.currentLevel === 'aal2') {
          if (!cancelled) setState('ready')
          return
        }

        const { data: factors, error: factorsError } = await supabase.auth.mfa.listFactors()
        if (factorsError) throw factorsError

        const verifiedFactor = [...(factors.totp ?? []), ...(factors.phone ?? [])]
          .find((factor) => factor.status === 'verified')

        if (verifiedFactor) {
          const { data: challenge, error: challengeError } =
            await supabase.auth.mfa.challenge({ factorId: verifiedFactor.id })
          if (challengeError) throw challengeError
          if (!cancelled) {
            setFactorId(verifiedFactor.id)
            setChallengeId(challenge.id)
            setState('challenge')
          }
          return
        }

        if (!cancelled) setState('enroll-required')
      } catch (cause) {
        if (!cancelled) {
          console.warn('Platform administrator MFA check failed:', cause)
          setError('A secure administrator check could not be completed. Access remains blocked. Retry the check.')
          setState('error')
        }
      }
    }

    void checkAccess()
    return () => { cancelled = true }
  }, [identityRpc, retry, session?.access_token, session?.user?.id])

  const startEnrollment = async () => {
    if (busy) return
    setBusy(true)
    setError(null)

    try {
      const { data: factors, error: factorsError } = await supabase.auth.mfa.listFactors()
      if (factorsError) throw factorsError

      // Remove only abandoned, unverified TOTP enrollments. Verified factors
      // are never removed by this recovery path.
      for (const factor of factors.totp ?? []) {
        if (factor.status === 'unverified') {
          const { error: removeError } = await supabase.auth.mfa.unenroll({ factorId: factor.id })
          if (removeError) throw removeError
        }
      }

      const { data: enrolled, error: enrollError } = await supabase.auth.mfa.enroll({
        factorType: 'totp',
        friendlyName: `Avenize ${scope} administrator`,
      })
      if (enrollError) throw enrollError

      const { data: challenge, error: challengeError } =
        await supabase.auth.mfa.challenge({ factorId: enrolled.id })
      if (challengeError) {
        await supabase.auth.mfa.unenroll({ factorId: enrolled.id })
        throw challengeError
      }

      setFactorId(enrolled.id)
      setChallengeId(challenge.id)
      setQrCode(enrolled.totp.qr_code)
      setSecret(enrolled.totp.secret)
      setCode('')
      setState('enroll')
    } catch (cause) {
      console.warn('Platform administrator MFA enrollment failed:', cause)
      setError('A secure authenticator setup could not be started. Retry or contact the platform owner.')
      setState('error')
    } finally {
      setBusy(false)
    }
  }

  const verifyCode = async (event: FormEvent) => {
    event.preventDefault()
    if (busy || !factorId || !challengeId || code.length !== 6) return

    setBusy(true)
    setError(null)
    try {
      const { error: verifyError } = await supabase.auth.mfa.verify({
        factorId,
        challengeId,
        code,
      })
      if (verifyError) throw verifyError

      const { data: assurance, error: assuranceError } =
        await supabase.auth.mfa.getAuthenticatorAssuranceLevel()
      if (assuranceError) throw assuranceError
      if (assurance.currentLevel !== 'aal2') {
        throw new Error('The session did not reach the required assurance level.')
      }

      setQrCode(null)
      setSecret(null)
      setCode('')
      setState('ready')
    } catch (cause) {
      console.warn('Platform administrator MFA verification failed:', cause)
      setError('The verification code was not accepted. Check the code and try again.')
    } finally {
      setBusy(false)
    }
  }

  if (state === 'ready') return <>{children}</>

  return (
    <main className="min-h-screen flex items-center justify-center bg-[var(--av-bg,#f7f8fa)] px-4 py-10">
      <section className="w-full max-w-lg rounded-2xl border border-[var(--av-border,#e5e7eb)] bg-[var(--av-surface,#fff)] p-6 shadow-sm">
        <div className="mb-5 flex items-center gap-3">
          <div className="grid h-11 w-11 place-items-center rounded-xl bg-[var(--av-primary-soft,rgba(66,133,244,.1))] text-[var(--av-primary,#4285f4)]">
            <span aria-hidden="true" className="text-xl">◈</span>
          </div>
          <div>
            <p className="text-xs font-semibold uppercase tracking-wider text-[var(--av-text-muted,#64748b)]">Restricted control plane</p>
            <h1 className="text-lg font-semibold text-[var(--av-text,#111827)]">Verify administrator access</h1>
          </div>
        </div>

        <p className="mb-5 text-sm leading-6 text-[var(--av-text-muted,#64748b)]">
          {title} access requires a verified second factor. Supabase must confirm AAL2 before this dashboard or its privileged database operations can open.
        </p>

        {state === 'checking' && (
          <div className="flex items-center gap-3 py-5 text-sm text-[var(--av-text-muted,#64748b)]" role="status">
            <span className="h-5 w-5 animate-spin rounded-full border-2 border-[var(--av-border,#d1d5db)] border-t-[var(--av-primary,#4285f4)]" />
            Checking administrator identity and authentication level…
          </div>
        )}

        {state === 'denied' && (
          <div className="rounded-xl border border-red-200 bg-red-50 p-4 text-sm text-red-800" role="alert">
            This account is not on the active administrator allowlist.
            <div className="mt-4">
              <Link className="font-semibold underline" to="/app">Return to workspace</Link>
            </div>
          </div>
        )}

        {state === 'enroll-required' && (
          <div className="space-y-4">
            <div className="rounded-xl border border-amber-200 bg-amber-50 p-4 text-sm leading-6 text-amber-900">
              No verified Supabase authenticator factor is available for this administrator account. Set one up only from a trusted device. If you suspect the account or session is compromised, stop and secure the account before enrolling.
            </div>
            <button
              type="button"
              onClick={() => void startEnrollment()}
              disabled={busy}
              className="w-full rounded-lg bg-[var(--av-primary,#2563eb)] px-4 py-3 text-sm font-semibold text-white disabled:opacity-50"
            >
              {busy ? 'Starting secure setup…' : 'Set up authenticator'}
            </button>
          </div>
        )}

        {state === 'enroll' && (
          <div className="space-y-4">
            <div className="rounded-xl border border-[var(--av-border,#e5e7eb)] p-4">
              <p className="mb-3 text-sm font-medium text-[var(--av-text,#111827)]">1. Scan this QR code</p>
              {qrCode && <img src={qrCode} alt="Authenticator enrollment QR code" className="mx-auto h-48 w-48" />}
              <p className="mt-3 text-xs text-[var(--av-text-muted,#64748b)]">If scanning is unavailable, enter this secret in your authenticator app:</p>
              <code className="mt-2 block break-all rounded-lg bg-[var(--av-surface-muted,#f3f4f6)] p-3 text-center text-sm text-[var(--av-text,#111827)]">{secret}</code>
              <p className="mt-2 text-xs text-red-700">Keep this secret private. Do not send it to anyone or store it in a shared document. Verifying the factor can sign out other sessions on this account.</p>
            </div>
            <p className="text-sm font-medium text-[var(--av-text,#111827)]">2. Enter the six-digit code from your authenticator</p>
            <form onSubmit={verifyCode} className="space-y-3">
              <input
                aria-label="Authenticator code"
                autoComplete="one-time-code"
                autoFocus
                inputMode="numeric"
                maxLength={6}
                onChange={(event) => setCode(event.target.value.replace(/\D/g, '').slice(0, 6))}
                placeholder="000000"
                value={code}
                className="w-full rounded-lg border border-[var(--av-border,#d1d5db)] bg-white px-4 py-3 text-center text-2xl tracking-[0.4em] text-[var(--av-text,#111827)]"
              />
              <button type="submit" disabled={busy || code.length !== 6} className="w-full rounded-lg bg-[var(--av-primary,#2563eb)] px-4 py-3 text-sm font-semibold text-white disabled:opacity-50">
                {busy ? 'Verifying…' : 'Verify and secure dashboard'}
              </button>
            </form>
          </div>
        )}

        {state === 'challenge' && (
          <form onSubmit={verifyCode} className="space-y-4">
            <label htmlFor="platform-admin-mfa-code" className="block text-sm font-medium text-[var(--av-text,#111827)]">
              Enter the code from your verified authenticator
            </label>
            <input
              id="platform-admin-mfa-code"
              aria-label="Authenticator code"
              autoComplete="one-time-code"
              autoFocus
              inputMode="numeric"
              maxLength={6}
              onChange={(event) => setCode(event.target.value.replace(/\D/g, '').slice(0, 6))}
              placeholder="000000"
              value={code}
              className="w-full rounded-lg border border-[var(--av-border,#d1d5db)] bg-white px-4 py-3 text-center text-2xl tracking-[0.4em] text-[var(--av-text,#111827)]"
            />
            <button type="submit" disabled={busy || code.length !== 6} className="w-full rounded-lg bg-[var(--av-primary,#2563eb)] px-4 py-3 text-sm font-semibold text-white disabled:opacity-50">
              {busy ? 'Verifying…' : 'Verify administrator access'}
            </button>
          </form>
        )}

        {state === 'error' && (
          <div className="space-y-4">
            <div className="rounded-xl border border-red-200 bg-red-50 p-4 text-sm text-red-800" role="alert">
              {error || 'Administrator security verification failed.'}
            </div>
            <button type="button" onClick={() => setRetry((value) => value + 1)} className="w-full rounded-lg border border-[var(--av-border,#d1d5db)] px-4 py-3 text-sm font-semibold text-[var(--av-text,#111827)]">
              Retry security check
            </button>
          </div>
        )}

        {error && state !== 'error' && (
          <p role="alert" className="mt-3 rounded-lg bg-red-50 p-3 text-sm text-red-800">{error}</p>
        )}
      </section>
    </main>
  )
}
