import { useState, useEffect, useRef, type FormEvent, type KeyboardEvent } from 'react'
import { Link, useNavigate, useSearchParams } from 'react-router-dom'
import { supabase } from '../lib/supabase'
import { useAuth } from '../lib/AuthContext'
import { AvenizeMark } from '../components/AvenizeMark'
import GoogleMark from '../components/GoogleMark'
import {
  getUserMfa, mfaRequired, verifyTotpCode, parseBackupCodeHashes,
  verifyBackupCode, consumeBackupCode, setMfaVerified,
  type UserMfaRow,
} from '../lib/mfa'
import { loginWithPasskey, passkeysSupported } from '../lib/passkeys'
import { logSecurityEvent } from '../lib/authSecurity'
import type { MembershipState } from '../lib/AuthContext'
import { consumePendingPostLoginDestination, persistPendingPostLoginDestination, resolvePostLoginDestination } from '../lib/loginRedirect'

// Avenize auth surface tokens; OAuth provider marks retain their own official colours.
const BRAND = {
  primary: 'var(--av-primary)',
  primaryHover: 'var(--av-primary-hover)',
  primaryActive: '#2A5DB0',
  primarySoft: 'rgba(66, 133, 244, 0.08)',
  surface: '#F8F9FA',
  surface2: '#F1F3F4',
  surfaceElevated: '#FFFFFF',
  text: '#202124',
  textSecondary: '#5F6368',
  textMuted: '#5F6368',
  border: '#E8EAED',
  borderMedium: '#DADCE0',
  success: 'var(--av-success)',
  danger: 'var(--av-danger)',
  dangerSoft: 'rgba(234, 67, 53, 0.08)',
}

const MOBILE_TAP_TARGET = '44px'

export default function Login() {
  const navigate = useNavigate()
  const postLoginNavigationStarted = useRef(false)
  const { session: ctxSession, membership } = useAuth()
  const [searchParams] = useSearchParams()
  const [email, setEmail] = useState('')
  const [password, setPassword] = useState('')
  const [error, setError] = useState<string | null>(null)
  const [loading, setLoading] = useState(false)
  const [oauthLoading, setOauthLoading] = useState<string | null>(null)
  const [mfaChallenge, setMfaChallenge] = useState<UserMfaRow | null>(null)
  const [mfaPreflightComplete, setMfaPreflightComplete] = useState(false)
  const [mfaPreflightFailed, setMfaPreflightFailed] = useState(false)
  const mfaPreflightCompleteRef = useRef(false)
  const [mfaCode, setMfaCode] = useState('')
  const [mfaVerifying, setMfaVerifying] = useState(false)
  const [useBackupCode, setUseBackupCode] = useState(false)

  const handleMfaVerify = async (e: FormEvent) => {
    e.preventDefault()
    if (!mfaChallenge || !mfaChallenge.user_id) return
    setMfaVerifying(true)
    setError(null)
    try {
      if (useBackupCode) {
        const stored = parseBackupCodeHashes(mfaChallenge.backup_codes_hash)
        const { ok, remaining } = await verifyBackupCode(stored, mfaCode)
        if (!ok) {
          setError('Invalid backup code')
          setMfaVerifying(false)
          return
        }
        await consumeBackupCode(mfaChallenge.user_id, remaining, mfaChallenge.backup_codes_used + 1)
      } else if (!verifyTotpCode(mfaChallenge.totp_secret || '', mfaCode)) {
        setError('Invalid verification code')
        setMfaVerifying(false)
        return
      }
      setMfaVerified(mfaChallenge.user_id)
      setMfaChallenge(null)
      setMfaVerifying(false)
    } catch (err) {
      console.error('MFA verify error:', err)
      setError('Verification failed. Please try again.')
      setMfaVerifying(false)
    }
  }

  const resolveDestination = (state: MembershipState): string => {
    const explicitRedirect = searchParams.get('redirect')
    const pendingRedirect = consumePendingPostLoginDestination()
    return resolvePostLoginDestination(explicitRedirect ?? pendingRedirect, state)
  }

  useEffect(() => {
    let cancelled = false
    mfaPreflightCompleteRef.current = false
    setMfaPreflightComplete(false)
    setMfaPreflightFailed(false)
    const checkSession = async () => {
      try {
        const { data: { session }, error: sessionError } = await supabase.auth.getSession()
        if (sessionError) throw sessionError
        if (!session) return
        const mfa = await getUserMfa(session)
        if (cancelled) return
        if (mfaRequired(mfa)) setMfaChallenge(mfa)
      } catch (lookupFailure) {
        if (cancelled) return
        console.error('Could not verify the existing session security state:', lookupFailure)
        setMfaPreflightFailed(true)
        setError('We could not verify your security settings. Your workspace remains protected. Check your connection and try again.')
      } finally {
        if (!cancelled) {
          mfaPreflightCompleteRef.current = true
          setMfaPreflightComplete(true)
          setLoading(false)
        }
      }
    }
    void checkSession()
    return () => { cancelled = true }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [navigate, searchParams.get('mfa')])

  useEffect(() => {
    if (postLoginNavigationStarted.current || mfaChallenge) return
    if (!mfaPreflightComplete || !mfaPreflightCompleteRef.current || mfaPreflightFailed || error) return
    if (!ctxSession) return
    if (membership === 'loading' || membership === 'anonymous') return
    postLoginNavigationStarted.current = true
    navigate(resolveDestination(membership), { replace: true })
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [ctxSession, membership, mfaChallenge, mfaPreflightComplete, mfaPreflightFailed, error])

  const handlePasskeyLogin = async () => {
    if (!mfaPreflightCompleteRef.current) return
    setError(null)
    setMfaPreflightFailed(false)
    setMfaPreflightComplete(false)
    mfaPreflightCompleteRef.current = false
    setLoading(true)
    try {
      const ok = await loginWithPasskey(email || undefined)
      if (!ok) {
        setError('Passkey sign-in failed. Use your password instead.')
      } else {
        const { data: { session } } = await supabase.auth.getSession()
        if (session) {
          const mfa = await getUserMfa(session)
          if (mfaRequired(mfa)) setMfaChallenge(mfa)
        }
      }
    } catch (e) {
      const msg = (e as Error)?.message || ''
      if (!/cancel|abort|notallowed/i.test(msg)) {
        setMfaPreflightFailed(true)
        setError(msg || 'Passkey sign-in failed. Use your password instead.')
      }
    } finally {
      mfaPreflightCompleteRef.current = true
      setMfaPreflightComplete(true)
      setLoading(false)
    }
  }

  const handleSubmit = async (e: FormEvent | KeyboardEvent<HTMLInputElement>) => {
    e.preventDefault()
    if (!mfaPreflightCompleteRef.current) return
    setLoading(true)
    setError(null)
    setMfaPreflightFailed(false)
    setMfaPreflightComplete(false)
    mfaPreflightCompleteRef.current = false
    const identifier = email.trim().toLowerCase()
    try {
      const { data, error } = await supabase.auth.signInWithPassword({
        email: identifier,
        password,
      })
      if (error) {
        logSecurityEvent('login_failed', identifier, false, { reason: error.message })
        setError(error.message)
        return
      }
      if (data.session) {
        const mfa = await getUserMfa(data.session)
        if (mfaRequired(mfa)) {
          setMfaChallenge(mfa)
          return
        }
      }
    } catch (signInFailure) {
      console.error('Password sign-in failed unexpectedly:', signInFailure)
      setMfaPreflightFailed(true)
      setError(signInFailure instanceof Error
        ? signInFailure.message
        : 'Could not reach the sign-in service. Check your connection and try again.')
    } finally {
      mfaPreflightCompleteRef.current = true
      setMfaPreflightComplete(true)
      setLoading(false)
    }
  }

  const handlePasswordKeyDown = (e: KeyboardEvent<HTMLInputElement>) => {
    if (e.key !== 'Enter' || e.isComposing) return
    e.preventDefault()
    void handleSubmit(e)
  }

  const handleOAuthSignIn = async (provider: 'google' | 'github') => {
    setOauthLoading(provider)
    setError(null)
    // OAuth leaves this document; preserve the validated internal destination
    // in the same-origin tab session until AuthCallback consumes it.
    const returnTo = searchParams.get('redirect')
    persistPendingPostLoginDestination(returnTo)
    const callbackReturn = returnTo ? `?returnTo=${encodeURIComponent(returnTo)}` : ''
    try {
      const { error } = await supabase.auth.signInWithOAuth({
        provider,
        options: { redirectTo: `${window.location.origin}/auth/callback${callbackReturn}` },
      })
      if (error) setError(error.message)
    } catch (oauthFailure) {
      console.error('OAuth sign-in could not be started:', oauthFailure)
      setError(oauthFailure instanceof Error
        ? oauthFailure.message
        : 'Could not reach the sign-in provider. Please try again.')
    } finally {
      setOauthLoading(null)
    }
  }

  return (
    <div data-avenize-surface="auth-login" data-avenize-perspective="see-understand-decide-act-learn-improve" className="av-direct-manipulation av-auth-page min-h-screen flex items-center justify-center" style={{ backgroundColor: BRAND.surface }}>
      <div className="w-full max-w-sm p-8 rounded-2xl" style={{ backgroundColor: BRAND.surfaceElevated, boxShadow: '0 1px 3px rgba(0,0,0,0.08), 0 4px 8px rgba(0,0,0,0.04), 0 8px 16px rgba(0,0,0,0.04)', border: 'none' }}>
        <div className="flex items-center gap-2 mb-6">
          <AvenizeMark size={26} />
          <span className="text-xl font-semibold tracking-tight" style={{ color: BRAND.text }}>Avenize</span>
        </div>
        <p className="text-sm mb-6" style={{ color: BRAND.textSecondary }}>{mfaChallenge ? 'Enter your verification code' : 'Sign in to your workspace'}</p>
        {error && <div role="alert" className="av-state-error text-sm rounded-lg px-3 py-2 mb-4" style={{ color: BRAND.danger, backgroundColor: BRAND.dangerSoft }}>{error}</div>}
        {mfaChallenge ? (
          <form onSubmit={handleMfaVerify} className="space-y-4 mb-4">
            <div>
              <label className="text-sm font-medium block mb-2" style={{ color: BRAND.text }}>{useBackupCode ? 'Backup code' : 'Authentication code'}</label>
              <input type="text" value={mfaCode} onChange={(e) => setMfaCode(e.target.value.trim().slice(0, useBackupCode ? 20 : 6))} placeholder={useBackupCode ? 'XXXX-XXXX' : '000000'} className="w-full rounded-lg px-3 py-3 text-sm focus:outline-none" style={{ border: `1px solid ${BRAND.border}`, backgroundColor: BRAND.surfaceElevated, color: BRAND.text, minHeight: '48px', textAlign: 'center', letterSpacing: useBackupCode ? '0.1em' : '0.4em', fontSize: useBackupCode ? '0.875rem' : '1.5rem' }} autoFocus autoComplete="one-time-code" inputMode={useBackupCode ? 'text' : 'numeric'} />
              <p className="text-xs mt-2 text-center" style={{ color: BRAND.textSecondary }}>{useBackupCode ? 'Enter one of your saved backup codes' : 'Enter the 6-digit code from your authenticator app'}</p>
            </div>
            <button type="submit" disabled={mfaVerifying || !mfaCode} className="w-full rounded-lg text-white py-2 text-sm font-medium transition disabled:opacity-50" style={{ backgroundColor: BRAND.primary, border: 'none', minHeight: MOBILE_TAP_TARGET }}>{mfaVerifying ? 'Verifying…' : 'Verify'}</button>
            <button type="button" onClick={() => { setUseBackupCode(v => !v); setMfaCode(''); setError(null) }} className="w-full text-center text-xs transition" style={{ color: BRAND.primary, minHeight: MOBILE_TAP_TARGET }}>{useBackupCode ? 'Use authentication code instead' : 'Use a backup code instead'}</button>
            <button type="button" onClick={async () => {
              // scope MUST be 'local'. supabase-js defaults signOut() to
              // scope: 'global', so abandoning the MFA challenge would revoke
              // every session on every device — the user would be signed out of
              // their phone and other browser too, having only cancelled a
              // prompt. Abandoning a challenge ends this device's session only.
              await supabase.auth.signOut({ scope: 'local' })
              setMfaChallenge(null)
              setMfaCode('')
              setError(null)
            }} className="w-full text-center text-xs transition" style={{ color: BRAND.textSecondary, minHeight: MOBILE_TAP_TARGET }}>Back to sign in</button>
          </form>
        ) : (
          <>
            <div className="space-y-3 mb-6">
              <button type="button" onClick={() => handleOAuthSignIn('google')} disabled={!!oauthLoading || !mfaPreflightComplete} className="w-full flex items-center justify-center gap-3 rounded-lg py-2.5 text-sm font-medium transition" style={{ border: 'none', backgroundColor: BRAND.surfaceElevated, color: BRAND.text, minHeight: '48px', boxShadow: '0 1px 3px rgba(0,0,0,0.08), 0 2px 4px rgba(0,0,0,0.04)' }}>
                {oauthLoading === 'google' ? <div className="w-5 h-5 border-2 rounded-full animate-spin" style={{ borderColor: BRAND.textMuted, borderTopColor: BRAND.text }} /> : <GoogleMark size={20} />}
                Continue with Google
              </button>
              <button type="button" onClick={() => handleOAuthSignIn('github')} disabled={!!oauthLoading || !mfaPreflightComplete} className="w-full flex items-center justify-center gap-3 rounded-lg py-2.5 text-sm font-medium transition" style={{ border: 'none', backgroundColor: BRAND.surfaceElevated, color: BRAND.text, minHeight: '48px', boxShadow: '0 1px 3px rgba(0,0,0,0.08), 0 2px 4px rgba(0,0,0,0.04)' }}>
                {oauthLoading === 'github' ? <div className="w-5 h-5 border-2 rounded-full animate-spin" style={{ borderColor: BRAND.textMuted, borderTopColor: BRAND.text }} /> : <svg className="w-5 h-5" fill="currentColor" viewBox="0 0 24 24"><path d="M12 0c-6.626 0-12 5.373-12 12 0 5.302 3.438 9.8 8.207 11.387.599.111.793-.261.793-.577v-2.234c-3.338.726-4.033-1.416-4.033-1.416-.546-1.387-1.333-1.756-1.333-1.756-1.089-.745.083-.729.083-.729 1.205.084 1.839 1.237 1.839 1.237 1.07 1.834 2.807 1.304 3.492 0.997 0.107-0.775 0.418-1.305 0.762-1.604-2.665-.305-5.467-1.334-5.467-5.931 0-1.311 0.469-2.381 1.236-3.221-0.124-0.303-0.535-1.524 0.117-3.176 0 0 1.008-0.322 3.301 1.23 0.957-0.266 1.983-0.399 3.003-0.404 1.02 0.005 2.047 0.138 3.006 0.404 2.291-1.552 3.297-1.23 3.297-1.23 0.653 1.653 0.242 2.874 0.118 3.176 0.77 0.84 1.235 1.911 1.235 3.221 0 4.609-2.807 5.624-5.479 5.921 0.43 0.372 0.823 1.102 0.823 2.222v3.293c0 0.319 0.192 0.694 0.801 0.576 4.765-1.589 8.199-6.086 8.199-11.386 0-6.627-5.373-12-12-12z"/></svg>}
                Continue with GitHub
              </button>
            </div>
            <div className="relative mb-6"><div className="absolute inset-0 flex items-center"><div className="w-full border-t" style={{ borderColor: BRAND.border }}></div></div><div className="relative flex justify-center text-xs uppercase"><span className="px-2" style={{ backgroundColor: BRAND.surfaceElevated, color: BRAND.textSecondary }}>Or</span></div></div>
            <form onSubmit={handleSubmit} className="space-y-3 mb-4">
              <input type="email" required aria-label="Email" placeholder="Email" value={email} onChange={(e) => setEmail(e.target.value)} className="w-full rounded-lg px-3 py-3 text-sm focus:outline-none" style={{ border: `1px solid ${BRAND.border}`, backgroundColor: BRAND.surfaceElevated, color: BRAND.text, minHeight: '48px' }} />
              <input type="password" required aria-label="Password" placeholder="Password" value={password} onChange={(e) => setPassword(e.target.value)} onKeyDown={handlePasswordKeyDown} className="w-full rounded-lg px-3 py-3 text-sm focus:outline-none" style={{ border: `1px solid ${BRAND.border}`, backgroundColor: BRAND.surfaceElevated, color: BRAND.text, minHeight: '48px' }} />
              <button type="submit" aria-busy={loading} disabled={loading || !mfaPreflightComplete} className="w-full rounded-lg text-white py-2 text-sm font-medium transition" style={{ backgroundColor: BRAND.primary, border: 'none', minHeight: MOBILE_TAP_TARGET }}>{loading ? 'Signing in…' : 'Sign in'}</button>
            </form>
            <div className="flex items-center justify-between mb-4"><Link to="/forgot-password" className="text-xs transition inline-flex items-center justify-center" style={{ color: BRAND.primary, minHeight: MOBILE_TAP_TARGET }}>Forgot password?</Link></div>
            {passkeysSupported && !mfaChallenge && <button type="button" onClick={handlePasskeyLogin} disabled={loading || !mfaPreflightComplete} className="w-full rounded-lg py-2 text-sm font-medium transition mt-2 flex items-center justify-center gap-2" style={{ backgroundColor: 'transparent', border: `1px solid ${BRAND.border}`, color: BRAND.textSecondary, minHeight: MOBILE_TAP_TARGET }}>Sign in with a passkey</button>}
            <p className="text-xs text-center mt-4" style={{ color: BRAND.textSecondary }}>New to Avenize?{' '}<Link to={searchParams.get('redirect') ? `/signup?redirect=${encodeURIComponent(searchParams.get('redirect')!)}` : '/signup'} className="transition inline-flex items-center justify-center align-middle" style={{ color: BRAND.primary, minHeight: MOBILE_TAP_TARGET }}>Choose your starting point</Link></p>
            <div className="mt-4 rounded-lg px-3 py-3 text-xs leading-5" style={{ color: BRAND.textSecondary, backgroundColor: BRAND.surface2 }}>
              <strong style={{ color: BRAND.text }}>Joining a team?</strong> Open the invitation link from your organization. Your membership determines your workspace and permissions.
              <div className="mt-1"><Link to="/signup" className="font-medium" style={{ color: BRAND.primary }}>I need help finding my path</Link></div>
            </div>
          </>
        )}
      </div>
    </div>
  )
}
