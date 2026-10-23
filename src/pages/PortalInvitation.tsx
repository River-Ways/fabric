// Public, token-gated customer invitation acceptance at /portal/invite/:token.
// A GET never consumes a token: email link previews/security scanners must not
// accept invitations automatically. Acceptance is an explicit user action.
//
// The existing anonymous RPC only marks the invitation accepted. It does NOT
// create a portal session; do not imply portal authentication is established.
import { useEffect, useRef, useState } from 'react'
import { Link, useParams } from 'react-router-dom'
import { CheckCircle2, ShieldCheck, AlertCircle, Mail } from 'lucide-react'
import { supabase } from '../lib/supabase'

type AcceptanceState = 'idle' | 'processing' | 'accepted' | 'unavailable'
const VALID_TOKEN = /^[a-f0-9]{64}$/i
const UUID = /^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$/i

export default function PortalInvitation() {
  const { token } = useParams<{ token: string }>()
  const [state, setState] = useState<AcceptanceState>('idle')
  const requestVersion = useRef(0)
  const validLink = Boolean(token && VALID_TOKEN.test(token))

  useEffect(() => {
    requestVersion.current += 1
    setState('idle')
  }, [token])

  const accept = async () => {
    if (!token || !VALID_TOKEN.test(token) || state !== 'idle') return

    const version = requestVersion.current
    setState('processing')
    try {
      const { data, error } = await supabase.rpc('accept_portal_invitation', {
        p_token: token,
      })
      if (version !== requestVersion.current) return
      if (error || typeof data !== 'string' || !UUID.test(data)) {
        setState('unavailable')
        return
      }
      setState('accepted')
    } catch {
      if (version === requestVersion.current) setState('unavailable')
    }
  }

  return (
    <main className="flex min-h-screen items-center justify-center bg-[var(--av-surface-2)] px-4 py-12">
      <div className="w-full max-w-md rounded-2xl border border-[var(--av-border)] bg-[var(--av-surface)] p-6 shadow-sm sm:p-8">
        <div className="mb-5 flex h-12 w-12 items-center justify-center rounded-xl bg-[var(--av-surface-2)]">
          {state === 'accepted' ? (
            <CheckCircle2 className="h-6 w-6 text-[var(--av-success)]" aria-hidden="true" />
          ) : !validLink || state === 'unavailable' ? (
            <AlertCircle className="h-6 w-6 text-[var(--av-danger)]" aria-hidden="true" />
          ) : (
            <Mail className="h-6 w-6 text-[var(--av-text)]" aria-hidden="true" />
          )}
        </div>
        <p className="mb-2 text-xs font-semibold uppercase tracking-wide text-[var(--av-text-muted)]">
          Avenize client portal
        </p>
        {!validLink || state === 'unavailable' ? (
          <div role="status">
            <h1 className="text-2xl font-semibold text-[var(--av-text)]">Invitation unavailable</h1>
            <p className="mt-3 text-sm leading-6 text-[var(--av-text-muted)]">
              This invitation is invalid, expired, revoked or has already been used.
              Ask the business that invited you for a fresh link.
            </p>
          </div>
        ) : state === 'accepted' ? (
          <div role="status">
            <h1 className="text-2xl font-semibold text-[var(--av-text)]">Invitation accepted</h1>
            <p className="mt-3 text-sm leading-6 text-[var(--av-text-muted)]">
              Your acceptance has been recorded. The inviting business can provide
              the next steps for accessing its client portal.
            </p>
          </div>
        ) : (
          <>
            <h1 className="text-2xl font-semibold text-[var(--av-text)]">
              You have a portal invitation
            </h1>
            <p className="mt-3 text-sm leading-6 text-[var(--av-text-muted)]">
              Accept this invitation only if you expected to hear from the business
              that sent it. Accepting records your response; it does not sign you
              into a portal account.
            </p>
            <button
              type="button"
              onClick={accept}
              disabled={state === 'processing'}
              aria-busy={state === 'processing'}
              className="mt-6 w-full rounded-xl bg-[var(--av-text)] px-5 py-3 text-sm font-semibold text-[var(--av-surface)] transition-opacity hover:opacity-90 disabled:cursor-wait disabled:opacity-60"
            >
              {state === 'processing' ? 'Accepting invitation…' : 'Accept invitation'}
            </button>
          </>
        )}
        <div className="mt-6 border-t border-[var(--av-border)] pt-5">
          <p className="flex items-start gap-2 text-xs leading-5 text-[var(--av-text-muted)]">
            <ShieldCheck className="mt-0.5 h-4 w-4 shrink-0" aria-hidden="true" />
            Keep your invitation link private. Anyone holding an unused invitation
            token could attempt to accept it.
          </p>
          <Link to="/" className="mt-4 inline-block text-sm font-medium text-[var(--av-text)] underline underline-offset-4">
            Return to Avenize
          </Link>
        </div>
      </div>
    </main>
  )
}
