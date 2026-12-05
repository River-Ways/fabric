// ============================================
// AUTH CALLBACK PAGE
// Handles OAuth, email confirmation, recovery and invite callbacks.
// ============================================
// OAuth uses Supabase Authorization Code + PKCE. The browser client has
// detectSessionInUrl disabled so this page owns the one-time code exchange.
// ============================================

import { useEffect, useRef, useState } from 'react'
import { useNavigate, useSearchParams } from 'react-router-dom'
import { supabase } from '../lib/supabase'
import { useAuth } from '../lib/AuthContext'
import { createBusinessAndOwner, queueWorkspaceWelcomeEmail } from '../lib/onboarding'
import { getUserMfa, mfaRequired, isMfaVerified } from '../lib/mfa'
import { trackLogin, trackSignUp } from '../lib/ga4'
import { consumePendingPostLoginDestination, isSafePostLoginDestination, resolvePostLoginDestination } from '../lib/loginRedirect'

type PreSignupContext = {
  industry?: string | null
  teamSize?: string | null
  firstWin?: string | null
  capturedAt?: string | null
}

function readPreSignupContext(): PreSignupContext | null {
  if (typeof window === 'undefined') return null
  try {
    const raw = window.localStorage.getItem('avenize_pre_signup')
    if (!raw) return null
    const parsed = JSON.parse(raw) as PreSignupContext
    return parsed && typeof parsed === 'object' ? parsed : null
  } catch {
    return null
  }
}

function readPendingInviteToken(): string | null {
  if (typeof window === 'undefined') return null
  for (const read of [
    () => window.localStorage.getItem('avenize_pending_invite'),
    () => window.sessionStorage.getItem('avenize_pending_invite'),
  ]) {
    try {
      const raw = read()
      if (!raw) continue
      const parsed = JSON.parse(raw) as { token?: unknown }
      if (typeof parsed?.token === 'string' && parsed.token.trim()) return parsed.token.trim()
    } catch {
      // Try the other browser storage area; the callback URL is the initial source.
    }
  }
  return null
}

function readCallbackInviteToken(params: URLSearchParams): string | null {
  const returnTo = params.get('returnTo')
  const inviteTokenFromReturn = returnTo?.match(/^\/join\/([a-f0-9]{64})$/i)?.[1]
  return params.get('token') || readPendingInviteToken() || inviteTokenFromReturn || null
}

function persistPendingInviteToken(token: string): void {
  if (typeof window === 'undefined' || !token.trim()) return
  const value = JSON.stringify({ token: token.trim() })
  try { window.localStorage.setItem('avenize_pending_invite', value) } catch { /* use session storage fallback */ }
  try { window.sessionStorage.setItem('avenize_pending_invite', value) } catch { /* callback URL remains available */ }
}

function clearPendingInviteToken(): void {
  if (typeof window === 'undefined') return
  clearPendingInviteToken()
  try { window.sessionStorage.removeItem('avenize_pending_invite') } catch { /* best effort */ }
}

async function hydratePreSignupContext(): Promise<void> {
  const context = readPreSignupContext()
  if (!context) return

  try {
    const { error } = await supabase.auth.updateUser({
      data: {
        industry: context.industry ?? null,
        team_size: context.teamSize ?? null,
        first_win: context.firstWin ?? null,
        pre_signup_captured_at: context.capturedAt ?? null,
      },
    })

    // Keep the local copy until onboarding completes. That gives Onboarding a
    // reliable fallback when AuthContext has not yet observed the updated user
    // metadata returned by updateUser().
    if (error) console.warn('Could not persist pre-signup context for OAuth user:', error)
  } catch (failure) {
    // Pre-signup enrichment is optional. A transient metadata-write failure
    // must not strand a user after successful authentication.
    console.warn('Could not persist pre-signup context for OAuth user:', failure)
  }
}

export default function AuthCallback() {
  const navigate = useNavigate()
  const { session, membership, refreshStaff } = useAuth()
  const [searchParams] = useSearchParams()
  const [error, setError] = useState<string | null>(null)
  const inviteAcceptedRef = useRef(false)
  const [message, setMessage] = useState<string>('')
  const [callbackReady, setCallbackReady] = useState(false)
  const [exchangedSession, setExchangedSession] = useState<typeof session>(null)
  const exchangeStartedRef = useRef(false)
  const routeStartedRef = useRef(false)

  useEffect(() => {
    if (exchangeStartedRef.current) return
    exchangeStartedRef.current = true

    const completeCallback = async () => {
      try {
      // Preserve the invitation token before removing one-time callback
      // parameters from the address bar. Session storage is the fallback
      // when persistent storage is disabled in the browser.
      const callbackInviteToken = searchParams.get('token')
        || searchParams.get('returnTo')?.match(/^\/join\/([a-f0-9]{64})$/i)?.[1]
      if (callbackInviteToken) persistPendingInviteToken(callbackInviteToken)
      const errorParam = searchParams.get('error')
      const errorDescription = searchParams.get('error_description')
      const code = searchParams.get('code')
      const tokenHash = searchParams.get('token_hash')
      const otpType = searchParams.get('type')
      const flowId = searchParams.get('sb_flow_id')

      if (errorParam) {
        setError(errorDescription || errorParam)
        return
      }

      if (tokenHash && (otpType === 'signup' || otpType === 'recovery')) {
        setMessage('Verifying your email securely…')
        const { data, error: verifyError } = await supabase.auth.verifyOtp({
          token_hash: tokenHash,
          type: otpType,
        })
        if (verifyError) {
          setError(verifyError.message || 'This confirmation link is expired or invalid. Request a new email and try again.')
          return
        }
        if (data.session) setExchangedSession(data.session)
        window.history.replaceState({}, document.title, `${window.location.origin}${window.location.pathname}`)
      } else if (code) {
        setMessage('Completing secure sign in…')
        const { data, error: exchangeError } = await supabase.auth.exchangeCodeForSession(
          code,
          flowId ? { flowId } : undefined,
        )
        if (exchangeError) {
          const detail = String(exchangeError.message || '')
          // PKCE verifiers are origin-scoped. Do not leave a one-time OAuth code
          // in the address bar after an exchange failure; a refresh cannot fix
          // a missing verifier and would only repeat the same failed exchange.
          window.history.replaceState({}, document.title, `${window.location.origin}${window.location.pathname}`)
          if (/code verifier|verifier.*storage|code challenge/i.test(detail)) {
            setError('This sign-in attempt expired or was interrupted before it could be verified. Start a fresh sign-in from this page. Your account has not been changed.')
          } else {
            setError(detail || 'We could not complete sign in. Please return to Avenize and try again.')
          }
          return
        }
        if (data.session) setExchangedSession(data.session)
        // Remove the one-time code immediately after a successful exchange.
        // This prevents accidental re-exchange on refresh/back navigation.
        const cleanUrl = `${window.location.origin}${window.location.pathname}`
        window.history.replaceState({}, document.title, cleanUrl)
      } else {
        const { data, error: sessionError } = await supabase.auth.getSession()
        if (sessionError) {
          setError(sessionError.message || 'We could not restore your sign-in session.')
          return
        }
        if (data.session) setExchangedSession(data.session)
      }

      setCallbackReady(true)
      } catch (callbackFailure) {
        console.error('Auth callback could not be completed:', callbackFailure)
        setError(callbackFailure instanceof Error
          ? callbackFailure.message
          : 'We could not complete sign in because the connection failed. Please start a fresh sign-in attempt.')
      }
    }

    void completeCallback()
  }, [searchParams])

  useEffect(() => {
    if (!callbackReady || routeStartedRef.current) return
    if (membership === 'loading') return
    routeStartedRef.current = true
    void routeAfterCallback(exchangedSession || session).catch((routeFailure) => {
      console.error('Auth callback routing failed:', routeFailure)
      setError(routeFailure instanceof Error
        ? routeFailure.message
        : 'Your account was verified, but we could not finish routing your session. Please try signing in again.')
    })
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [callbackReady, membership, exchangedSession])

  const routeAfterCallback = async (activeSession: typeof session) => {
    const type = searchParams.get('type')
    const hadCode = !!searchParams.get('code') || !!searchParams.get('token_hash') || !!exchangedSession

    if (type === 'recovery') {
      if (activeSession) navigate('/update-password', { replace: true })
      else setError('This password reset link has expired or was already used. Please request a new one.')
      return
    }

    // The callback's exchanged session can become available one render
    // before AuthContext finishes deriving membership from its auth event.
    // Only classify the callback as anonymous when there is no authenticated
    // session at all; otherwise this race can reject a valid confirmation.
    if (membership === 'anonymous' && !activeSession) {
      if (hadCode) setError('This confirmation link has expired or was already used. Please request a new confirmation email.')
      else navigate('/login', { replace: true })
      return
    }

    if (membership === 'error') {
      setError('We could not load your account. Check your connection and try again.')
      return
    }

    // Invitation tokens are opaque, untrusted browser input. The database
    // accept_invite RPC remains authoritative for expiry, one-time use,
    // invited-email matching, seat limits and the role granted.
    const returnTo = searchParams.get('returnTo')
    const pendingInviteToken = readCallbackInviteToken(searchParams)

    if (activeSession) {
      const mfa = await getUserMfa(activeSession)
      if (mfaRequired(mfa) && !isMfaVerified(activeSession.user.id)) {
        const invitationReturn = pendingInviteToken
          ? `&redirect=${encodeURIComponent(`/join/${pendingInviteToken}`)}`
          : ''
        navigate(`/login?mfa=1${invitationReturn}`, { replace: true })
        return
      }
    }

    // Consume the tab-scoped fallback only after MFA has passed. The URL
    // returnTo value is independently validated and also survives storage loss.
    const storedPendingRedirect = consumePendingPostLoginDestination()
    const pendingRedirect = isSafePostLoginDestination(returnTo)
      ? returnTo
      : storedPendingRedirect

    if (activeSession && pendingInviteToken) {
      const userMetadata = activeSession.user.user_metadata || {}
      const staffName = [userMetadata.full_name, userMetadata.name]
        .find((value): value is string => typeof value === 'string' && !!value.trim())
        ?.trim() || ''
      const { data: inviteResult, error: inviteError } = await supabase.rpc('accept_invite', {
        p_token: pendingInviteToken,
        p_staff_name: staffName || null,
      })

      if (inviteError) {
        if (/already a member/i.test(inviteError.message || '')) {
          inviteAcceptedRef.current = true
          const refreshedStaff = await refreshStaff()
          clearPendingInviteToken()
          if (!refreshedStaff?.business_id) {
            setError('You are already a member, but we could not refresh your workspace access. Sign in again to retry.')
            return
          }
          navigate('/app', { replace: true })
          return
        }
        setError(inviteError.message || 'Your email was confirmed, but this invitation could not be accepted. Contact the organization administrator.')
        return
      }

      if (!inviteResult || (Array.isArray(inviteResult) && inviteResult.length === 0)) {
        setError('Your email was confirmed, but the invitation response could not be verified. Contact the organization administrator before retrying.')
        return
      }

      const acceptedInvite = Array.isArray(inviteResult) ? inviteResult[0] : inviteResult
      inviteAcceptedRef.current = true
      if (typeof acceptedInvite?.p_business_id === 'string') {
        void queueWorkspaceWelcomeEmail({
          businessId: acceptedInvite.p_business_id,
          recipient: activeSession.user.email,
          name: staffName,
          businessName: 'your organization',
        })
      }
      clearPendingInviteToken()
      const refreshedStaff = await refreshStaff()
      if (!refreshedStaff?.business_id) {
        setError('Your invitation was accepted, but we could not refresh your workspace access. Sign in again to finish.')
        return
      }
      navigate('/app', { replace: true })
      return
    }

    const onboardingDestination = pendingRedirect && /^\/join\/[a-f0-9]{64}$/i.test(pendingRedirect)
      ? pendingRedirect
      : pendingRedirect
        ? `/onboarding?returnTo=${encodeURIComponent(pendingRedirect)}`
        : '/onboarding'

    if (membership === 'member' || membership === 'deactivated') {
      if (exchangedSession) {
        const provider = exchangedSession.user.user_metadata?.provider
        if (provider === 'google' || provider === 'github') trackLogin(provider)
      }
      navigate(resolvePostLoginDestination(pendingRedirect, membership), { replace: true })
      return
    }

    const user = activeSession?.user
    if (!user) {
      const loginDestination = pendingRedirect
        ? `/login?redirect=${encodeURIComponent(pendingRedirect)}`
        : '/login'
      navigate(loginDestination, { replace: true })
      return
    }

    const metadata = user.user_metadata || {}

    if (metadata?.provider === 'google' || metadata?.provider === 'github' || metadata?.avatar_url) {
      await hydratePreSignupContext()
      if (metadata.provider === 'google' || metadata.provider === 'github') {
        trackSignUp(metadata.provider)
        trackLogin(metadata.provider)
      }
      navigate(onboardingDestination, { replace: true })
      return
    }

    // Auth metadata is user-controlled input. Normalize its shape before
    // passing it into the business-creation contract; malformed or whitespace
    // values should continue through the onboarding form, not fail the callback.
    const businessName = typeof metadata.business_name === 'string'
      ? metadata.business_name.trim()
      : ''
    const industry = typeof metadata.industry === 'string'
      ? metadata.industry.trim() || null
      : null
    const fullName = [metadata.full_name, metadata.name]
      .find((value): value is string => typeof value === 'string' && !!value.trim())
      ?.trim() || ''

    if (businessName) {
      setMessage(`Setting up ${businessName}…`)
      const result = await createBusinessAndOwner({ businessName, industry, staffName: fullName })
      if (!result.ok) {
        if (result.reason === 'already_member') {
          const refreshedStaff = await refreshStaff()
          if (!refreshedStaff?.business_id) {
            setError('Your account is already connected to this workspace, but access could not be refreshed. Sign in again to retry.')
            return
          }
          navigate(resolvePostLoginDestination(pendingRedirect, 'member'), { replace: true })
          return
        }
        if (result.reason === 'unavailable') {
          navigate(onboardingDestination, { replace: true })
          return
        }
        setError(result.message || 'Your email was confirmed, but we could not finish setting up your business. Please try again.')
        return
      }
      void queueWorkspaceWelcomeEmail({
        businessId: result.businessId,
        recipient: user.email,
        name: fullName,
        businessName,
      })
      const refreshedStaff = await refreshStaff()
      if (!refreshedStaff?.business_id) {
        setError('Your business was created, but workspace access could not be refreshed. Sign in again to finish.')
        return
      }
      navigate(resolvePostLoginDestination(pendingRedirect, 'member'), { replace: true })
      return
    }

    navigate(onboardingDestination, { replace: true })
  }

  if (error) {
    return (
      <div className="min-h-screen flex items-center justify-center bg-[var(--av-bg,#F8F9FA)] px-4">
        <div className="w-full max-w-md bg-[var(--av-surface,#fff)] rounded-2xl border border-black/[0.06] p-8 text-center space-y-6">
          <div className="w-16 h-16 rounded-full bg-[var(--av-danger-soft)] flex items-center justify-center mx-auto"><svg className="w-8 h-8 text-[var(--av-danger)]" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path strokeLinecap="round" strokeLinejoin="round" strokeWidth={2} d="M6 18L18 6M6 6l12 12" /></svg></div>
          <div><h2 className="text-xl font-semibold text-[var(--av-text)]">Something went wrong</h2><p className="text-sm text-[var(--av-text-secondary)] mt-2">{error}</p></div>
          {readCallbackInviteToken(searchParams) && !inviteAcceptedRef.current && (
            <button
              onClick={() => {
                const token = readCallbackInviteToken(searchParams)
                if (token) navigate(`/join/${encodeURIComponent(token)}`, { replace: true })
              }}
              className="inline-block px-6 py-3 rounded-xl border border-[var(--av-border)] text-[var(--av-text)] font-medium"
            >
              Retry invitation
            </button>
          )}
          <button onClick={() => window.location.assign('/login')} className="inline-block px-6 py-3 rounded-xl avenize-gradient text-white font-medium">Back to Sign In</button>
        </div>
      </div>
    )
  }

  return (
    <div className="min-h-screen flex items-center justify-center bg-[var(--av-bg,#F8F9FA)]">
      <div className="text-center">
        <div className="w-10 h-10 border-2 border-[var(--av-primary)] border-t-transparent rounded-full animate-spin mx-auto mb-4" />
        <p className="text-sm text-[var(--av-text-secondary)]">{message || 'Securing your session…'}</p>
      </div>
    </div>
  )
}