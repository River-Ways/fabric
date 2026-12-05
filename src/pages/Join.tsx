import { formatDate } from '../lib/format'
import { useEffect, useState, type FormEvent } from 'react'
import { useParams, Link, useNavigate } from 'react-router-dom'
import { supabase } from '../lib/supabase'
import { useAuth } from '../lib/AuthContext'
import { queueWorkspaceWelcomeEmail } from '../lib/onboarding'
import { getUserMfa, isMfaVerified, mfaRequired } from '../lib/mfa'

function persistPendingInviteToken(token: string): void {
  const value = JSON.stringify({ token })
  try {
    localStorage.setItem('avenize_pending_invite', value)
  } catch {
    try { sessionStorage.setItem('avenize_pending_invite', value) } catch { /* callback URL retains token */ }
  }
}

type InviteInfo = {
  business_id: string
  business_name: string
  role: string
  email: string
  invited_by_name?: string
  valid: boolean
  expires_at?: string
}

export default function Join() {
  const { inviteId } = useParams()
  const navigate = useNavigate()
  const { session, membership, refreshStaff } = useAuth()
  const [info, setInfo] = useState<InviteInfo | null>(null)
  const [loadingInfo, setLoadingInfo] = useState(true)
  const [fullName, setFullName] = useState('')
  const [email, setEmail] = useState('')
  const [password, setPassword] = useState('')
  const [confirmPassword, setConfirmPassword] = useState('')
  const [showPassword, setShowPassword] = useState(false)
  const [showConfirmPassword, setShowConfirmPassword] = useState(false)
  const [passwordError, setPasswordError] = useState<string | null>(null)
  const [error, setError] = useState<string | null>(null)
  const [submitting, setSubmitting] = useState(false)
  const [resending, setResending] = useState(false)
  const [resendMessage, setResendMessage] = useState<string | null>(null)
  const [step, setStep] = useState<'review' | 'account' | 'success' | 'accepted'>('review')

  const validatePassword = () => {
    if (password.length < 8) {
      setPasswordError('Password must be at least 8 characters')
      return false
    }
    if (password !== confirmPassword) {
      setPasswordError('Passwords do not match')
      return false
    }
    setPasswordError(null)
    return true
  }

  useEffect(() => {
    let cancelled = false
    const loadInvitation = async () => {
      if (!inviteId || !/^[a-f0-9]{64}$/i.test(inviteId)) {
        setInfo(null)
        setError('This invitation link is incomplete or malformed. Ask your organization administrator for a new invitation.')
        setLoadingInfo(false)
        return
      }
      // The hardened get_invite_info RPC is authenticated-only. Do not call it
      // as anon: new invitees can create/verify their account first, then the
      // accept_invite RPC validates token, invited email, expiry and seat cap.
      if (membership === 'loading') return
      if (!session?.user) {
        setInfo(null)
        setStep('account')
        setLoadingInfo(false)
        return
      }
      try {
        const { data, error: rpcError } = await supabase.rpc('get_invite_info', { invite_id: inviteId })
        if (cancelled) return
        if (rpcError || !data || data.length === 0) {
          setInfo(null)
        } else {
          const row = data[0] as {
            p_business_id: string
            p_business_name: string
            p_role: string
            p_email: string
            p_invited_by_name?: string
            p_valid: boolean
            p_expires_at?: string
          }
          const invite: InviteInfo = {
            business_id: row.p_business_id,
            business_name: row.p_business_name,
            role: row.p_role,
            email: row.p_email,
            invited_by_name: row.p_invited_by_name,
            valid: row.p_valid,
            expires_at: row.p_expires_at,
          }
          setInfo({
            ...invite,
            valid: !!invite.valid && (!invite.expires_at || new Date(invite.expires_at) > new Date()),
          })
          setEmail(invite.email)
        }
      } catch (lookupFailure) {
        if (!cancelled) {
          console.error('Invitation lookup failed:', lookupFailure)
          setInfo(null)
          setError('We could not load this invitation. Check your connection and retry.')
        }
      } finally {
        if (!cancelled) setLoadingInfo(false)
      }
    }
    void loadInvitation()
    return () => { cancelled = true }
  }, [inviteId, membership, session?.user?.id])

  const handleResendConfirmation = async () => {
    if (!inviteId || !email.trim()) return
    setResending(true)
    setResendMessage(null)
    try {
      const { error: resendError } = await supabase.auth.resend({
        type: 'signup',
        email: email.trim(),
        options: {
          emailRedirectTo: `${window.location.origin}/auth/callback?token=${encodeURIComponent(inviteId)}`,
        },
      })
      if (resendError) throw resendError
      setResendMessage('A new confirmation link has been sent. Use the latest email to finish joining.')
    } catch (resendFailure) {
      console.error('Invitation confirmation email could not be resent:', resendFailure)
      setResendMessage(resendFailure instanceof Error
        ? resendFailure.message
        : 'We could not resend the confirmation email. Check your connection and try again.')
    } finally {
      setResending(false)
    }
  }

  const acceptInvitation = async (staffName: string) => {
    if (!inviteId) return
    setSubmitting(true)
    setError(null)
    try {
      if (session) {
        const mfa = await getUserMfa(session)
        if (mfaRequired(mfa) && !isMfaVerified(session.user.id)) {
          navigate(`/login?mfa=1&redirect=${encodeURIComponent(`/join/${inviteId}`)}`, { replace: true })
          return
        }
      }
      const { data: acceptedRows, error: rpcError } = await supabase.rpc('accept_invite', {
        p_token: inviteId,
        p_staff_name: staffName.trim() || null,
      })
      if (rpcError) throw rpcError
      const acceptedInvite = Array.isArray(acceptedRows) ? acceptedRows[0] : acceptedRows
      if (typeof acceptedInvite?.p_business_id === 'string') {
        void queueWorkspaceWelcomeEmail({
          businessId: acceptedInvite.p_business_id,
          recipient: session?.user.email || email,
          name: staffName,
          businessName: info?.business_name || 'your organization',
        })
      }
      const refreshedStaff = await refreshStaff()
      if (!refreshedStaff?.business_id) {
        setStep('accepted')
        setError('Your invitation was accepted, but workspace access is still syncing. Reload the workspace to finish.')
        return
      }
      navigate('/app', { replace: true })
    } catch (acceptFailure) {
      console.error('Invitation acceptance failed:', acceptFailure)
      setError(acceptFailure instanceof Error
        ? acceptFailure.message
        : 'We could not accept this invitation. Check your connection and try again.')
    } finally {
      setSubmitting(false)
    }
  }

  const handleSignUp = async (e: FormEvent) => {
    e.preventDefault()
    if (!inviteId) return
    if (!session?.user && !email.trim()) {
      setError('Enter the email address your organization invited.')
      return
    }
    if (!validatePassword()) return
    if (!fullName.trim()) {
      setError('Enter your full name to continue.')
      return
    }

    setSubmitting(true)
    setError(null)
    try {
      // Existing authenticated users accept the invitation directly. The RPC
      // validates the invited email, token, expiry and seat limit server-side.
      if (session?.user) {
        await acceptInvitation(fullName)
        return
      }

      const { data: authData, error: signUpError } = await supabase.auth.signUp({
        email: email.trim(),
        password,
        options: {
          data: { full_name: fullName.trim() },
          emailRedirectTo: `${window.location.origin}/auth/callback?token=${encodeURIComponent(inviteId)}`,
        },
      })
      if (signUpError) throw signUpError

      if (!authData.session) {
        // The callback URL also carries the opaque token as a recovery path if
        // browser storage is unavailable; the server still validates it.
        persistPendingInviteToken(inviteId)
        setStep('success')
        return
      }

      await acceptInvitation(fullName)
    } catch (signUpFailure) {
      console.error('Invitation signup failed:', signUpFailure)
      setError(signUpFailure instanceof Error
        ? signUpFailure.message
        : 'We could not create your account. Check your connection and try again.')
    } finally {
      setSubmitting(false)
    }
  }

  if (loadingInfo) {
    return (
      <div className="min-h-screen flex items-center justify-center bg-[#F8F9FA]">
        <div className="text-center">
          <div className="w-16 h-16 rounded-2xl avenize-gradient flex items-center justify-center mx-auto mb-4">
            <span className="text-white font-bold text-2xl">A</span>
          </div>
          <div className="w-8 h-8 border-2 border-[var(--av-primary, #4285F4)] border-t-transparent rounded-full animate-spin mx-auto" />
          <p className="text-sm text-black mt-4">Loading invitation...</p>
        </div>
      </div>
    )
  }

  if (!inviteId || !/^[a-f0-9]{64}$/i.test(inviteId) || (session?.user && !info?.valid)) {
    return (
      <div className="min-h-screen flex items-center justify-center bg-[#F8F9FA] px-4">
        <div className="w-full max-w-md bg-white rounded-2xl border border-black/[0.06] p-8 text-center space-y-6">
          <div className="w-20 h-20 rounded-full bg-red-100 flex items-center justify-center mx-auto">
            <svg className="w-10 h-10 text-[var(--av-danger)]" fill="none" stroke="currentColor" viewBox="0 0 24 24">
              <path strokeLinecap="round" strokeLinejoin="round" strokeWidth={2} d="M18.364 18.364A9 9 0 005.636 5.636m12.728 12.728A9 9 0 015.636 5.636m12.728 12.728L5.636 5.636" />
            </svg>
          </div>
          <div>
            <h2 className="text-2xl font-bold">{error ? 'Invitation unavailable' : 'Invalid Invitation'}</h2>
            <p className="text-black/60 mt-2">
              {error || 'This invitation link has expired or has already been used.'}
            </p>
          </div>
          <div className="space-y-3">
            {error && (
              <button
                type="button"
                onClick={() => window.location.reload()}
                className="block w-full px-6 py-3 rounded-xl border border-black/10 text-black font-medium"
              >
                Retry invitation lookup
              </button>
            )}
            <Link 
              to="/signup" 
              className="block w-full px-6 py-3 rounded-xl avenize-gradient text-white font-medium text-center"
            >
              Sign up for a new account
            </Link>
            <Link to="/login" className="block text-sm text-[var(--av-primary, #4285F4)] hover:underline">
              Already have an account? Sign in
            </Link>
          </div>
        </div>
      </div>
    )
  }

  if (step === 'accepted') {
    return (
      <div className="min-h-screen flex items-center justify-center bg-[#F8F9FA] px-4">
        <div className="w-full max-w-md bg-white rounded-2xl border border-black/[0.06] p-8 text-center space-y-5">
          <h2 className="text-2xl font-bold">Invitation accepted</h2>
          <p className="text-sm text-black/60">{error || 'Your membership is ready.'}</p>
          <button
            type="button"
            onClick={() => window.location.assign('/app')}
            className="w-full rounded-xl avenize-gradient text-white py-3.5 text-sm font-semibold"
          >
            Open workspace
          </button>
        </div>
      </div>
    )
  }

  if (step === 'success') {
    return (
      <div className="min-h-screen flex items-center justify-center bg-[#F8F9FA] px-4">
        <div className="w-full max-w-md bg-white rounded-2xl border border-black/[0.06] p-8 text-center space-y-6">
          <div className="w-20 h-20 rounded-full bg-green-100 flex items-center justify-center mx-auto">
            <svg className="w-10 h-10 text-[var(--av-success)]" fill="none" stroke="currentColor" viewBox="0 0 24 24">
              <path strokeLinecap="round" strokeLinejoin="round" strokeWidth={2} d="M3 8l7.89 5.26a2 2 0 002.22 0L21 8M5 19h14a2 2 0 002-2V7a2 2 0 00-2-2H5a2 2 0 00-2 2v10a2 2 0 002 2z" />
            </svg>
          </div>
          <div>
            <h2 className="text-2xl font-bold">Check your email</h2>
            <p className="text-black/60 mt-2">
              We sent a confirmation link to
            </p>
            <p className="font-semibold text-[var(--av-primary, #4285F4)] mt-1">{email}</p>
          </div>
          
          <div className="bg-[var(--av-primary-subtle)] rounded-2xl p-5 text-left">
            <p className="text-sm text-black/70">
              <strong>Next steps:</strong>
            </p>
            <ol className="text-sm text-black/60 mt-3 space-y-2">
              <li className="flex gap-2">
                <span className="w-5 h-5 rounded-full bg-[var(--av-primary, #4285F4)] text-white text-xs flex items-center justify-center flex-shrink-0">1</span>
                Click the confirmation link in your email
              </li>
              <li className="flex gap-2">
                <span className="w-5 h-5 rounded-full bg-[var(--av-primary, #4285F4)] text-white text-xs flex items-center justify-center flex-shrink-0">2</span>
                Your invitation will be checked and accepted after your email is confirmed.
              </li>
            </ol>
          </div>

          {resendMessage && <p role="status" className="text-sm text-black/70">{resendMessage}</p>}
          <div className="space-y-2">
            <button
              type="button"
              onClick={() => void handleResendConfirmation()}
              disabled={resending}
              className="text-sm text-[var(--av-primary, #4285F4)] hover:underline font-medium disabled:opacity-50"
            >
              {resending ? 'Sending…' : 'Resend confirmation email'}
            </button>
          </div>
          <div className="pt-4 border-t border-black/5">
            <Link to="/login" className="text-sm text-[var(--av-primary, #4285F4)] hover:underline font-medium">
              ← Back to sign in
            </Link>
          </div>
        </div>
      </div>
    )
  }

  if (step === 'account') {
    return (
      <div className="min-h-screen flex items-center justify-center bg-[#F8F9FA] px-4 py-8">
        <div className="w-full max-w-md bg-white rounded-2xl border border-black/[0.06] p-8 space-y-6">
          <div className="text-center">
            <div className="w-16 h-16 rounded-2xl avenize-gradient flex items-center justify-center mx-auto mb-4">
              <span className="text-white font-bold text-3xl">A</span>
            </div>
            <h2 className="text-xl font-bold">Create your account</h2>
            <p className="text-sm text-black mt-1">
              {info ? <>Join <span className="font-semibold">{info.business_name}</span> as <span className="font-semibold capitalize">{info.role}</span></> : 'Use the email address your organization invited. We will verify the invitation after email confirmation.'}
            </p>
          </div>

          {error && (
            <div className="bg-[var(--av-danger-soft)] border border-[var(--av-danger)]/30 text-[var(--av-danger)] rounded-xl px-4 py-3 text-sm">
              {error}
            </div>
          )}

          <form onSubmit={handleSignUp} className="space-y-4">
            <div>
              <label className="block text-sm font-medium text-black/70 mb-1.5">Full Name *</label>
              <input
                required
                placeholder="Your full name"
                value={fullName}
                onChange={(e) => setFullName(e.target.value)}
                className="w-full rounded-xl border border-black/10 px-4 py-3 text-sm focus:outline-none focus:ring-2 focus:ring-[var(--av-primary, #4285F4)]/30"
              />
            </div>
            <div>
              <label className="block text-sm font-medium text-black/70 mb-1.5">Email *</label>
              <input
                type="email"
                required
                autoComplete="email"
                value={email}
                onChange={(e) => setEmail(e.target.value)}
                disabled={!!info?.email}
                className="w-full rounded-xl border border-black/10 px-4 py-3 text-sm bg-white text-black"
              />
            </div>
            <div>
              <label className="block text-sm font-medium text-black/70 mb-1.5">Password *</label>
              <div className="relative">
                <input
                  type={showPassword ? 'text' : 'password'}
                  required
                  minLength={8}
                  placeholder="Min. 8 characters"
                  value={password}
                  onChange={(e) => {
                    setPassword(e.target.value)
                    if (confirmPassword) validatePassword()
                  }}
                  className="w-full rounded-xl border border-black/10 px-4 py-3 pr-12 text-sm focus:outline-none focus:ring-2 focus:ring-[var(--av-primary, #4285F4)]/30"
                />
                <button
                  type="button"
                  onClick={() => setShowPassword(!showPassword)}
                  className="absolute right-3 top-1/2 -translate-y-1/2 text-black hover:text-black"
                >
                  {showPassword ? (
                    <svg className="w-5 h-5" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path strokeLinecap="round" strokeLinejoin="round" strokeWidth={2} d="M13.875 18.825A10.05 10.05 0 0112 19c-4.478 0-8.268-2.943-9.543-7a9.97 9.97 0 011.563-3.029m5.858.908a3 3 0 114.243 4.243M9.878 9.878l4.242 4.242M9.88 9.88l-3.29-3.29m7.532 7.532l3.29 3.29M3 3l3.59 3.59m0 0A9.953 9.953 0 0112 5c4.478 0 8.268 2.943 9.543 7a10.025 10.025 0 01-4.132 5.411m0 0L21 21" /></svg>
                  ) : (
                    <svg className="w-5 h-5" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path strokeLinecap="round" strokeLinejoin="round" strokeWidth={2} d="M15 12a3 3 0 11-6 0 3 3 0 016 0z" /><path strokeLinecap="round" strokeLinejoin="round" strokeWidth={2} d="M2.458 12C3.732 7.943 7.523 5 12 5c4.478 0 8.268 2.943 9.542 7-1.274 4.057-5.064 7-9.542 7-4.477 0-8.268-2.943-9.542-7z" /></svg>
                  )}
                </button>
              </div>
            </div>
            <div>
              <label className="block text-sm font-medium text-black/70 mb-1.5">Confirm Password *</label>
              <div className="relative">
                <input
                  type={showConfirmPassword ? 'text' : 'password'}
                  required
                  placeholder="Re-enter your password"
                  value={confirmPassword}
                  onChange={(e) => {
                    setConfirmPassword(e.target.value)
                    if (password) validatePassword()
                  }}
                  className={`w-full rounded-xl border ${passwordError ? 'border-red-500' : 'border-black/10'} px-4 py-3 pr-12 text-sm focus:outline-none focus:ring-2 focus:ring-[var(--av-primary, #4285F4)]/30`}
                />
                <button
                  type="button"
                  onClick={() => setShowConfirmPassword(!showConfirmPassword)}
                  className="absolute right-3 top-1/2 -translate-y-1/2 text-black hover:text-black"
                >
                  {showConfirmPassword ? (
                    <svg className="w-5 h-5" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path strokeLinecap="round" strokeLinejoin="round" strokeWidth={2} d="M13.875 18.825A10.05 10.05 0 0112 19c-4.478 0-8.268-2.943-9.543-7a9.97 9.97 0 011.563-3.029m5.858.908a3 3 0 114.243 4.243M9.878 9.878l4.242 4.242M9.88 9.88l-3.29-3.29m7.532 7.532l3.29 3.29M3 3l3.59 3.59m0 0A9.953 9.953 0 0112 5c4.478 0 8.268 2.943 9.543 7a10.025 10.025 0 01-4.132 5.411m0 0L21 21" /></svg>
                  ) : (
                    <svg className="w-5 h-5" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path strokeLinecap="round" strokeLinejoin="round" strokeWidth={2} d="M15 12a3 3 0 11-6 0 3 3 0 016 0z" /><path strokeLinecap="round" strokeLinejoin="round" strokeWidth={2} d="M2.458 12C3.732 7.943 7.523 5 12 5c4.478 0 8.268 2.943 9.542 7-1.274 4.057-5.064 7-9.542 7-4.477 0-8.268-2.943-9.542-7z" /></svg>
                  )}
                </button>
              </div>
              {passwordError && (
                <p className="text-xs text-[var(--av-danger)] mt-1.5 flex items-center gap-1">
                  <svg className="w-3 h-3" fill="currentColor" viewBox="0 0 20 20"><path fillRule="evenodd" d="M18 10a8 8 0 11-16 0 8 8 0 0116 0zm-7 4a1 1 0 11-2 0 1 1 0 012 0zm-1-9a1 1 0 00-1 1v4a1 1 0 102 0V6a1 1 0 00-1-1z" clipRule="evenodd" /></svg>
                  {passwordError}
                </p>
              )}
            </div>
            <button
              type="submit"
              disabled={submitting || !fullName || !password || !confirmPassword}
              className="w-full rounded-xl avenize-gradient text-white py-3.5 text-sm font-semibold disabled:opacity-50"
            >
              {submitting ? (
                <span className="flex items-center justify-center gap-2">
                  <svg className="animate-spin h-4 w-4" fill="none" viewBox="0 0 24 24">
                    <circle className="opacity-25" cx="12" cy="12" r="10" stroke="currentColor" strokeWidth="4"/>
                    <path className="opacity-75" fill="currentColor" d="M4 12a8 8 0 018-8V0C5.373 0 0 5.373 0 12h4z"/>
                  </svg>
                  Creating account...
                </span>
              ) : 'Create account & join'}
            </button>
          </form>

          <div className="text-center">
            <button 
              onClick={() => setStep('review')}
              className="text-sm text-black hover:text-black"
            >
              ← Back to invitation
            </button>
          </div>

          <div className="pt-4 border-t border-black/5 text-center">
            <p className="text-sm text-black">
              Already have an account?{' '}
              <Link
                to={`/login?redirect=${encodeURIComponent(`/join/${inviteId}`)}`}
                onClick={() => {
                  persistPendingInviteToken(inviteId)
                }}
                className="text-[var(--av-primary, #4285F4)] font-medium hover:underline"
              >
                Sign in
              </Link>
            </p>
          </div>
        </div>
      </div>
    )
  }

  // Review invitation screen
  return (
    <div className="min-h-screen flex items-center justify-center bg-[#F8F9FA] px-4 py-8">
      <div className="w-full max-w-md bg-white rounded-2xl border border-black/[0.06] p-8 space-y-6">
        {/* Header */}
        <div className="text-center">
          <div className="w-16 h-16 rounded-2xl avenize-gradient flex items-center justify-center mx-auto mb-4">
            <span className="text-white font-bold text-3xl">A</span>
          </div>
          <h1 className="text-2xl font-bold">Avenize</h1>
          <p className="text-sm text-black mt-1">You're invited!</p>
        </div>

        {/* Invitation Card */}
        <div className="bg-[var(--av-primary-subtle)] rounded-2xl p-6 space-y-4">
          <div className="text-center">
            <p className="text-sm text-black/60 mb-2">You've been invited to join</p>
            <h2 className="text-xl font-bold text-black">{info.business_name}</h2>
          </div>
          
          <div className="flex items-center justify-center gap-8 pt-4 border-t border-black/10">
            <div className="text-center">
              <p className="text-xs text-black uppercase tracking-wide mb-1">Role</p>
              <p className="font-semibold capitalize">{info.role}</p>
            </div>
            {info.invited_by_name && (
              <div className="text-center">
                <p className="text-xs text-black uppercase tracking-wide mb-1">Invited by</p>
                <p className="font-semibold">{info.invited_by_name}</p>
              </div>
            )}
          </div>

          {info.expires_at && (
            <p className="text-xs text-center text-black">
              Expires {formatDate(info.expires_at)}
            </p>
          )}
        </div>

        {/* Error */}
        {error && (
          <div className="bg-[var(--av-danger-soft)] border border-[var(--av-danger)]/30 text-[var(--av-danger)] rounded-xl px-4 py-3 text-sm">
            {error}
          </div>
        )}

        {/* Actions */}
        <div className="space-y-3">
          <button
            onClick={() => session?.user ? void acceptInvitation(session.user.user_metadata?.full_name || '') : setStep('account')}
            disabled={submitting}
            className="w-full rounded-xl avenize-gradient text-white py-3.5 text-sm font-semibold disabled:opacity-50"
          >
            {submitting ? 'Accepting…' : 'Accept Invitation'}
          </button>
          
          <div className="text-center">
            <p className="text-sm text-black">
              Already have an account?{' '}
              <Link
                to={`/login?redirect=${encodeURIComponent(`/join/${inviteId}`)}`}
                onClick={() => {
                  try { localStorage.setItem('avenize_pending_invite', JSON.stringify({ token: inviteId })) } catch { /* redirect still preserves token */ }
                }}
                className="text-[var(--av-primary, #4285F4)] font-medium hover:underline"
              >
                Sign in
              </Link>
            </p>
          </div>
        </div>
      </div>
    </div>
  )
}
