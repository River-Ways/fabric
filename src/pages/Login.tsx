import { useState, useEffect, type FormEvent, type KeyboardEvent } from 'react'
import { Link, useNavigate, useSearchParams } from 'react-router-dom'
import { supabase } from '../lib/supabase'
import { useAuth } from '../lib/AuthContext'
import { AvenizeMark } from '../components/AvenizeMark'
import { getUserMfa, mfaRequired, verifyTotpCode, parseBackupCodeHashes, verifyBackupCode, consumeBackupCode, setMfaVerified, type UserMfaRow } from '../lib/mfa'
import { loginWithPasskey, passkeysSupported } from '../lib/passkeys'
import { checkAuthRateLimit, recordAuthFailure, resetAuthRateLimit, logSecurityEvent, rateLimitMessage } from '../lib/authSecurity'
import type { MembershipState } from '../lib/AuthContext'

const BRAND = {
  primary: 'var(--av-primary)',
  surface: '#F8F9FA',
  surfaceElevated: '#FFFFFF',
  text: '#202124',
  textSecondary: '#5F6368',
  textMuted: '#5F6368',
  border: '#E8EAED',
  danger: 'var(--av-danger)',
  dangerSoft: 'rgba(234, 67, 53, 0.08)',
}
const MOBILE_TAP_TARGET = '44px'

export default function Login() {
  const navigate = useNavigate()
  const { session: ctxSession, membership } = useAuth()
  const [searchParams] = useSearchParams()
  const [email, setEmail] = useState('')
  const [password, setPassword] = useState('')
  const [error, setError] = useState<string | null>(null)
  const [loading, setLoading] = useState(false)
  const [oauthLoading, setOauthLoading] = useState<string | null>(null)
  const [mfaChallenge, setMfaChallenge] = useState<UserMfaRow | null>(null)
  const [mfaCode, setMfaCode] = useState('')
  const [mfaVerifying, setMfaVerifying] = useState(false)
  const [useBackupCode, setUseBackupCode] = useState(false)

  const handleMfaVerify = async (e: FormEvent) => {
    e.preventDefault()
    if (!mfaChallenge?.user_id) return
    setMfaVerifying(true)
    setError(null)
    try {
      if (useBackupCode) {
        const stored = parseBackupCodeHashes(mfaChallenge.backup_codes_hash)
        const { ok, remaining } = await verifyBackupCode(stored, mfaCode)
        if (!ok) { setError('Invalid backup code'); setMfaVerifying(false); return }
        await consumeBackupCode(mfaChallenge.user_id, remaining, mfaChallenge.backup_codes_used + 1)
      } else if (!verifyTotpCode(mfaChallenge.totp_secret || '', mfaCode)) {
        setError('Invalid verification code')
        setMfaVerifying(false)
        return
      }
      setMfaVerified(mfaChallenge.user_id)
      setMfaChallenge(null)
    } catch (err) {
      console.error('MFA verify error:', err)
      setError('Verification failed. Please try again.')
    } finally {
      setMfaVerifying(false)
    }
  }

  const resolveDestination = (state: MembershipState): string => {
    const redirect = searchParams.get('redirect')
    if (redirect && redirect.startsWith('/app/') && !redirect.includes('//')) return redirect
    return state === 'onboarding_required' ? '/onboarding' : '/app'
  }

  useEffect(() => {
    const checkSession = async () => {
      const { data: { session } } = await supabase.auth.getSession()
      if (!session) return
      const mfa = await getUserMfa(session)
      if (mfaRequired(mfa)) { setMfaChallenge(mfa); setLoading(false) }
    }
    checkSession()
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [navigate, searchParams.get('mfa')])

  useEffect(() => {
    if (mfaChallenge || !ctxSession || membership === 'loading' || membership === 'anonymous') return
    navigate(resolveDestination(membership), { replace: true })
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [ctxSession, membership, mfaChallenge])

  const handlePasskeyLogin = async () => {
    setError(null); setLoading(true)
    try {
      const ok = await loginWithPasskey(email || undefined)
      if (!ok) setError('Passkey sign-in failed. Use your password instead.')
    } catch (e) {
      const msg = (e as Error)?.message || ''
      if (!/cancel|abort|notallowed/i.test(msg)) setError(msg || 'Passkey sign-in failed. Use your password instead.')
    } finally { setLoading(false) }
  }

  const handleSubmit = async (e: FormEvent) => {
    e.preventDefault(); setLoading(true); setError(null)
    const identifier = email.toLowerCase()
    const limits = { maxAttempts: 5, windowSeconds: 300, lockoutSeconds: 900 }
    const verdict = await checkAuthRateLimit(identifier, 'login', limits)
    if (!verdict.allowed) { setError(rateLimitMessage(verdict, 'login')); setLoading(false); return }
    const { data, error } = await supabase.auth.signInWithPassword({ email, password })
    if (error) {
      const after = await recordAuthFailure(identifier, 'login', limits)
      logSecurityEvent('login_failed', identifier, false, { reason: error.message })
      setError(after.allowed ? error.message : rateLimitMessage(after, 'login'))
      setLoading(false); return
    }
    if (data.session) {
      void resetAuthRateLimit(identifier, 'login')
      const mfa = await getUserMfa(data.session)
      if (mfaRequired(mfa)) { setMfaChallenge(mfa); setLoading(false); return }
    }
    setLoading(false)
  }

  // WebKit/Safari does not reliably perform implicit form submission from a
  // password input. Explicitly request the containing form submission so the
  // keyboard-only login contract is identical across browsers.
  const handlePasswordKeyDown = (event: KeyboardEvent<HTMLInputElement>) => {
    if (event.key !== 'Enter') return
    event.preventDefault()
    event.currentTarget.form?.requestSubmit()
  }

  const handleOAuthSignIn = async (provider: 'google' | 'github') => {
    setOauthLoading(provider); setError(null)
    const { error } = await supabase.auth.signInWithOAuth({ provider, options: { redirectTo: `${window.location.origin}/auth/callback` } })
    if (error) { setError(error.message); setOauthLoading(null) }
  }

  return (
    <div className="min-h-screen flex items-center justify-center" style={{ backgroundColor: BRAND.surface }}>
      <div className="w-full max-w-sm p-8 rounded-2xl" style={{ backgroundColor: BRAND.surfaceElevated, boxShadow: '0 1px 3px rgba(0,0,0,0.08), 0 4px 8px rgba(0,0,0,0.04), 0 8px 16px rgba(0,0,0,0.04)' }}>
        <div className="flex items-center gap-2 mb-6"><AvenizeMark size={26} /><span className="text-xl font-semibold tracking-tight" style={{ color: BRAND.text }}>Avenize</span></div>
        <p className="text-sm mb-6" style={{ color: BRAND.textSecondary }}>{mfaChallenge ? 'Enter your verification code' : 'Sign in to your workspace'}</p>
        {error && <div className="text-sm rounded-lg px-3 py-2 mb-4" style={{ color: BRAND.danger, backgroundColor: BRAND.dangerSoft }}>{error}</div>}
        {mfaChallenge ? (
          <form onSubmit={handleMfaVerify} className="space-y-4 mb-4">
            <div>
              <label className="text-sm font-medium block mb-2" style={{ color: BRAND.text }}>{useBackupCode ? 'Backup code' : 'Authentication code'}</label>
              <input type="text" value={mfaCode} onChange={e => setMfaCode(e.target.value.trim().slice(0, useBackupCode ? 20 : 6))} placeholder={useBackupCode ? 'XXXX-XXXX' : '000000'} className="w-full rounded-lg px-3 py-3 text-sm focus:outline-none" style={{ border: `1px solid ${BRAND.border}`, backgroundColor: BRAND.surfaceElevated, color: BRAND.text, minHeight: '48px', textAlign: 'center', letterSpacing: useBackupCode ? '0.1em' : '0.4em', fontSize: useBackupCode ? '0.875rem' : '1.5rem' }} autoFocus autoComplete="one-time-code" inputMode={useBackupCode ? 'text' : 'numeric'} />
              <p className="text-xs mt-2 text-center" style={{ color: BRAND.textSecondary }}>{useBackupCode ? 'Enter one of your saved backup codes' : 'Enter the 6-digit code from your authenticator app'}</p>
            </div>
            <button type="submit" disabled={mfaVerifying || !mfaCode} className="w-full rounded-lg text-white py-2 text-sm font-medium transition disabled:opacity-50" style={{ backgroundColor: BRAND.primary, minHeight: MOBILE_TAP_TARGET }}>{mfaVerifying ? 'Verifying…' : 'Verify'}</button>
            <button type="button" onClick={() => { setUseBackupCode(v => !v); setMfaCode(''); setError(null) }} className="w-full text-center text-xs transition" style={{ color: BRAND.primary, minHeight: MOBILE_TAP_TARGET }}>{useBackupCode ? 'Use authentication code instead' : 'Use a backup code instead'}</button>
            <button type="button" onClick={async () => { await supabase.auth.signOut(); setMfaChallenge(null); setMfaCode(''); setError(null) }} className="w-full text-center text-xs transition" style={{ color: BRAND.textSecondary, minHeight: MOBILE_TAP_TARGET }}>Back to sign in</button>
          </form>
        ) : (
          <>
            <div className="space-y-3 mb-6">
              <button type="button" onClick={() => handleOAuthSignIn('google')} disabled={!!oauthLoading} className="w-full flex items-center justify-center gap-3 rounded-lg py-2.5 text-sm font-medium transition" style={{ backgroundColor: BRAND.surfaceElevated, color: BRAND.text, minHeight: '48px', boxShadow: '0 1px 3px rgba(0,0,0,0.08), 0 2px 4px rgba(0,0,0,0.04)' }}>{oauthLoading === 'google' ? 'Signing in…' : 'Continue with Google'}</button>
              <button type="button" onClick={() => handleOAuthSignIn('github')} disabled={!!oauthLoading} className="w-full flex items-center justify-center gap-3 rounded-lg py-2.5 text-sm font-medium transition" style={{ backgroundColor: BRAND.surfaceElevated, color: BRAND.text, minHeight: '48px', boxShadow: '0 1px 3px rgba(0,0,0,0.08), 0 2px 4px rgba(0,0,0,0.04)' }}>{oauthLoading === 'github' ? 'Signing in…' : 'Continue with GitHub'}</button>
            </div>
            <div className="relative mb-6"><div className="absolute inset-0 flex items-center"><div className="w-full border-t" style={{ borderColor: BRAND.border }} /></div><div className="relative flex justify-center text-xs uppercase"><span className="px-2" style={{ backgroundColor: BRAND.surfaceElevated, color: BRAND.textSecondary }}>Or</span></div></div>
            <form onSubmit={handleSubmit} className="space-y-3 mb-4">
              <input type="email" required placeholder="Email" value={email} onChange={e => setEmail(e.target.value)} className="w-full rounded-lg px-3 py-3 text-sm focus:outline-none" style={{ border: `1px solid ${BRAND.border}`, backgroundColor: BRAND.surfaceElevated, color: BRAND.text, minHeight: '48px' }} />
              <input type="password" required placeholder="Password" value={password} onChange={e => setPassword(e.target.value)} onKeyDown={handlePasswordKeyDown} className="w-full rounded-lg px-3 py-3 text-sm focus:outline-none" style={{ border: `1px solid ${BRAND.border}`, backgroundColor: BRAND.surfaceElevated, color: BRAND.text, minHeight: '48px' }} />
              <button type="submit" disabled={loading} className="w-full rounded-lg text-white py-2 text-sm font-medium transition" style={{ backgroundColor: BRAND.primary, minHeight: MOBILE_TAP_TARGET }}>{loading ? 'Signing in…' : 'Sign in'}</button>
            </form>
            <div className="flex items-center justify-between mb-4"><Link to="/forgot-password" className="text-xs transition inline-flex items-center justify-center" style={{ color: BRAND.primary, minHeight: MOBILE_TAP_TARGET }}>Forgot password?</Link></div>
            {passkeysSupported && !mfaChallenge && <button type="button" onClick={handlePasskeyLogin} disabled={loading} className="w-full rounded-lg py-2 text-sm font-medium transition mt-2" style={{ backgroundColor: 'transparent', border: `1px solid ${BRAND.border}`, color: BRAND.textSecondary, minHeight: MOBILE_TAP_TARGET }}>Sign in with a passkey</button>}
            <p className="text-xs text-center mt-4" style={{ color: BRAND.textSecondary }}>New here? <Link to="/signup" className="transition inline-flex items-center justify-center align-middle" style={{ color: BRAND.primary, minHeight: MOBILE_TAP_TARGET }}>Set up your business</Link></p>
          </>
        )}
      </div>
    </div>
  )
}
