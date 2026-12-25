import { useCallback, useEffect, useState, type FormEvent } from 'react'
import type { Session } from '@supabase/supabase-js'
import { Link, useNavigate } from 'react-router-dom'
import { AlertTriangle, CheckCircle2, Loader2, Mail, ShieldCheck } from 'lucide-react'
import { AvenizeMark } from '../components/AvenizeMark'
import { supabase } from '../lib/supabase'
import { getUserMfa, isMfaVerified, mfaRequired } from '../lib/mfa'

type DeletionRequest = {
  id: string
  status: string
  requested_at: string
  scope: {
    note?: string
    requires_ownership_transfer?: boolean
    business_count?: number
  } | null
  resolution_note?: string | null
}

export default function PublicDeleteAccount() {
  const navigate = useNavigate()
  const [session, setSession] = useState<Session | null>(null)
  const [email, setEmail] = useState('')
  const [loading, setLoading] = useState(true)
  const [sending, setSending] = useState(false)
  const [submitting, setSubmitting] = useState(false)
  const [cancelling, setCancelling] = useState(false)
  const [confirmText, setConfirmText] = useState('')
  const [request, setRequest] = useState<DeletionRequest | null>(null)
  const [message, setMessage] = useState('')
  const [error, setError] = useState('')

  useEffect(() => {
    let active = true
    void supabase.auth.getSession().then(({ data, error: sessionError }) => {
      if (!active) return
      if (sessionError) setError('We could not check your sign-in session. Please refresh and try again.')
      setSession(data.session)
      setEmail(data.session?.user.email ?? '')
      setLoading(false)
    })

    const { data: { subscription } } = supabase.auth.onAuthStateChange((_event, nextSession) => {
      setSession(nextSession)
      if (nextSession?.user.email) setEmail(nextSession.user.email)
      if (!nextSession) setRequest(null)
    })

    return () => {
      active = false
      subscription.unsubscribe()
    }
  }, [])

  const loadRequest = useCallback(async (userId: string) => {
    const { data, error: requestError } = await supabase
      .from('account_deletion_requests')
      .select('id,status,requested_at,scope,resolution_note')
      .eq('user_id', userId)
      .order('requested_at', { ascending: false })
      .limit(1)
      .maybeSingle()

    if (requestError) {
      setError('We could not load your deletion request status. Please refresh and try again.')
      return
    }
    setRequest((data as DeletionRequest | null) ?? null)
  }, [])

  useEffect(() => {
    if (!session?.user.id) return
    let active = true
    void (async () => {
      const mfa = await getUserMfa(session)
      if (mfaRequired(mfa) && !isMfaVerified(session.user.id)) {
        navigate(`/login?mfa=1&redirect=${encodeURIComponent('/delete-account')}`, { replace: true })
        return
      }
      if (!active) return
      await loadRequest(session.user.id)
    })()
    return () => { active = false }
  }, [session?.user.id, session, navigate, loadRequest])

  const handleSendLink = async (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault()
    const normalizedEmail = email.trim().toLowerCase()
    if (!normalizedEmail || sending) return

    setSending(true)
    setError('')
    setMessage('')
    const { error: sendError } = await supabase.auth.signInWithOtp({
      email: normalizedEmail,
      options: {
        shouldCreateUser: false,
        emailRedirectTo: `${window.location.origin}/auth/callback?flow=delete-account`,
      },
    })
    if (sendError) console.warn('Deletion verification link could not be sent:', sendError.message)
    // Keep the response identical for existing and unknown addresses.
    setMessage('If an account exists for that email, a secure verification link has been sent. No new account is created by this process.')
    setSending(false)
  }

  const handleSubmitRequest = async () => {
    if (!session || confirmText !== 'DELETE' || submitting) return
    setSubmitting(true)
    setError('')
    setMessage('')

    const { data, error: requestError } = await supabase.rpc('request_account_deletion', {
      p_reason: 'Self-service account deletion request',
    })

    if (requestError) {
      setError('We could not record your deletion request. Please try again.')
      setSubmitting(false)
      return
    }

    const result = data as {
      request_id?: string
      status?: string
      requested_at?: string
      scope?: DeletionRequest['scope']
      message?: string
    }
    if (result.request_id && result.status) {
      setRequest({
        id: result.request_id,
        status: result.status,
        requested_at: result.requested_at ?? new Date().toISOString(),
        scope: result.scope ?? null,
        resolution_note: null,
      })
    } else {
      await loadRequest(session.user.id)
    }
    setConfirmText('')
    setMessage(result.message || 'Your request is recorded for privacy review. No data has been erased.')
    setSubmitting(false)
  }

  const handleCancelRequest = async () => {
    if (!session || cancelling) return
    setCancelling(true)
    setError('')
    const { data, error: cancelError } = await supabase.rpc('cancel_account_deletion')
    if (cancelError || !(data as { ok?: boolean } | null)?.ok) {
      setError('We could not withdraw the request. It may already be under final review.')
    } else {
      await loadRequest(session.user.id)
      setMessage('Your deletion request has been withdrawn. No data has been erased.')
    }
    setCancelling(false)
  }

  const handleSignOut = async () => {
    await supabase.auth.signOut()
    setSession(null)
    setRequest(null)
    setMessage('You have been signed out.')
  }

  const requestIsOpen = request?.status === 'requested' || request?.status === 'in_review'

  return (
    <main className="min-h-screen bg-[var(--av-page,#F5F1E6)] px-4 py-12 text-[var(--av-text,#101614)]">
      <div className="mx-auto w-full max-w-xl">
        <header className="mb-10 flex items-center justify-between gap-4">
          <Link to="/" aria-label="avenize home"><AvenizeMark size={34} aria-label="avenize" /></Link>
          <Link to="/privacy" className="text-sm text-[var(--av-secondary,#55615C)] underline underline-offset-4">Privacy policy</Link>
        </header>

        <section className="rounded-3xl border border-black/10 bg-white p-6 shadow-sm sm:p-8">
          <div className="mb-5 flex h-12 w-12 items-center justify-center rounded-2xl bg-[var(--av-danger-soft,#FCE8E8)] text-[var(--av-danger,#A12626)]">
            <ShieldCheck size={23} />
          </div>
          <h1 className="text-2xl font-semibold tracking-tight">Account deletion</h1>
          <p className="mt-3 text-sm leading-6 text-[var(--av-secondary,#55615C)]">
            Request deletion of your personal Avenize account data. We verify that you control the account email before recording a request.
          </p>

          <div className="mt-5 rounded-xl border border-black/10 bg-[var(--av-surface,#F5F1E6)] p-4 text-sm leading-6">
            <div className="flex items-start gap-2 font-medium"><AlertTriangle size={17} className="mt-0.5 shrink-0" /> Important</div>
            <p className="mt-2 text-[var(--av-secondary,#55615C)]">
              Submitting a request does not immediately erase data. An authorized privacy review checks account ownership, business ownership transfers, lawful retention and legal holds. Organization-owned financial and audit records may need to be retained.
            </p>
          </div>

          {error && <p role="alert" className="mt-5 rounded-lg bg-[var(--av-danger-soft,#FCE8E8)] p-3 text-sm text-[var(--av-danger,#A12626)]">{error}</p>}
          {message && <p role="status" className="mt-5 rounded-lg bg-[var(--av-success-soft,#E7F4EC)] p-3 text-sm text-[var(--av-text,#101614)]">{message}</p>}

          {loading ? (
            <div className="mt-8 flex items-center gap-2 text-sm text-[var(--av-secondary,#55615C)]"><Loader2 className="animate-spin" size={17} /> Checking your session…</div>
          ) : !session ? (
            <form onSubmit={handleSendLink} className="mt-7 space-y-4">
              <label className="block text-sm font-medium" htmlFor="deletion-email">Account email</label>
              <input
                id="deletion-email"
                type="email"
                autoComplete="email"
                required
                value={email}
                onChange={event => setEmail(event.target.value)}
                placeholder="you@example.com"
                className="w-full rounded-xl border border-black/15 bg-white px-4 py-3 text-sm outline-none focus:border-[var(--av-primary)]"
              />
              <button type="submit" disabled={sending} className="flex w-full items-center justify-center gap-2 rounded-xl bg-[var(--av-primary,#12372A)] px-4 py-3 text-sm font-semibold text-[var(--av-on-primary,#F5F1E6)] disabled:opacity-50">
                {sending ? <Loader2 size={17} className="animate-spin" /> : <Mail size={17} />}
                {sending ? 'Sending secure link…' : 'Send secure verification link'}
              </button>
              <p className="text-xs leading-5 text-[var(--av-secondary,#55615C)]">
                For privacy, the confirmation message is the same whether or not an account exists for the email address.
              </p>
            </form>
          ) : (
            <div className="mt-7 space-y-5">
              <div className="flex items-center justify-between gap-3 rounded-xl border border-black/10 p-3">
                <div className="min-w-0">
                  <p className="text-xs text-[var(--av-secondary,#55615C)]">Verified account</p>
                  <p className="truncate text-sm font-medium">{session.user.email}</p>
                </div>
                <button type="button" onClick={() => void handleSignOut()} className="text-xs font-medium underline underline-offset-4">Sign out</button>
              </div>

              {requestIsOpen ? (
                <div className="rounded-xl border border-[var(--av-success,#0F7A55)]/30 bg-[var(--av-success-soft,#E7F4EC)] p-4">
                  <div className="flex items-center gap-2 text-sm font-semibold"><CheckCircle2 size={17} /> Request recorded</div>
                  <p className="mt-2 text-sm">Status: <strong>{request?.status}</strong></p>
                  {request?.requested_at && <p className="mt-1 text-xs text-[var(--av-secondary,#55615C)]">Submitted {new Date(request.requested_at).toLocaleString()}</p>}
                  {request?.scope?.note && <p className="mt-3 text-sm leading-6">{request.scope.note}</p>}
                  <button type="button" onClick={() => void handleCancelRequest()} disabled={cancelling} className="mt-4 rounded-lg border border-[var(--av-danger,#A12626)]/40 px-3 py-2 text-sm font-medium text-[var(--av-danger,#A12626)] disabled:opacity-50">
                    {cancelling ? 'Withdrawing…' : 'Withdraw deletion request'}
                  </button>
                </div>
              ) : request?.status === 'completed' ? (
                <div className="rounded-xl border border-black/10 p-4 text-sm">
                  {request.resolution_note || 'Your latest deletion request is marked completed.'}
                </div>
              ) : (
                <div className="space-y-4">
                  {request?.status && <p className="text-sm text-[var(--av-secondary,#55615C)]">Previous request status: <strong>{request.status}</strong>. {request.resolution_note} You can submit a new request if needed.</p>}
                  <label className="block text-sm font-medium" htmlFor="deletion-confirm">Type DELETE to confirm your request</label>
                  <input
                    id="deletion-confirm"
                    value={confirmText}
                    onChange={event => setConfirmText(event.target.value)}
                    placeholder="DELETE"
                    className="w-full rounded-xl border border-black/15 bg-white px-4 py-3 text-sm outline-none focus:border-[var(--av-primary)]"
                  />
                  <button type="button" onClick={() => void handleSubmitRequest()} disabled={confirmText !== 'DELETE' || submitting} className="flex w-full items-center justify-center gap-2 rounded-xl bg-[var(--av-danger,#A12626)] px-4 py-3 text-sm font-semibold text-white disabled:opacity-50">
                    {submitting ? <Loader2 size={17} className="animate-spin" /> : <ShieldCheck size={17} />}
                    {submitting ? 'Recording request…' : 'Submit deletion request'}
                  </button>
                </div>
              )}
            </div>
          )}
        </section>

        <p className="mt-6 text-center text-xs leading-5 text-[var(--av-secondary,#55615C)]">
          Need help? Visit <Link to="/contact" className="underline underline-offset-4">Avenize contact</Link>. This page records a request; it does not claim that data has already been erased.
        </p>
      </div>
    </main>
  )
}
