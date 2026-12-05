import { useEffect, useState, type FormEvent } from 'react'
import { Link, useNavigate, useParams } from 'react-router-dom'
import type { Session } from '@supabase/supabase-js'
import { supabase } from '../lib/supabase'
import { useAuth } from '../lib/AuthContext'
import { getUserMfaStrict, mfaRequired } from '../lib/mfa'
import { inviteEmailMatches, inviteRoleAllowed, inviteRoleLabel, normalizeInviteInfo, type VerifiedInviteInfo } from '../lib/invitePresentation'

export default function Join() {
  const { inviteId } = useParams()
  const navigate = useNavigate()
  const { refreshStaff, session, loading: authLoading, signOut } = useAuth()
  const [email, setEmail] = useState('')
  const [fullName, setFullName] = useState('')
  const [password, setPassword] = useState('')
  const [confirmPassword, setConfirmPassword] = useState('')
  const [showPassword, setShowPassword] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const [submitting, setSubmitting] = useState(false)
  const [emailSent, setEmailSent] = useState(false)
  const [inviteInfo, setInviteInfo] = useState<VerifiedInviteInfo | null>(null)
  const [inviteInfoError, setInviteInfoError] = useState<string | null>(null)
  const [loadingInviteInfo, setLoadingInviteInfo] = useState(false)
  const [inviteRefresh, setInviteRefresh] = useState(0)

  const validInviteToken = !!inviteId && /^[A-Za-z0-9_-]{32,256}$/.test(inviteId)
  const inviteMatchesAccount = !!inviteInfo && inviteEmailMatches(inviteInfo, session?.user.email)

  // get_invite_info is authenticated-only. Do not reveal workspace name, role,
  // inviter or invited email to an anonymous bearer-link visitor.
  useEffect(() => {
    if (!validInviteToken || !inviteId || authLoading || !session?.user.id) {
      setInviteInfo(null)
      setInviteInfoError(null)
      setLoadingInviteInfo(false)
      return
    }

    let cancelled = false
    setLoadingInviteInfo(true)
    setInviteInfoError(null)

    const loadInvite = async () => {
      const { data, error: lookupError } = await supabase.rpc('get_invite_info', { invite_id: inviteId })
      if (lookupError) throw lookupError
      const normalized = normalizeInviteInfo(data)
      if (!normalized || !normalized.valid || !inviteRoleAllowed(normalized.role)) {
        if (!cancelled) {
          setInviteInfo(null)
          setInviteInfoError('This invitation is invalid, expired or has already been used. Ask the workspace owner for a new invitation.')
        }
        return
      }

      if (!cancelled) {
        setInviteInfo(normalized)
        setInviteInfoError(inviteEmailMatches(normalized, session.user.email)
          ? null
          : `This invitation was sent to ${normalized.email}. Sign out and use that email address to continue.`)
      }
    }

    void loadInvite()
      .catch((lookupError: unknown) => {
        if (!cancelled) {
          console.warn('Could not verify invitation details:', lookupError)
          setInviteInfo(null)
          setInviteInfoError('We could not verify this invitation. Check your connection and retry before accepting it.')
        }
      })
      .finally(() => {
        if (!cancelled) setLoadingInviteInfo(false)
      })

    return () => { cancelled = true }
  }, [inviteId, validInviteToken, session?.user.id, session?.user.email, authLoading, inviteRefresh])

  const acceptInvitation = async (activeSession: Session, staffName: string) => {
    if (!validInviteToken || !inviteId) {
      setError('This invitation link is invalid. Ask the workspace owner to send a new invitation.')
      return
    }

    setSubmitting(true)
    setError(null)
    try {
      // Revalidate the bearer token and invited email at the moment of use.
      // The database RPC independently enforces the same email boundary.
      const { data: inviteData, error: inviteLookupError } = await supabase.rpc('get_invite_info', { invite_id: inviteId })
      if (inviteLookupError) throw inviteLookupError
      const currentInvite = normalizeInviteInfo(inviteData)
      if (!currentInvite?.valid || !inviteRoleAllowed(currentInvite.role)) {
        setError('This invitation is invalid, expired or has already been used. Ask the workspace owner for a new invitation.')
        setSubmitting(false)
        return
      }
      if (!inviteEmailMatches(currentInvite, activeSession.user.email)) {
        setError(`This invitation was sent to ${currentInvite.email}. Sign out and use that email address to continue.`)
        setSubmitting(false)
        return
      }

      const mfa = await getUserMfaStrict(activeSession)
      if (mfaRequired(mfa)) {
        setSubmitting(false)
        navigate(`/login?mfa=1&redirect=${encodeURIComponent(`/join/${inviteId}`)}`, { replace: true })
        return
      }

      const { data: accepted, error: acceptError } = await supabase.rpc('accept_invite', {
        p_token: inviteId,
        p_staff_name: staffName,
      })
      if (acceptError) {
        if (/already a member/i.test(acceptError.message)) {
          await refreshStaff()
          navigate('/app', { replace: true })
          return
        }
        if (/email mismatch/i.test(acceptError.message)) {
          setError('This invitation belongs to a different email address. Sign out and use the invited account.')
        } else {
          setError('We could not accept this invitation. Retry or ask the workspace owner to send a fresh invitation.')
        }
        setSubmitting(false)
        return
      }

      const acceptedRows = Array.isArray(accepted) ? accepted : accepted ? [accepted] : []
      if (acceptedRows.length === 0) {
        setError('Avenize could not confirm that the invitation was accepted. Refresh and check your workspace before retrying.')
        setSubmitting(false)
        return
      }

      await refreshStaff()
      navigate('/app', { replace: true })
    } catch (acceptError) {
      console.warn('Invitation acceptance failed:', acceptError)
      setError('We could not complete invitation acceptance. Check your connection and retry.')
      setSubmitting(false)
    }
  }

  const handleSignUp = async (event: FormEvent) => {
    event.preventDefault()
    if (!validInviteToken || !inviteId) {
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
    const { data, error: signUpError } = await supabase.auth.signUp({
      email: email.trim(),
      password,
      options: {
        data: { full_name: fullName.trim() },
        emailRedirectTo: `${window.location.origin}/auth/callback?token=${encodeURIComponent(inviteId)}`,
      },
    })

    if (signUpError) {
      setError(signUpError.message || 'We could not create your account. If you already have an account, sign in and reopen this invitation.')
      setSubmitting(false)
      return
    }

    if (!data.session) {
      setEmailSent(true)
      setSubmitting(false)
      return
    }

    await acceptInvitation(data.session, fullName.trim())
  }

  if (authLoading || submitting) {
    return (
      <div className="min-h-screen flex items-center justify-center bg-[var(--av-bg,#F5F5F0)] px-4">
        <div className="text-center">
          <div className="w-12 h-12 rounded-2xl avenize-gradient flex items-center justify-center mx-auto mb-4">
            <span className="text-white font-bold text-2xl">A</span>
          </div>
          <div className="w-8 h-8 border-2 border-[var(--av-primary,#08070C)] border-t-transparent rounded-full animate-spin mx-auto" />
          <p className="text-sm text-black mt-4">Securing your invitation…</p>
        </div>
      </div>
    )
  }

  if (!validInviteToken) {
    return (
      <div className="min-h-screen flex items-center justify-center bg-[var(--av-bg,#F5F5F0)] px-4">
        <div className="w-full max-w-md bg-white rounded-2xl border border-black/[0.06] p-8 text-center space-y-4">
          <h1 className="text-2xl font-bold">Invitation link invalid</h1>
          <p className="text-sm text-black/60">Ask the workspace owner to send a new invitation link.</p>
          <Link to="/login" className="text-sm text-[var(--av-primary,#08070C)] font-medium hover:underline">Back to sign in</Link>
        </div>
      </div>
    )
  }

  if (emailSent) {
    return (
      <div className="min-h-screen flex items-center justify-center bg-[var(--av-bg,#F5F5F0)] px-4">
        <div className="w-full max-w-md bg-white rounded-2xl border border-black/[0.06] p-8 text-center space-y-5">
          <h1 className="text-2xl font-bold">Check your email</h1>
          <p className="text-sm text-black/70">We sent a confirmation link to <strong>{email.trim()}</strong>. Open it on this device to finish joining the workspace.</p>
          <p className="text-sm text-black/60">After confirming, you'll return here. Sign in with the invited email, review the verified workspace details and accept the invitation.</p>
          <Link to="/login" className="text-sm text-[var(--av-primary,#08070C)] font-medium hover:underline">Back to sign in</Link>
        </div>
      </div>
    )
  }

  return (
    <div className="min-h-screen flex items-center justify-center bg-[var(--av-bg,#F5F5F0)] px-4 py-8">
      <div className="w-full max-w-md bg-white rounded-2xl border border-black/[0.06] p-8 space-y-6">
        <div className="text-center">
          <div className="w-16 h-16 rounded-2xl avenize-gradient flex items-center justify-center mx-auto mb-4">
            <span className="text-white font-bold text-3xl">A</span>
          </div>
          <h1 className="text-2xl font-bold">Join a workspace</h1>
          <p className="text-sm text-black/60 mt-2">Use the email address that received this invitation. Workspace details are shown only after you sign in with the invited account.</p>
        </div>

        {error && (
          <div role="alert" className="bg-[var(--av-danger-soft)] border border-[var(--av-danger)]/30 text-[var(--av-danger)] rounded-xl px-4 py-3 text-sm">
            {error}
          </div>
        )}

        {session ? (
          <div className="space-y-4">
            <p className="text-sm text-black/70">You're signed in as <strong>{session.user.email}</strong>.</p>
            {loadingInviteInfo ? (
              <div role="status" className="rounded-xl border border-black/10 p-4 text-sm text-black/60">Verifying the invitation and workspace details…</div>
            ) : inviteMatchesAccount && inviteInfo ? (
              <div className="rounded-2xl border border-black/10 bg-[var(--av-bg,#F5F5F0)] p-4 space-y-3">
                <div>
                  <p className="text-xs uppercase tracking-wide text-black/50">Workspace</p>
                  <h2 className="mt-1 text-lg font-semibold text-black">{inviteInfo.businessName}</h2>
                </div>
                <div className="grid grid-cols-2 gap-3">
                  <div className="rounded-xl bg-white p-3">
                    <p className="text-xs text-black/50">Invited by</p>
                    <p className="mt-1 text-sm font-medium text-black">{inviteInfo.invitedByName}</p>
                  </div>
                  <div className="rounded-xl bg-white p-3">
                    <p className="text-xs text-black/50">Your role</p>
                    <p className="mt-1 text-sm font-medium text-black">{inviteRoleLabel(inviteInfo.role)}</p>
                  </div>
                </div>
                <p className="text-xs text-black/60">You'll enter this workspace with tools and actions allowed by your assigned role and the business's enabled capabilities. You do not need to create or configure a new business.</p>
                {inviteInfo.expiresAt && <p className="text-xs text-black/50">Invitation expires {new Date(inviteInfo.expiresAt).toLocaleString()}.</p>}
              </div>
            ) : (
              <div role="status" className="rounded-xl border border-black/10 p-4 text-sm text-black/60">
                {inviteInfoError || 'We could not verify this invitation for the signed-in account.'}
                <button type="button" onClick={() => setInviteRefresh((value) => value + 1)} className="block mt-3 text-sm font-semibold text-[var(--av-primary,#08070C)]">Retry verification</button>
              </div>
            )}

            {inviteMatchesAccount && inviteInfo ? (
              <button type="button" onClick={() => void acceptInvitation(session, String(session.user.user_metadata?.full_name || session.user.user_metadata?.name || session.user.email?.split('@')[0] || 'Avenize User'))} className="w-full rounded-xl avenize-gradient text-white py-3.5 text-sm font-semibold">Accept invitation & join workspace</button>
            ) : inviteInfoError?.includes('Sign out and use that email') ? (
              <button type="button" onClick={() => { void signOut(); navigate(`/login?redirect=${encodeURIComponent(`/join/${inviteId}`)}`, { replace: true }) }} className="w-full rounded-xl border border-black/10 py-3.5 text-sm font-semibold">Sign out and use invited email</button>
            ) : null}
          </div>
        ) : (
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
              <button type="button" onClick={() => setShowPassword((value) => !value)} className="text-xs text-[var(--av-primary,#08070C)] mt-2">{showPassword ? 'Hide password' : 'Show password'}</button>
            </div>
            <div>
              <label htmlFor="invite-confirm-password" className="block text-sm font-medium text-black/70 mb-1.5">Confirm password</label>
              <input id="invite-confirm-password" type="password" required minLength={8} autoComplete="new-password" value={confirmPassword} onChange={(event) => setConfirmPassword(event.target.value)} className="w-full rounded-xl border border-black/10 px-4 py-3 text-sm" />
            </div>
            <button type="submit" disabled={!email.trim() || !fullName.trim() || !password || !confirmPassword} className="w-full rounded-xl avenize-gradient text-white py-3.5 text-sm font-semibold disabled:opacity-50">Create account & continue</button>
          </form>
        )}

        {!session && (
          <div className="border-t border-black/5 pt-4 text-center">
            <p className="text-sm text-black">Already have an account? <Link to={`/login?redirect=${encodeURIComponent(`/join/${inviteId}`)}`} className="text-[var(--av-primary,#08070C)] font-medium hover:underline">Sign in and accept invitation</Link></p>
          </div>
        )}
      </div>
    </div>
  )
}
