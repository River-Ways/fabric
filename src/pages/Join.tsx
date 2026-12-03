import { useEffect, useRef, useState, type FormEvent } from 'react'
import { Link, useNavigate, useParams } from 'react-router-dom'
import { supabase } from '../lib/supabase'
import { useAuth } from '../lib/AuthContext'
import { getUserMfa, isMfaVerified, mfaRequired, type UserMfaRow } from '../lib/mfa'

export default function Join() {
  const { inviteId } = useParams()
  const navigate = useNavigate()
  const { refreshStaff, session, loading: authLoading } = useAuth()
  const [email, setEmail] = useState('')
  const [fullName, setFullName] = useState('')
  const [password, setPassword] = useState('')
  const [confirmPassword, setConfirmPassword] = useState('')
  const [showPassword, setShowPassword] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const [submitting, setSubmitting] = useState(false)
  const [emailSent, setEmailSent] = useState(false)
  const acceptStartedRef = useRef(false)
  const signupInProgressRef = useRef(false)

  useEffect(() => {
    if (authLoading) return
    if (!inviteId || !/^[A-Za-z0-9_-]{32,256}$/.test(inviteId)) {
      setError('This invitation link is invalid. Ask the workspace owner to send a new invitation.')
      return
    }
    if (!session || acceptStartedRef.current || signupInProgressRef.current) return

    acceptStartedRef.current = true
    let cancelled = false
    const acceptInvitation = async () => {
      setSubmitting(true)
      setError(null)
      let mfa: UserMfaRow | null
      try {
        mfa = await getUserMfa(session)
      } catch {
        setError('We could not verify your sign-in security state. Please retry before accepting this invitation.')
        setSubmitting(false)
        return
      }
      if (mfaRequired(mfa) && !isMfaVerified(session.user.id)) {
        navigate(`/login?mfa=1&redirect=${encodeURIComponent(`/join/${inviteId}`)}`, { replace: true })
        return
      }
      const name = String(session.user.user_metadata?.full_name || session.user.user_metadata?.name || session.user.email?.split('@')[0] || 'Avenize User')
      const { error: acceptError } = await supabase.rpc('accept_invite', {
        p_token: inviteId,
        p_staff_name: name,
      })
      if (cancelled) return
      if (acceptError) {
        setError('We could not accept this invitation. Sign in with the email address it was sent to, or ask the workspace owner to send a fresh invitation.')
        setSubmitting(false)
        return
      }
      await refreshStaff()
      if (!cancelled) navigate('/app', { replace: true })
    }
    void acceptInvitation()
    return () => { cancelled = true }
  }, [authLoading, inviteId, session, refreshStaff, navigate])

  const handleSignUp = async (event: FormEvent) => {
    event.preventDefault()
    if (!inviteId || !/^[A-Za-z0-9_-]{32,256}$/.test(inviteId)) {
      setError('This invitation link is invalid. Ask the workspace owner to send a new invitation.')
      return
    }
    if (password.length < 8) {
      setError('Password must be at least 8 characters.')
      return
    }
    if (password !== confirmPassword) {
      setError('Passwords do not match.')
      return
    }
    if (!email.trim() || !fullName.trim()) {
      setError('Enter your name and the email address that received the invitation.')
      return
    }

    setSubmitting(true)
    setError(null)
    signupInProgressRef.current = true
    const { data, error: signUpError } = await supabase.auth.signUp({
      email: email.trim(),
      password,
      options: {
        data: { full_name: fullName.trim() },
        emailRedirectTo: `${window.location.origin}/auth/callback?token=${encodeURIComponent(inviteId)}`,
      },
    })

    if (signUpError) {
      signupInProgressRef.current = false
      setError(signUpError.message || 'We could not create your account. If you already have an account, sign in and reopen this invitation.')
      setSubmitting(false)
      return
    }

    if (!data.session) {
      signupInProgressRef.current = false
      setEmailSent(true)
      setSubmitting(false)
      return
    }

    signupInProgressRef.current = false
    acceptStartedRef.current = true
    let mfa: UserMfaRow | null
    try {
      mfa = await getUserMfa(data.session)
    } catch {
      setError('We could not verify your sign-in security state. Please retry before accepting this invitation.')
      setSubmitting(false)
      return
    }
    if (mfaRequired(mfa) && !isMfaVerified(data.session.user.id)) {
      navigate(`/login?mfa=1&redirect=${encodeURIComponent(`/join/${inviteId}`)}`, { replace: true })
      setSubmitting(false)
      return
    }
    acceptStartedRef.current = true
    const { error: acceptError } = await supabase.rpc('accept_invite', {
      p_token: inviteId,
      p_staff_name: fullName.trim(),
    })
    if (acceptError) {
      setError('Your account was created, but this invitation could not be accepted. Sign in with the invited email address and reopen the invitation, or ask the owner to resend it.')
      setSubmitting(false)
      return
    }
    await refreshStaff()
    navigate('/app', { replace: true })
  }

  if (authLoading || submitting) {
    return (
      <div className="min-h-screen flex items-center justify-center bg-[#F8F9FA] px-4">
        <div className="text-center">
          <div className="w-12 h-12 rounded-2xl avenize-gradient flex items-center justify-center mx-auto mb-4">
            <span className="text-white font-bold text-2xl">A</span>
          </div>
          <div className="w-8 h-8 border-2 border-[var(--av-primary,#4285F4)] border-t-transparent rounded-full animate-spin mx-auto" />
          <p className="text-sm text-black mt-4">Securing your invitation…</p>
        </div>
      </div>
    )
  }

  if (emailSent) {
    return (
      <div className="min-h-screen flex items-center justify-center bg-[#F8F9FA] px-4">
        <div className="w-full max-w-md bg-white rounded-2xl border border-black/[0.06] p-8 text-center space-y-5">
          <h1 className="text-2xl font-bold">Check your email</h1>
          <p className="text-sm text-black/70">We sent a confirmation link to <strong>{email.trim()}</strong>. Open it on this device to finish joining the workspace.</p>
          <p className="text-sm text-black/60">The invitation is accepted only after you confirm this account using the invited email address.</p>
          <Link to="/login" className="text-sm text-[var(--av-primary,#4285F4)] font-medium hover:underline">Back to sign in</Link>
        </div>
      </div>
    )
  }

  return (
    <div className="min-h-screen flex items-center justify-center bg-[#F8F9FA] px-4 py-8">
      <div className="w-full max-w-md bg-white rounded-2xl border border-black/[0.06] p-8 space-y-6">
        <div className="text-center">
          <div className="w-16 h-16 rounded-2xl avenize-gradient flex items-center justify-center mx-auto mb-4">
            <span className="text-white font-bold text-3xl">A</span>
          </div>
          <h1 className="text-2xl font-bold">Join a workspace</h1>
          <p className="text-sm text-black/60 mt-2">Use the email address that received this invitation. We verify the invitation after you sign in; no workspace details are exposed by the public link.</p>
        </div>

        {error && (
          <div role="alert" className="bg-[var(--av-danger-soft)] border border-[var(--av-danger)]/30 text-[var(--av-danger)] rounded-xl px-4 py-3 text-sm">
            {error}
          </div>
        )}

        <form onSubmit={handleSignUp} className="space-y-4">
          <div>
            <label htmlFor="invite-full-name" className="block text-sm font-medium text-black/70 mb-1.5">Full name</label>
            <input id="invite-full-name" required autoComplete="name" value={fullName} onChange={(event) => setFullName(event.target.value)} className="w-full rounded-xl border border-black/10 px-4 py-3 text-sm" />
          </div>
          <div>
            <label htmlFor="invite-email" className="block text-sm font-medium text-black/70 mb-1.5">Invited email address</label>
            <input id="invite-email" type="email" required autoComplete="email" value={email} onChange={(event) => setEmail(event.target.value)} className="w-full rounded-xl border border-black/10 px-4 py-3 text-sm" />
          </div>
          <div>
            <label htmlFor="invite-password" className="block text-sm font-medium text-black/70 mb-1.5">Password</label>
            <input id="invite-password" type={showPassword ? 'text' : 'password'} required minLength={8} autoComplete="new-password" value={password} onChange={(event) => setPassword(event.target.value)} className="w-full rounded-xl border border-black/10 px-4 py-3 text-sm" />
            <button type="button" onClick={() => setShowPassword((value) => !value)} className="text-xs text-[var(--av-primary,#4285F4)] mt-2">{showPassword ? 'Hide password' : 'Show password'}</button>
          </div>
          <div>
            <label htmlFor="invite-confirm-password" className="block text-sm font-medium text-black/70 mb-1.5">Confirm password</label>
            <input id="invite-confirm-password" type="password" required minLength={8} autoComplete="new-password" value={confirmPassword} onChange={(event) => setConfirmPassword(event.target.value)} className="w-full rounded-xl border border-black/10 px-4 py-3 text-sm" />
          </div>
          <button type="submit" disabled={!email.trim() || !fullName.trim() || !password || !confirmPassword} className="w-full rounded-xl avenize-gradient text-white py-3.5 text-sm font-semibold disabled:opacity-50">Create account & accept invitation</button>
        </form>

        <div className="border-t border-black/5 pt-4 text-center">
          <p className="text-sm text-black">Already have an account? <Link to={`/login?redirect=${encodeURIComponent(`/join/${inviteId || ''}`)}`} className="text-[var(--av-primary,#4285F4)] font-medium hover:underline">Sign in and accept invitation</Link></p>
        </div>
      </div>
    </div>
  )
}
