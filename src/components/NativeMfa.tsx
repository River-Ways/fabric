import { useCallback, useEffect, useState, type FormEvent } from 'react'
import { supabase } from '../lib/supabase'

type Props = { onVerified?: () => void }

export function MfaChallengeForm({ onVerified }: Props) {
  const [factorId, setFactorId] = useState('')
  const [challengeId, setChallengeId] = useState('')
  const [factorType, setFactorType] = useState<'totp' | 'phone'>('totp')
  const [code, setCode] = useState('')
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState('')
  const [starting, setStarting] = useState(true)

  const startChallenge = useCallback(async () => {
    setStarting(true)
    setError('')
    setChallengeId('')
    try {
      const { data, error: factorsError } = await supabase.auth.mfa.listFactors()
      if (factorsError) throw factorsError
      const factor = [...data.totp, ...data.phone].find(item => item.status === 'verified')
      if (!factor) throw new Error('No verified authenticator is available. Contact your workspace administrator.')
      const { data: challenge, error: challengeError } = await supabase.auth.mfa.challenge({ factorId: factor.id })
      if (challengeError) throw challengeError
      setFactorId(factor.id)
      setFactorType(factor.factor_type)
      setChallengeId(challenge.id)
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Could not start the security challenge.')
    } finally {
      setStarting(false)
    }
  }, [])

  useEffect(() => { void startChallenge() }, [startChallenge])

  const verify = async (event: FormEvent) => {
    event.preventDefault()
    if (!factorId || !challengeId || code.trim().length < 6) return
    setBusy(true)
    setError('')
    try {
      const { error: verifyError } = await supabase.auth.mfa.verify({
        factorId,
        challengeId,
        code: code.trim(),
      })
      if (verifyError) throw verifyError
      setCode('')
      onVerified?.()
    } catch (err) {
      setError(err instanceof Error ? err.message : 'The verification code was not accepted.')
    } finally {
      setBusy(false)
    }
  }

  return (
    <div className="mx-auto w-full max-w-md rounded-2xl border border-[var(--av-border)] bg-[var(--av-surface-elevated)] p-6 shadow-sm">
      <div className="mb-4">
        <h2 className="text-lg font-semibold text-[var(--av-text)]">Verify it’s you</h2>
        <p className="mt-1 text-sm text-[var(--av-text-muted)]">
          {factorType === 'phone' ? 'Enter the code sent to your registered phone.' : 'Enter the current code from your authenticator app.'}
        </p>
      </div>
      {error && <p role="alert" className="mb-3 rounded-lg bg-[var(--av-danger-soft)] px-3 py-2 text-sm text-[var(--av-danger)]">{error}</p>}
      <form onSubmit={verify} className="space-y-3">
        <label className="block text-sm font-medium" htmlFor="avenize-mfa-code">Verification code</label>
        <input
          id="avenize-mfa-code"
          autoComplete="one-time-code"
          inputMode="numeric"
          maxLength={8}
          value={code}
          onChange={event => setCode(event.target.value.replace(/\s/g, '').slice(0, 8))}
          className="w-full rounded-lg border border-[var(--av-border)] bg-[var(--av-surface)] px-4 py-3 text-center text-xl tracking-[0.3em]"
          placeholder="000000"
          disabled={starting || busy || !challengeId}
        />
        <button type="submit" disabled={starting || busy || !challengeId || code.trim().length < 6} className="w-full rounded-lg bg-[var(--av-primary)] px-4 py-3 text-sm font-medium text-white disabled:opacity-50">
          {starting ? 'Preparing challenge…' : busy ? 'Verifying…' : 'Verify and continue'}
        </button>
      </form>
      <button type="button" onClick={() => void startChallenge()} disabled={starting || busy} className="mt-3 w-full text-sm text-[var(--av-primary)] disabled:opacity-50">
        Send a new code
      </button>
    </div>
  )
}

type MfaFactor = {
  id: string
  friendly_name: string | null
  factor_type: 'totp' | 'phone'
  status: string
}

export function NativeMfaSettings() {
  const [factors, setFactors] = useState<MfaFactor[]>([])
  const [pending, setPending] = useState<{ id: string; qrCode: string; secret: string } | null>(null)
  const [code, setCode] = useState('')
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState('')
  const [notice, setNotice] = useState('')

  const loadFactors = useCallback(async () => {
    const { data, error: listError } = await supabase.auth.mfa.listFactors()
    if (listError) throw listError
    setFactors([...data.totp, ...data.phone] as MfaFactor[])
  }, [])

  useEffect(() => {
    void loadFactors().catch(err => setError(err instanceof Error ? err.message : 'Could not load authenticator settings.'))
  }, [loadFactors])

  const beginEnrollment = async () => {
    setBusy(true)
    setError('')
    setNotice('')
    try {
      const { data, error: enrollError } = await supabase.auth.mfa.enroll({
        factorType: 'totp',
        friendlyName: 'Avenize authenticator',
      })
      if (enrollError) throw enrollError
      setPending({ id: data.id, qrCode: data.totp.qr_code, secret: data.totp.secret })
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Could not start authenticator setup.')
    } finally {
      setBusy(false)
    }
  }

  const verifyEnrollment = async (event: FormEvent) => {
    event.preventDefault()
    if (!pending || code.trim().length !== 6) return
    setBusy(true)
    setError('')
    try {
      const { data: challenge, error: challengeError } = await supabase.auth.mfa.challenge({ factorId: pending.id })
      if (challengeError) throw challengeError
      const { error: verifyError } = await supabase.auth.mfa.verify({
        factorId: pending.id,
        challengeId: challenge.id,
        code: code.trim(),
      })
      if (verifyError) throw verifyError
      setPending(null)
      setCode('')
      setNotice('Authenticator enabled. This session now has second-factor assurance.')
      await loadFactors()
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Could not verify this authenticator.')
    } finally {
      setBusy(false)
    }
  }

  const cancelEnrollment = async () => {
    if (!pending) return
    setBusy(true)
    try {
      const { error: unenrollError } = await supabase.auth.mfa.unenroll({ factorId: pending.id })
      if (unenrollError) throw unenrollError
      setPending(null)
      setCode('')
      await loadFactors()
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Could not cancel authenticator setup.')
    } finally {
      setBusy(false)
    }
  }

  const removeFactor = async (factorId: string) => {
    if (!window.confirm('Remove this authenticator? You may need to sign in again with another factor.')) return
    setBusy(true)
    setError('')
    setNotice('')
    try {
      const { error: unenrollError } = await supabase.auth.mfa.unenroll({ factorId })
      if (unenrollError) throw unenrollError
      setNotice('Authenticator removed.')
      await loadFactors()
      await supabase.auth.refreshSession()
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Could not remove this authenticator.')
    } finally {
      setBusy(false)
    }
  }

  const verified = factors.filter(factor => factor.status === 'verified')
  return (
    <section className="rounded-2xl border border-[var(--av-border)] bg-[var(--av-surface-elevated)] p-6">
      <div className="mb-4 flex items-start justify-between gap-3">
        <div>
          <h2 className="text-lg font-medium text-[var(--av-text)]">Multi-factor authentication</h2>
          <p className="mt-1 text-sm text-[var(--av-text-muted)]">Use Supabase Auth’s verified authenticator factors. Verification is enforced in the signed session, not by browser-only checks.</p>
        </div>
        <span className="rounded-full bg-[var(--av-success-soft)] px-2.5 py-1 text-xs font-medium text-[var(--av-success)]">{verified.length ? 'Protected' : 'Not enabled'}</span>
      </div>

      {error && <p role="alert" className="mb-3 rounded-lg bg-[var(--av-danger-soft)] px-3 py-2 text-sm text-[var(--av-danger)]">{error}</p>}
      {notice && <p role="status" className="mb-3 rounded-lg bg-[var(--av-success-soft)] px-3 py-2 text-sm text-[var(--av-success)]">{notice}</p>}

      {verified.length > 0 ? (
        <div className="mb-4 space-y-2">
          {verified.map(factor => (
            <div key={factor.id} className="flex items-center justify-between gap-3 rounded-xl bg-[var(--av-surface)] p-3">
              <div>
                <p className="text-sm font-medium">{factor.friendly_name || 'Authenticator'}</p>
                <p className="text-xs text-[var(--av-text-muted)]">Verified {factor.factor_type} factor</p>
              </div>
              <button type="button" disabled={busy} onClick={() => void removeFactor(factor.id)} className="text-sm text-[var(--av-danger)] disabled:opacity-50">Remove</button>
            </div>
          ))}
        </div>
      ) : (
        <p className="mb-4 text-sm text-[var(--av-text-muted)]">No authenticator is enrolled. Owners and administrators should enable this protection first.</p>
      )}

      {pending ? (
        <form onSubmit={verifyEnrollment} className="space-y-3">
          <p className="text-sm font-medium">Scan this QR code with your authenticator app</p>
          <img src={pending.qrCode} alt="Authenticator enrollment QR code" className="mx-auto h-48 w-48 rounded-lg bg-white p-2" />
          <details className="rounded-lg bg-[var(--av-surface)] p-3">
            <summary className="cursor-pointer text-sm">Can’t scan? Show setup key</summary>
            <code className="mt-2 block break-all text-xs">{pending.secret}</code>
          </details>
          <label htmlFor="avenize-mfa-enroll-code" className="block text-sm font-medium">Enter the 6-digit code</label>
          <input id="avenize-mfa-enroll-code" autoComplete="one-time-code" inputMode="numeric" maxLength={6} value={code} onChange={event => setCode(event.target.value.replace(/\D/g, '').slice(0, 6))} className="w-full rounded-lg border border-[var(--av-border)] bg-[var(--av-surface)] px-4 py-3 text-center text-xl tracking-[0.3em]" placeholder="000000" />
          <div className="flex gap-2">
            <button type="submit" disabled={busy || code.length !== 6} className="flex-1 rounded-lg bg-[var(--av-primary)] px-4 py-3 text-sm font-medium text-white disabled:opacity-50">{busy ? 'Verifying…' : 'Verify and enable'}</button>
            <button type="button" disabled={busy} onClick={() => void cancelEnrollment()} className="rounded-lg border border-[var(--av-border)] px-4 py-3 text-sm">Cancel</button>
          </div>
        </form>
      ) : (
        <button type="button" disabled={busy} onClick={() => void beginEnrollment()} className="rounded-lg bg-[var(--av-primary)] px-4 py-3 text-sm font-medium text-white disabled:opacity-50">
          {busy ? 'Working…' : verified.length ? 'Add another authenticator' : 'Set up authenticator'}
        </button>
      )}
      <p className="mt-3 text-xs text-[var(--av-text-muted)]">For recovery, enrol a second authenticator on a separate device. Supabase Auth manages the factor secrets and verification.</p>
    </section>
  )
}
