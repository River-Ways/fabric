import { AvenizeMark } from '../components/AvenizeMark'
import { useState, useEffect, type FormEvent } from 'react'
import { Link, useNavigate, useSearchParams } from 'react-router-dom'
import { supabase } from '../lib/supabase'
import PasswordStrength from '../components/PasswordStrength'
import GoogleMark from '../components/GoogleMark'
import GitHubMark from '../components/GitHubMark'
import { Check, Brain, MessageSquare, Shield, Network } from 'lucide-react'
import { useLocale } from '../lib/LocaleContext'
import { captureAttribution, clearStoredAttribution, getStoredAttribution } from '../lib/attribution'
import { trackPageView } from '../lib/metaPixel'
import { trackSignupStarted } from '../lib/ga4'
import { useAuth } from '../lib/AuthContext'
import { createBusinessAndOwner, queueWorkspaceWelcomeEmail } from '../lib/onboarding'
import { consumePostAuthRedirect, rememberPostAuthRedirect } from '../lib/postAuthRedirect'
import SignupEntryChoice from '../components/SignupEntryChoice'

const FEATURES = [
  { icon: Brain, textKey: 'signupFeatureBrain', text: 'One system — CRM, finance, HR, projects, all connected' },
  { icon: MessageSquare, textKey: 'signupFeatureSimple', text: 'Simple by design — your team sees only what they need to act on' },
  { icon: Network, textKey: 'signupFeatureOrg', text: 'Set up teams and roles around the way your business works' },
  { icon: Shield, textKey: 'signupFeatureSecurity', text: 'Clear access controls and a record of important actions' },
]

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
    if (!parsed || typeof parsed !== 'object') return null
    return parsed
  } catch {
    return null
  }
}

export default function Signup() {
  const navigate = useNavigate()
  const [searchParams] = useSearchParams()
  const { session, membership, refreshStaff } = useAuth()
  const { translations } = useLocale()
  const tr = (key: string, fallback: string) => (translations as unknown as Record<string, string>)?.[key] || fallback
  const [step, setStep] = useState<'form' | 'success'>('form')
  const [entryChoiceDone, setEntryChoiceDone] = useState(false)
  const [businessName, setBusinessName] = useState('')
  const [fullName, setFullName] = useState('')
  const [email, setEmail] = useState('')
  const [password, setPassword] = useState('')
  const [confirmPassword, setConfirmPassword] = useState('')
  const [showPassword, setShowPassword] = useState(false)
  const [showConfirmPassword, setShowConfirmPassword] = useState(false)
  const [passwordError, setPasswordError] = useState<string | null>(null)
  const [confirmTouched, setConfirmTouched] = useState(false)
  const [preSignupContext] = useState<PreSignupContext | null>(() => readPreSignupContext())
  const [industry, setIndustry] = useState(() => preSignupContext?.industry ?? '')
  const [error, setError] = useState<string | null>(null)
  const [loading, setLoading] = useState(false)
  const [resending, setResending] = useState(false)
  const [resendMessage, setResendMessage] = useState<string | null>(null)

  useEffect(() => { captureAttribution(); trackPageView(); trackSignupStarted() }, [])

  const postAuthRedirect = searchParams.get('redirect')
  useEffect(() => { rememberPostAuthRedirect(postAuthRedirect) }, [postAuthRedirect])

  useEffect(() => {
    if (loading || step !== 'form' || error || !session) return
    if (membership === 'member' || membership === 'deactivated') navigate(membership === 'member' ? consumePostAuthRedirect('/app') : '/app', { replace: true })
    else if (membership === 'onboarding_required') navigate('/onboarding', { replace: true })
  }, [membership, session, loading, step, error, navigate])

  const validatePassword = (candidatePassword = password, candidateConfirm = confirmPassword) => {
    if (candidatePassword.length < 8) { setPasswordError('Password must be at least 8 characters'); return false }
    if (candidatePassword !== candidateConfirm) { setPasswordError('Passwords do not match'); return false }
    setPasswordError(null); return true
  }

  const passwordsMatch = confirmTouched && password.length >= 8 && confirmPassword.length > 0 && password === confirmPassword && !passwordError

  const handleOAuthSignIn = async (provider: 'google' | 'github') => {
    setError(null)
    const callbackReturn = postAuthRedirect ? `?returnTo=${encodeURIComponent(postAuthRedirect)}` : ''
    try {
      const { error: oauthError } = await supabase.auth.signInWithOAuth({
        provider,
        options: {
          redirectTo: `${window.location.origin}/auth/callback${callbackReturn}`,
          scopes: provider === 'github' ? 'read:user user:email' : undefined,
        },
      })
      if (oauthError) setError(oauthError.message)
    } catch (oauthFailure) {
      setError(oauthFailure instanceof Error ? oauthFailure.message : 'Could not reach the sign-in provider. Please try again.')
    }
  }

  const handleSubmit = async (e: FormEvent) => {
    e.preventDefault(); setConfirmTouched(true)
    if (!businessName.trim() || !fullName.trim()) { setError('Enter your business name and full name.'); return }
    if (!validatePassword()) return
    setLoading(true); setError(null)
    let authData: Awaited<ReturnType<typeof supabase.auth.signUp>>['data']
    const callbackReturn = postAuthRedirect ? `?returnTo=${encodeURIComponent(postAuthRedirect)}` : ''
    try {
      const result = await supabase.auth.signUp({
        email: email.trim(),
        password,
        options: {
          data: {
            full_name: fullName.trim(),
            business_name: businessName.trim(),
            industry,
            team_size: preSignupContext?.teamSize ?? null,
            first_win: preSignupContext?.firstWin ?? null,
            pre_signup_captured_at: preSignupContext?.capturedAt ?? null,
          },
          emailRedirectTo: `${window.location.origin}/auth/callback${callbackReturn}`,
        },
      })
      if (result.error) {
        setError(result.error.message || 'Could not create the account. Please try again.')
        setLoading(false)
        return
      }
      authData = result.data
    } catch (signUpFailure) {
      setError(signUpFailure instanceof Error ? signUpFailure.message : 'Could not reach the signup service. Check your connection and try again.')
      setLoading(false)
      return
    }
    try { window.localStorage.removeItem('avenize_pre_signup') } catch { /* best effort */ }
    if (!authData.session) { setStep('success'); setLoading(false); return }
    try {
      await createBusiness(authData.user?.email ?? email)
    } catch (setupFailure) {
      console.error('Signup completed, but workspace setup could not be confirmed:', setupFailure)
      setError(setupFailure instanceof Error
        ? `Your account was created, but workspace setup could not be confirmed: ${setupFailure.message}. Please sign in to continue.`
        : 'Your account was created, but workspace setup could not be confirmed. Please sign in to continue.')
      setLoading(false)
    }
  }

  const createBusiness = async (recipientEmail?: string) => {
    const result = await createBusinessAndOwner({ businessName: businessName.trim(), industry: industry || null, staffName: fullName.trim() })
    if (!result.ok) {
      if (result.reason === 'already_member') {
        const refreshedStaff = await refreshStaff()
        if (!refreshedStaff?.business_id) {
          setError('You already have a workspace, but we could not refresh your access. Sign in again to continue.')
          setLoading(false)
          return
        }
        navigate(consumePostAuthRedirect('/app'), { replace: true })
        return
      }
      setError(result.reason === 'unavailable' ? 'The business creation service is not yet configured on this deployment. Please contact support.' : result.message || 'Failed to create business. Please contact support.'); setLoading(false); return
    }
    void queueWorkspaceWelcomeEmail({
      businessId: result.businessId,
      recipient: recipientEmail ?? session?.user.email,
      name: fullName,
      businessName,
    })

    const resolved = await refreshStaff()
    if (!resolved?.business_id) {
      setError('Your workspace was created, but we could not confirm your membership yet. Refresh this page or sign in again; do not create another workspace.')
      setLoading(false)
      return
    }
    {
      const attribution = getStoredAttribution()
      if (attribution) {
        const last = attribution.lastTouch
        try {
          const contentUrl = last.landingPath ? new URL(last.landingPath, window.location.origin).toString() : null
          const { error: attributionError } = await supabase.rpc('record_discovery_referral', {
            p_business_id: resolved.business_id,
            p_source: last.source,
            p_medium: last.medium,
            p_campaign: last.campaign,
            p_content_url: contentUrl,
            p_referrer: last.referrer,
            p_landing_path: last.landingPath,
            p_entity_type: 'business',
            p_entity_id: resolved.business_id,
          })
          if (!attributionError) clearStoredAttribution()
        } catch (attributionFailure) {
          console.warn('Business setup succeeded, but signup attribution could not be recorded:', attributionFailure)
        }
      }
      navigate(consumePostAuthRedirect('/app'), { replace: true }); return
    }
  }

  const handleResendEmail = async () => {
    if (!email.trim()) return
    setResending(true)
    setResendMessage(null)
    try {
      const callbackReturn = postAuthRedirect ? `?returnTo=${encodeURIComponent(postAuthRedirect)}` : ''
      const { error: resendError } = await supabase.auth.resend({
        type: 'signup',
        email: email.trim(),
        options: { emailRedirectTo: `${window.location.origin}/auth/callback${callbackReturn}` },
      })
      if (resendError) throw resendError
      setResendMessage('A new confirmation link has been sent. Use the latest email to finish setting up your workspace.')
    } catch (resendFailure) {
      console.error('Signup confirmation email could not be resent:', resendFailure)
      setResendMessage(resendFailure instanceof Error
        ? resendFailure.message
        : 'We could not resend the confirmation email. Check your connection and try again.')
    } finally {
      setResending(false)
    }
  }

  if (step !== 'success' && !entryChoiceDone) {
    return <SignupEntryChoice onCreateWorkspace={() => setEntryChoiceDone(true)} />
  }

  if (step === 'success') return (
    <div className="av-auth-success min-h-screen flex items-center justify-center bg-[var(--av-surface-2)] px-4"><div className="w-full max-w-md bg-white rounded-2xl shadow-xl shadow-blue-900/5 p-8 text-center space-y-6"><div className="flex justify-center"><div className="w-16 h-16 rounded-full bg-[var(--av-success-soft)] flex items-center justify-center"><Check className="w-8 h-8 text-[var(--av-success)]" /></div></div><div><h2 className="text-2xl font-bold text-black">{tr('checkEmail', 'Check your email')}</h2><p className="text-sm text-black mt-2">{tr('confirmationSent', 'We sent a confirmation link to')}</p><p className="font-semibold text-[var(--av-primary)] mt-1">{email}</p></div><div className="bg-[var(--av-primary-subtle)] rounded-xl p-5 text-left space-y-3"><p className="text-sm font-medium text-black">{tr('nextSteps', 'Next steps:')}</p><ol className="text-sm text-black space-y-2">{[tr('stepClickLink', 'Click the confirmation link in your email'), tr('stepBusinessSetup', `Your business "${businessName}" will be set up`), tr('stepStartUsing', 'Start using Avenize with your team')].map((stepText, i) => <li key={i} className="flex items-center gap-3"><span className="w-5 h-5 rounded-full bg-[var(--av-primary)] text-white text-xs flex items-center justify-center flex-shrink-0">{i + 1}</span>{stepText}</li>)}</ol></div><div className="space-y-2"><p className="text-xs text-black">{tr('noEmail', "Didn't receive the email? Check your spam folder.")}</p>{resendMessage && <p role="status" className="text-xs text-black/70">{resendMessage}</p>}<button onClick={() => void handleResendEmail()} disabled={resending} className="text-sm text-[var(--av-primary)] hover:underline font-medium disabled:opacity-50">{resending ? 'Sending…' : tr('resendEmail', 'Resend confirmation email')}</button></div><Link to="/login" className="text-sm text-black font-medium flex items-center justify-center gap-1 pt-4 border-t border-white">← {tr('backToSignin', 'Back to sign in')}</Link></div></div>
  )

  return (
    <div data-avenize-surface="auth-signup" data-avenize-perspective="see-understand-decide-act-learn-improve" className="av-auth-page min-h-screen flex">
      <div className="hidden lg:flex lg:w-1/2 bg-[var(--av-primary)] p-12 flex-col justify-between relative overflow-hidden"><img src="https://images.pexels.com/photos/30677714/pexels-photo-30677714.jpeg?auto=compress&cs=tinysrgb&w=1400" alt="" aria-hidden="true" loading="lazy" decoding="async" className="absolute inset-0 h-full w-full object-cover opacity-40" /><div className="absolute inset-0 bg-black/45" aria-hidden="true" /><div className="relative z-10 flex items-center gap-3"><AvenizeMark size={48} aria-label="Avenize" className="text-white" /><span className="text-2xl font-bold text-white">Avenize</span></div><div className="relative z-10 space-y-8"><div className="space-y-4"><h1 className="text-4xl font-bold text-white leading-tight">{tr('signupHeadline', 'Your business is connected. Now make it clear.')}</h1><p className="text-xl text-white/80">{tr('signupSubheadline', 'See what matters, understand what is connected, and move the business forward.')}</p></div><div className="space-y-4">{FEATURES.map((feature, i) => <div key={i} className="flex items-center gap-4 text-white/90"><div className="w-10 h-10 rounded-lg bg-white backdrop-blur flex items-center justify-center flex-shrink-0"><feature.icon size={20} /></div><span className="text-lg">{tr(feature.textKey, feature.text)}</span></div>)}</div><div className="pt-8 border-t border-white/10"><p className="text-white/80 text-sm">{tr('signupTrustLine', 'Set up your business, invite your team, and run your first workflow — all in one place.')}</p></div></div><div className="relative z-10 text-white/80 text-sm">© 2026 Avenize. {tr('signupBrandLine', 'Built for doers who want better results.')}</div></div>
      <div className="flex-1 flex items-center justify-center p-8 bg-white/50"><div className="w-full max-w-md space-y-8"><div className="lg:hidden text-center"><div className="inline-flex items-center gap-2 mb-4"><AvenizeMark size={40} aria-label="Avenize" className="text-[var(--av-primary)]" /><span className="text-xl font-bold text-black">Avenize</span></div></div><div className="text-center lg:text-left"><h2 className="text-2xl font-bold text-black">{tr('signupFormTitle', 'Set up your business')}</h2><p className="text-black mt-1">{tr('signupFormSubtitle', 'Create your workspace and invite your team')}</p>{preSignupContext && <p className="mt-2 text-xs font-medium text-[var(--av-primary)]">Your starting point is saved — we’ll use it to shape your setup.</p>}</div><div className="space-y-3"><button onClick={() => handleOAuthSignIn('google')} className="w-full flex items-center justify-center gap-3 rounded-xl bg-white py-3 px-4 text-sm font-medium text-black hover:bg-black/5 transition shadow-sm"><GoogleMark size={20} />Continue with Google</button><button onClick={() => handleOAuthSignIn('github')} className="w-full flex items-center justify-center gap-3 rounded-xl bg-white py-3 px-4 text-sm font-medium text-black hover:bg-black/5 transition shadow-sm"><GitHubMark size={20} />Continue with GitHub</button></div><div className="relative"><div className="absolute inset-0 flex items-center"><div className="w-full border-t border-[var(--av-border)]" /></div><div className="relative flex justify-center"><span className="bg-white px-4 text-sm text-black">{tr('or', 'or')}</span></div></div>
        <form onSubmit={handleSubmit} className="space-y-5">{error && <div role="alert" className="av-state-error bg-[var(--av-danger-soft)] border border-[var(--av-danger)]/30 text-[var(--av-danger)] rounded-xl px-4 py-3 text-sm">{error}{/already registered|already exists|user already|email.*registered/i.test(error) && <> <Link to="/login" className="font-semibold underline">Sign in</Link></>}</div>}<div className="space-y-4">
          <div><label className="block text-sm font-medium text-black mb-1.5">{tr('businessName', 'Business Name')} <span className="text-[var(--av-danger)]">*</span></label><input required placeholder={tr('businessNamePlaceholder', 'Acme Nigeria Ltd')} value={businessName} onChange={e => setBusinessName(e.target.value)} className="w-full rounded-xl border border-[var(--av-border)] px-4 py-3 text-sm focus:outline-none focus:ring-2 focus:ring-[var(--av-primary)]/20 focus:border-[var(--av-primary)] transition" /></div>
          <div><label htmlFor="industry" className="block text-sm font-medium text-black mb-1.5">{tr('industry', 'Industry')} <span className="text-black font-normal">({tr('optional', 'optional')})</span></label><select id="industry" name="industry" aria-label={tr('industry', 'Industry')} value={industry} onChange={e => setIndustry(e.target.value)} className="w-full rounded-xl border border-[var(--av-border)] px-4 py-3 text-sm focus:outline-none focus:ring-2 focus:ring-[var(--av-primary)]/20 focus:border-[var(--av-primary)] transition bg-white"><option value="">{tr('selectIndustry', 'Select an industry')}</option><option value="construction">{tr('industryConstruction', 'Construction')}</option><option value="real_estate">{tr('industryRealEstate', 'Real Estate')}</option><option value="manufacturing">{tr('industryManufacturing', 'Manufacturing')}</option><option value="retail">{tr('industryRetail', 'Retail')}</option><option value="services">{tr('industryServices', 'Professional Services')}</option><option value="other">{tr('other', 'Other')}</option></select></div>
          <div><label className="block text-sm font-medium text-black mb-1.5">{tr('fullName', 'Full Name')} <span className="text-[var(--av-danger)]">*</span></label><input id="full_name" name="full_name" autoComplete="name" required placeholder={tr('fullNamePlaceholder', 'Chinedu Okonkwo')} value={fullName} onChange={e => setFullName(e.target.value)} className="w-full rounded-xl border border-[var(--av-border)] px-4 py-3 text-sm focus:outline-none focus:ring-2 focus:ring-[var(--av-primary)]/20 focus:border-[var(--av-primary)] transition" /></div>
          <div><label className="block text-sm font-medium text-black mb-1.5">{tr('workEmail', 'Work Email')} <span className="text-[var(--av-danger)]">*</span></label><input type="email" autoComplete="email" required placeholder={tr('emailPlaceholder', 'you@company.com')} value={email} onChange={e => setEmail(e.target.value)} className="w-full rounded-xl border border-[var(--av-border)] px-4 py-3 text-sm focus:outline-none focus:ring-2 focus:ring-[var(--av-primary)]/20 focus:border-[var(--av-primary)] transition" /></div>
          <div><label className="block text-sm font-medium text-black mb-1.5">{tr('password', 'Password')} <span className="text-[var(--av-danger)]">*</span></label><div className="relative"><input type={showPassword ? 'text' : 'password'} required minLength={8} autoComplete="new-password" placeholder={tr('passwordPlaceholder', 'Min. 8 characters')} value={password} onChange={e => { const next = e.target.value; setPassword(next); if (confirmTouched) validatePassword(next, confirmPassword) }} className="w-full rounded-xl border border-[var(--av-border)] px-4 py-3 pr-12 text-sm focus:outline-none focus:ring-2 focus:ring-[var(--av-primary)]/20 focus:border-[var(--av-primary)] transition" /><button type="button" onClick={() => setShowPassword(v => !v)} className="absolute right-3 top-1/2 -translate-y-1/2 min-h-11 min-w-11 flex items-center justify-center text-black" aria-label={showPassword ? 'Hide password' : 'Show password'}>{showPassword ? '◉' : '◌'}</button></div><div className="mt-2"><PasswordStrength password={password} /></div></div>
          <div><label className="block text-sm font-medium text-black mb-1.5">Confirm Password <span className="text-[var(--av-danger)]">*</span></label><div className="relative"><input type={showConfirmPassword ? 'text' : 'password'} required autoComplete="new-password" placeholder="Re-enter your password" value={confirmPassword} onBlur={() => { setConfirmTouched(true); validatePassword(password, confirmPassword) }} onChange={e => { const next = e.target.value; setConfirmPassword(next); setConfirmTouched(true); validatePassword(password, next) }} className={`w-full rounded-xl border ${passwordError ? 'border-[var(--av-danger)] bg-[var(--av-danger-soft)]' : passwordsMatch ? 'border-[var(--av-success)]' : 'border-[var(--av-border)]'} px-4 py-3 pr-12 text-sm focus:outline-none focus:ring-2 focus:ring-[var(--av-primary)]/20 focus:border-[var(--av-primary)] transition`} /><button type="button" onClick={() => setShowConfirmPassword(v => !v)} className="absolute right-3 top-1/2 -translate-y-1/2 min-h-11 min-w-11 flex items-center justify-center text-black" aria-label={showConfirmPassword ? 'Hide confirmation password' : 'Show confirmation password'}>{showConfirmPassword ? '◉' : '◌'}</button></div>{passwordError ? <p className="text-xs text-[var(--av-danger)] mt-1.5">{passwordError}</p> : passwordsMatch ? <p className="text-xs text-[var(--av-success)] mt-1.5">✓ Passwords match</p> : null}</div>
        </div><button type="submit" aria-busy={loading} disabled={loading || !businessName.trim() || !fullName.trim() || !email || !password || !confirmPassword} className="w-full rounded-xl bg-[var(--av-primary)] text-white py-3.5 text-sm font-semibold hover:bg-[var(--av-primary-hover)] transition disabled:opacity-50 disabled:cursor-not-allowed shadow-lg shadow-[var(--av-shadow-lg)]">{loading ? <span className="av-loading-structure flex items-center justify-center gap-2" aria-hidden="true"><svg className="animate-spin h-4 w-4" fill="none" viewBox="0 0 24 24"><circle className="opacity-25" cx="12" cy="12" r="10" stroke="currentColor" strokeWidth="4"/><path className="opacity-75" fill="currentColor" d="M4 12a8 8 0 018-8V0C5.373 0 0 5.373 0 12h4z"/></svg>Setting up...</span> : 'Create my workspace'}</button><p className="text-xs text-center text-black">By signing up, you agree to our <a href="/terms" className="text-[var(--av-primary)] hover:underline">Terms</a> and <a href="/privacy" className="text-[var(--av-primary)] hover:underline">Privacy Policy</a></p></form><div className="text-center pt-4 border-t border-white"><p className="text-sm text-black">Already have an account? <Link to="/login" className="text-[var(--av-primary)] font-medium hover:underline">Sign in</Link></p></div></div></div>
    </div>
  )
}