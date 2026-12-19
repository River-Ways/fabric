import { formatDate } from '../lib/format'
import { useEffect, useState, type FormEvent } from 'react'
import { useParams, Link, useNavigate } from 'react-router-dom'
import { supabase } from '../lib/supabase'
import { useAuth } from '../lib/AuthContext'
import { AvenizeMark } from '../components/AvenizeMark'
import { AvenizeMotif } from '../components/AvenizeMotif'

type InviteInfo = {
  business_id: string
  business_name: string
  role: string
  email: string
  invited_by_name?: string
  valid: boolean
  expires_at?: string
}

function inviteRoleWelcome(role: string): string {
  const normalized = role.toLowerCase()
  if (/(finance|account|bookkeep|payroll|billing)/.test(normalized)) {
    return 'Your focus is keeping money, records and financial work clear.'
  }
  if (/(sales|business development|growth|marketing)/.test(normalized)) {
    return 'Your focus is building customer relationships and moving opportunities forward.'
  }
  if (/(project|operation|delivery|production)/.test(normalized)) {
    return 'Your focus is coordinating work and keeping delivery on track.'
  }
  if (/(people|human resource|\bhr\b|recruit)/.test(normalized)) {
    return 'Your focus is supporting the people who make the work happen.'
  }
  if (/(support|service|customer success)/.test(normalized)) {
    return 'Your focus is helping customers get the support they need.'
  }
  return 'Your organization has set your role and access. avenize will bring the work you are allowed to use into view.'
}


export default function Join() {
  const { inviteId } = useParams()
  const navigate = useNavigate()
  const { refreshStaff } = useAuth()
  const [info, setInfo] = useState<InviteInfo | null>(null)
  const [loadingInfo, setLoadingInfo] = useState(true)
  const [fullName, setFullName] = useState('')
  const [password, setPassword] = useState('')
  const [confirmPassword, setConfirmPassword] = useState('')
  const [showPassword, setShowPassword] = useState(false)
  const [showConfirmPassword, setShowConfirmPassword] = useState(false)
  const [passwordError, setPasswordError] = useState<string | null>(null)
  const [error, setError] = useState<string | null>(null)
  const [submitting, setSubmitting] = useState(false)
  const [step, setStep] = useState<'review' | 'account' | 'success'>('review')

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
    if (!inviteId) return
    
    supabase.rpc('get_invite_info', { invite_id: inviteId }).then(({ data, error: rpcError }) => {
      if (rpcError || !data || data.length === 0) {
        setInfo(null)
      } else {
        const invite = data[0] as InviteInfo
        // Check if expired
        if (invite.expires_at && new Date(invite.expires_at) < new Date()) {
          setInfo({ ...invite, valid: false })
        } else {
          setInfo(invite)
        }
      }
      setLoadingInfo(false)
    })
  }, [inviteId])

  const handleSignUp = async (e: FormEvent) => {
    e.preventDefault()
    if (!inviteId || !info) return
    
    if (!validatePassword()) {
      setSubmitting(false)
      return
    }
    
    setSubmitting(true)
    setError(null)

    // Sign up new user
    const { data: authData, error: signUpError } = await supabase.auth.signUp({
      email: info.email,
      password,
      options: {
        data: { full_name: fullName },
        emailRedirectTo: `${window.location.origin}/auth/callback?token=${encodeURIComponent(inviteId)}`
      },
    })

    if (signUpError) {
      setError(signUpError.message)
      setSubmitting(false)
      return
    }

    if (!authData.session) {
      // The invite token is already carried in the email confirmation URL.
      // AuthCallback consumes it after the user's session is verified.
      setStep('success')
      setSubmitting(false)
      return
    }

    // No email confirmation - accept invite immediately
    const { error: rpcError } = await supabase.rpc('accept_invite', {
      p_token: inviteId,
      p_staff_name: fullName,
    })

    if (rpcError) {
      setError(rpcError.message)
      setSubmitting(false)
      return
    }

    // Refresh the canonical membership so RequireAuth sees the new staff row,
    // then enter the app via the router (no full-page reload).
    await refreshStaff()
    navigate('/app', { replace: true })
  }

  if (loadingInfo) {
    return (
      <div className="min-h-screen flex items-center justify-center bg-[var(--av-home-bg)]">
        <div className="text-center">
          <AvenizeMark size={42} aria-label="avenize" className="mx-auto mb-3 text-[var(--av-primary)]" />
          <AvenizeMotif variant="invite" className="mx-auto mb-4 max-h-20 max-w-[220px]" />
          <div className="w-8 h-8 border-2 border-[var(--av-primary)] border-t-transparent rounded-full animate-spin mx-auto" />
          <p className="text-sm text-[var(--av-text)] mt-4">Loading invitation...</p>
        </div>
      </div>
    )
  }

  if (!info?.valid) {
    return (
      <div className="min-h-screen flex items-center justify-center bg-[var(--av-home-bg)] px-4">
        <div className="w-full max-w-md bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] p-8 text-center space-y-6">
          <AvenizeMark size={34} aria-label="avenize" className="mx-auto text-[var(--av-primary)]" />
          <AvenizeMotif variant="invite" className="mx-auto max-h-16 max-w-[180px]" />
          <div className="w-20 h-20 rounded-full bg-[var(--av-danger-soft)] flex items-center justify-center mx-auto">
            <svg className="w-10 h-10 text-[var(--av-danger)]" fill="none" stroke="currentColor" viewBox="0 0 24 24">
              <path strokeLinecap="round" strokeLinejoin="round" strokeWidth={2} d="M18.364 18.364A9 9 0 005.636 5.636m12.728 12.728A9 9 0 015.636 5.636m12.728 12.728L5.636 5.636" />
            </svg>
          </div>
          <div>
            <h2 className="text-2xl font-bold">Invalid Invitation</h2>
            <p className="text-[var(--av-text-secondary)] mt-2">
              This invitation link has expired or has already been used.
            </p>
          </div>
          <div className="space-y-3">
            <Link 
              to="/signup" 
              className="block w-full px-6 py-3 rounded-xl bg-[var(--av-primary)] text-[var(--av-on-primary)] font-medium text-center"
            >
              Sign up for a new account
            </Link>
            <Link to="/login" className="block text-sm text-[var(--av-primary)] hover:underline">
              Already have an account? Sign in
            </Link>
          </div>
        </div>
      </div>
    )
  }

  if (step === 'success') {
    return (
      <div className="min-h-screen flex items-center justify-center bg-[var(--av-home-bg)] px-4">
        <div className="w-full max-w-md bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] p-8 text-center space-y-6">
          <div className="w-20 h-20 rounded-full bg-[var(--av-success-soft)] flex items-center justify-center mx-auto">
            <svg className="w-10 h-10 text-[var(--av-success)]" fill="none" stroke="currentColor" viewBox="0 0 24 24">
              <path strokeLinecap="round" strokeLinejoin="round" strokeWidth={2} d="M3 8l7.89 5.26a2 2 0 002.22 0L21 8M5 19h14a2 2 0 002-2V7a2 2 0 00-2-2H5a2 2 0 00-2 2v10a2 2 0 002 2z" />
            </svg>
          </div>
          <div>
            <h2 className="text-2xl font-bold">Check your email</h2>
            <p className="text-[var(--av-text-secondary)] mt-2">
              We sent a confirmation link to
            </p>
            <p className="font-semibold text-[var(--av-primary)] mt-1">{info.email}</p>
          </div>
          
          <div className="bg-[var(--av-primary-subtle)] rounded-2xl p-5 text-left">
            <p className="text-sm text-[var(--av-text-secondary)]">
              <strong>Next steps:</strong>
            </p>
            <ol className="text-sm text-[var(--av-text-secondary)] mt-3 space-y-2">
              <li className="flex gap-2">
                <span className="w-5 h-5 rounded-full bg-[var(--av-primary)] text-[var(--av-on-primary)] text-xs flex items-center justify-center flex-shrink-0">1</span>
                Click the confirmation link in your email
              </li>
              <li className="flex gap-2">
                <span className="w-5 h-5 rounded-full bg-[var(--av-primary)] text-[var(--av-on-primary)] text-xs flex items-center justify-center flex-shrink-0">2</span>
                You'll automatically join <strong>{info.business_name}</strong>
              </li>
            </ol>
          </div>

          <div className="pt-4 border-t border-[var(--av-border)]">
            <Link to="/login" className="text-sm text-[var(--av-primary)] hover:underline font-medium">
              ← Back to sign in
            </Link>
          </div>
        </div>
      </div>
    )
  }

  if (step === 'account') {
    return (
      <div className="min-h-screen flex items-center justify-center bg-[var(--av-home-bg)] px-4 py-8">
        <div className="w-full max-w-md bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] p-8 space-y-6">
          <div className="text-center">
            <AvenizeMark size={40} aria-label="avenize" className="mx-auto mb-3 text-[var(--av-primary)]" />
            <AvenizeMotif variant="invite" className="mx-auto mb-4 max-h-16 max-w-[200px]" />
            <p className="text-xs font-semibold uppercase tracking-[0.16em] text-[var(--av-primary)]">Your team is expecting you</p>
            <h2 className="mt-2 text-2xl font-semibold text-[var(--av-text)]">Create your account</h2>
            <p className="mt-2 text-sm text-[var(--av-text-secondary)]">
              You’re joining <span className="font-semibold text-[var(--av-text)]">{info.business_name}</span> as <span className="font-semibold capitalize text-[var(--av-text)]">{info.role}</span>.
            </p>
            <p className="mt-2 text-xs leading-5 text-[var(--av-text-muted)]">{inviteRoleWelcome(info.role)}</p>
          </div>

          {error && (
            <div className="bg-[var(--av-danger-soft)] border border-[var(--av-danger)]/30 text-[var(--av-danger)] rounded-xl px-4 py-3 text-sm">
              {error}
            </div>
          )}

          <form onSubmit={handleSignUp} className="space-y-4">
            <div>
              <label className="block text-sm font-medium text-[var(--av-text-secondary)] mb-1.5">Full Name *</label>
              <input
                required
                placeholder="Your full name"
                value={fullName}
                onChange={(e) => setFullName(e.target.value)}
                className="w-full rounded-xl border border-[var(--av-border)] px-4 py-3 text-sm focus:outline-none focus:ring-2 focus:ring-[var(--av-primary)]/30"
              />
            </div>
            <div>
              <label className="block text-sm font-medium text-[var(--av-text-secondary)] mb-1.5">Email</label>
              <input
                type="email"
                value={info.email}
                disabled
                className="w-full rounded-xl border border-[var(--av-border)] px-4 py-3 text-sm bg-[var(--av-surface-elevated)] text-[var(--av-text)]"
              />
            </div>
            <div>
              <label className="block text-sm font-medium text-[var(--av-text-secondary)] mb-1.5">Password *</label>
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
                  className="w-full rounded-xl border border-[var(--av-border)] px-4 py-3 pr-12 text-sm focus:outline-none focus:ring-2 focus:ring-[var(--av-primary)]/30"
                />
                <button
                  type="button"
                  onClick={() => setShowPassword(!showPassword)}
                  className="absolute right-3 top-1/2 -translate-y-1/2 text-[var(--av-text)] hover:text-[var(--av-text)]"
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
              <label className="block text-sm font-medium text-[var(--av-text-secondary)] mb-1.5">Confirm Password *</label>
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
                  className={`w-full rounded-xl border ${passwordError ? 'border-red-500' : 'border-[var(--av-border)]'} px-4 py-3 pr-12 text-sm focus:outline-none focus:ring-2 focus:ring-[var(--av-primary)]/30`}
                />
                <button
                  type="button"
                  onClick={() => setShowConfirmPassword(!showConfirmPassword)}
                  className="absolute right-3 top-1/2 -translate-y-1/2 text-[var(--av-text)] hover:text-[var(--av-text)]"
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
              className="w-full rounded-xl bg-[var(--av-primary)] text-[var(--av-on-primary)] py-3.5 text-sm font-semibold disabled:opacity-50"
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
              className="text-sm text-[var(--av-text)] hover:text-[var(--av-text)]"
            >
              ← Back to invitation
            </button>
          </div>

          <div className="pt-4 border-t border-[var(--av-border)] text-center">
            <p className="text-sm text-[var(--av-text)]">
              Already have an account?{' '}
              <Link to={`/login?invite=${encodeURIComponent(inviteId || '')}`} className="text-[var(--av-primary)] font-medium hover:underline">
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
    <div className="min-h-screen flex items-center justify-center bg-[var(--av-home-bg)] px-4 py-8">
      <div className="w-full max-w-md bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] p-8 space-y-6">
        {/* Header */}
        <div className="text-center">
          <AvenizeMark size={42} aria-label="avenize" className="mx-auto mb-3 text-[var(--av-primary)]" />
          <AvenizeMotif variant="invite" className="mx-auto mb-4 max-h-20 max-w-[220px]" />
          <p className="text-xs font-semibold uppercase tracking-[0.16em] text-[var(--av-primary)]">A place on your team</p>
          <h1 className="mt-2 text-2xl font-semibold text-[var(--av-text)]">Your team is expecting you.</h1>
          <p className="mt-2 text-sm text-[var(--av-text-secondary)]">Review your invitation and step into the work your team has prepared for you.</p>
        </div>

        {/* Invitation Card */}
        <div className="bg-[var(--av-primary-subtle)] rounded-2xl p-6 space-y-4">
          <div className="text-center">
            <p className="text-sm text-[var(--av-text-secondary)] mb-2">You’ve been invited to join</p>
            <h2 className="text-xl font-bold text-[var(--av-text)]">{info.business_name}</h2>
          </div>
          
          <div className="flex items-center justify-center gap-8 pt-4 border-t border-[var(--av-border)]">
            <div className="text-center">
              <p className="text-xs text-[var(--av-text)] uppercase tracking-wide mb-1">Role</p>
              <p className="font-semibold capitalize">{info.role}</p>
            </div>
            {info.invited_by_name && (
              <div className="text-center">
                <p className="text-xs text-[var(--av-text)] uppercase tracking-wide mb-1">Invited by</p>
                <p className="font-semibold">{info.invited_by_name}</p>
              </div>
            )}
          </div>

          {info.expires_at && (
            <p className="text-xs text-center text-[var(--av-text)]">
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
            onClick={() => setStep('account')}
            className="w-full rounded-xl bg-[var(--av-primary)] text-[var(--av-on-primary)] py-3.5 text-sm font-semibold"
          >
            Accept Invitation
          </button>
          
          <div className="text-center">
            <p className="text-sm text-[var(--av-text)]">
              Already have an account?{' '}
              <Link to={`/login?invite=${encodeURIComponent(inviteId || '')}`} className="text-[var(--av-primary)] font-medium hover:underline">
                Sign in
              </Link>
            </p>
          </div>
        </div>
      </div>
    </div>
  )
}
