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
import { acceptConfirmedInvite } from '../lib/inviteAcceptance'
import { useAuth } from '../lib/AuthContext'
import { createBusinessAndOwner } from '../lib/onboarding'
import { getUserMfa, mfaRequired, isMfaVerified } from '../lib/mfa'
import { trackLogin, trackSignUp } from '../lib/ga4'
import { consumePendingPostLoginDestination, isValidInviteToken, resolvePostLoginDestination } from '../lib/loginRedirect'

type PreSignupContext = {
  industry?: string | null
  teamSize?: string | null
  firstWin?: string | null
  capturedAt?: string | null
}

function readPreSignupContext(): PreSignupContext | null {
  if (typeof window === 'undefined') return null
  try {
    const raw = window.sessionStorage.getItem('avenize_pre_signup')
    if (!raw) return null
    const parsed = JSON.parse(raw) as PreSignupContext
    return parsed && typeof parsed === 'object' ? parsed : null
  } catch {
    return null
  }
}

async function hydratePreSignupContext(): Promise<void> {
  const context = readPreSignupContext()
  if (!context) return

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
}

export default function AuthCallback() {
  const navigate = useNavigate()
  const { session, membership, refreshStaff } = useAuth()
  const [searchParams] = useSearchParams()
  const [error, setError] = useState<string | null>(null)
  const [message, setMessage] = useState<string>('')
  const [callbackReady, setCallbackReady] = useState(false)
  const [exchangedSession, setExchangedSession] = useState<typeof session>(null)
  const exchangeStartedRef = useRef(false)
  const routeStartedRef = useRef(false)
  // Capture the opaque invite token before URL cleanup or an MFA detour.
  const inviteTokenRef = useRef(searchParams.get('token'))

  useEffect(() => {
    if (exchangeStartedRef.current) return
    exchangeStartedRef.current = true

    const completeCallback = async () => {
      const errorParam = searchParams.get('error')
      const errorDescription = searchParams.get('error_description')
      const code = searchParams.get('code')
      const flowId = searchParams.get('sb_flow_id')

      if (errorParam) {
        setError(errorDescription || errorParam)
        return
      }

      if (code) {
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
    }

    void completeCallback()
  }, [searchParams])

  useEffect(() => {
    if (!callbackReady || routeStartedRef.current) return
    if (membership === 'loading') return
    routeStartedRef.current = true
    void routeAfterCallback(exchangedSession || session)
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [callbackReady, membership, exchangedSession])

  const routeAfterCallback = async (activeSession: typeof session) => {
    const type = searchParams.get('type')
    const hadCode = !!searchParams.get('code') || !!exchangedSession
    const inviteToken = inviteTokenRef.current
    if (inviteToken) window.history.replaceState({}, document.title, `${window.location.origin}${window.location.pathname}`)

    if (type === 'recovery') {
      if (activeSession) navigate('/update-password', { replace: true })
      else setError('This password reset link has expired or was already used. Please request a new one.')
      return
    }

    if (inviteToken && !isValidInviteToken(inviteToken)) {
      setError('This invitation link is invalid. Please ask your organization to send a new invitation.')
      return
    }

    if (activeSession) {
      try {
        const mfa = await getUserMfa(activeSession)
        if (mfaRequired(mfa) && !isMfaVerified(activeSession.user.id)) {
          const mfaDestination = isValidInviteToken(inviteToken)
            ? `/login?mfa=1&inviteToken=${encodeURIComponent(inviteToken)}`
            : '/login?mfa=1'
          navigate(mfaDestination, { replace: true })
          return
        }
      } catch (mfaError) {
        console.error('MFA status check failed during auth callback:', mfaError)
        setError('We could not verify your account security status. Please refresh and try again.')
        return
      }
    }

    // Accept an email-confirmed invitation only after the auth code exchange
    // and MFA gate. The token is carried in the URL, never browser storage.
    if (inviteToken) {
      if (!activeSession) {
        setError('This invitation confirmation has expired. Ask the business owner to send a new invitation.')
        return
      }
      const { error: inviteError } = await acceptConfirmedInvite(supabase, inviteToken, activeSession.user)
      if (inviteError) {
        setError(inviteError.message || 'We could not accept this invitation. Please ask the business owner to send a new link.')
        return
      }
      inviteTokenRef.current = null
      try { window.sessionStorage.removeItem('avenize_pending_invite') } catch { /* best effort */ }
      const { data: identityData, error: identityError } = await supabase.rpc('resolve_current_user_context')
      const identity = Array.isArray(identityData) ? identityData[0] : identityData
      if (identityError || !identity?.staff_id || !identity?.business_id) {
        setError('Your invitation was accepted, but we could not verify your workspace membership. Please contact support before trying again.')
        return
      }
      // Reload from the persisted Supabase session so AuthContext starts with
      // the newly-created membership, even if its pre-callback state was stale.
      window.location.replace('/app')
      return
    }

    if (membership === 'anonymous' && !activeSession) {
      if (hadCode) setError('This confirmation link has expired or was already used. Please request a new confirmation email.')
      else navigate('/login', { replace: true })
      return
    }

    if (membership === 'error') {
      setError('We could not load your account. Check your connection and try again.')
      return
    }

    // Consume only after the MFA gate so the selected destination survives a
    // required second factor and is then removed from tab storage exactly once.
    const pendingRedirect = consumePendingPostLoginDestination()
    const onboardingDestination = pendingRedirect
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

    const businessName = metadata.business_name
    const industry = metadata.industry ?? null
    const fullName = metadata.full_name || metadata.name || ''

    if (businessName) {
      setMessage(`Setting up ${businessName}…`)
      const result = await createBusinessAndOwner({ businessName, industry, staffName: fullName })
      if (!result.ok) {
        if (result.reason === 'already_member') {
          await refreshStaff()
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
      await refreshStaff()
      navigate(resolvePostLoginDestination(pendingRedirect, 'member'), { replace: true })
      return
    }

    navigate(onboardingDestination, { replace: true })
  }

  if (error) {
    return (
      <div className="min-h-screen flex items-center justify-center bg-[var(--av-color-parchment)] px-4">
        <div className="w-full max-w-md bg-[var(--av-color-aged-paper)] rounded-2xl border border-[var(--av-border)] p-8 text-center space-y-6">
          <div className="w-16 h-16 rounded-full bg-[var(--av-danger-soft)] flex items-center justify-center mx-auto"><svg className="w-8 h-8 text-[var(--av-danger)]" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path strokeLinecap="round" strokeLinejoin="round" strokeWidth={2} d="M6 18L18 6M6 6l12 12" /></svg></div>
          <div><h2 className="text-xl font-semibold text-[var(--av-text)]">Something went wrong</h2><p className="text-sm text-[var(--av-text-secondary)] mt-2">{error}</p></div>
          <button onClick={() => window.location.assign('/login')} className="inline-block px-6 py-3 rounded-xl bg-[var(--av-color-forest)] text-[var(--av-color-parchment)] font-medium">Back to Sign In</button>
        </div>
      </div>
    )
  }

  return (
    <div className="min-h-screen flex items-center justify-center bg-[var(--av-color-parchment)]">
      <div className="text-center">
        <div className="w-10 h-10 border-2 border-[var(--av-primary)] border-t-transparent rounded-full animate-spin mx-auto mb-4" />
        <p className="text-sm text-[var(--av-text-secondary)]">{message || 'Securing your session…'}</p>
      </div>
    </div>
  )
}