import { AvenizeMark } from '../components/AvenizeMark'
import { useEffect, useRef, useState } from 'react'
import { useNavigate, useSearchParams } from 'react-router-dom'
import { supabase } from '../lib/supabase'
import { useAuth } from '../lib/AuthContext'
import { resolvePostLoginDestination } from '../lib/loginRedirect'
import { createBusinessAndOwner } from '../lib/onboarding'
import { clearOnboardingDraft, readOnboardingDraft, saveOnboardingDraft } from '../lib/onboardingDraft'
import { clearPreSignupContext, readPreSignupContext } from '../lib/preSignupContext'
import { getFirstWinGuide, type FirstWinKey } from '../lib/firstWinGuide'
import { consumePostAuthRedirect } from '../lib/postAuthRedirect'
import { logUsageEvent } from '../lib/useUsageTracking'
import { logPlatformActivity } from '../lib/riverwaysActivity'
import { isSchemaAvailable, markSchemaUnavailable, isPermanentSchemaError } from '../lib/schemaAvailability'
import { TOOLS, type ToolKey } from '../lib/useToolAccess'
import {
  Building2, Users, Wrench, TrendingUp, ArrowRight, Check, Loader2, Palette
} from 'lucide-react'

// Professional brand colors - hardcoded for reliability
const BRAND_COLORS = [
  { id: 'midnight', name: 'Midnight', hex: '#111827', previewBg: '#1F2937', previewText: '#FFFFFF' },
  { id: 'slate', name: 'Slate', hex: '#0f172a', previewBg: '#1e293b', previewText: '#FFFFFF' },
  { id: 'cloud', name: 'Cloud', hex: '#FFFFFF', previewBg: '#F3F4F6', previewText: '#111827' },
]

// Shared brand tokens — routed through the --av-* design system so the public
// site → onboarding → app share ONE palette that also passes the design
// constitution gate.
const BRAND = {
  primary: 'var(--av-primary)',
  primaryHover: 'var(--av-primary-hover)',
  primarySoft: 'var(--av-primary-soft)',
  gradient: 'var(--av-gradient)',
  surface: 'var(--av-home-bg)',
  text: 'var(--av-text)',
  textSecondary: 'var(--av-text-secondary)',
  textMuted: 'var(--av-text-muted)',
  border: 'var(--av-border)',
  success: 'var(--av-success)',
  successSoft: 'var(--av-success-soft)',
}

const STEPS = [
  {
    icon: Building2,
    title: 'Your Business',
    description: 'Set up your company details',
  },
  {
    icon: Users,
    title: 'Your Profile',
    description: 'Tell us about yourself',
  },
  {
    icon: Palette,
    title: 'Your Theme',
    description: 'Choose your look',
  },
  {
    icon: TrendingUp,
    title: 'Your Industry',
    description: 'How you work',
  },
  {
    icon: Wrench,
    title: 'What You Do',
    description: 'Pick your tools',
  },
  {
    icon: Check,
    title: 'Ready to Go',
    description: "You're all set!",
  },
]

// Tools a brand-new business can choose to surface in their workspace. We show
// the high-value capabilities (not the settings/admin ones — those are always
// available). Selection here is advisory: it curates the sidebar/dashboard,
// it never grants access (entitlement + role remain the real gates).
const SELECTABLE_TOOLS = TOOLS.filter((t) =>
  ['crm', 'projects', 'finance', 'inventory', 'people', 'tasks', 'calendar',
   'meetings', 'campaigns', 'social', 'reports', 'chat', 'tickets',
   'knowledge', 'time-tracking', 'approvals'].includes(t.key),
)

// Sensible defaults per industry — a starting point the user can revise later.
const INDUSTRY_DEFAULT_TOOLS: Record<string, ToolKey[]> = {
  construction: ['projects', 'inventory', 'tasks', 'time-tracking', 'people', 'finance', 'calendar'],
  real_estate: ['crm', 'projects', 'finance', 'people', 'tasks', 'calendar'],
  manufacturing: ['inventory', 'projects', 'finance', 'tasks', 'people', 'reports'],
  retail: ['inventory', 'crm', 'finance', 'people', 'tasks'],
  services: ['crm', 'projects', 'tasks', 'time-tracking', 'finance', 'people', 'calendar'],
  other: ['crm', 'tasks', 'people', 'finance', 'calendar'],
}

const INDUSTRIES = [
  { id: 'construction', name: 'Construction', emoji: '🏗️' },
  { id: 'real_estate', name: 'Real Estate', emoji: '🏠' },
  { id: 'manufacturing', name: 'Manufacturing', emoji: '🏭' },
  { id: 'retail', name: 'Retail', emoji: '🛒' },
  { id: 'services', name: 'Professional Services', emoji: '💼' },
  { id: 'other', name: 'Other', emoji: '📋' },
]

const FIRST_WIN_OPTIONS: Array<{ id: FirstWinKey; title: string; description: string }> = [
  { id: 'visibility', title: 'Understand what is happening', description: 'See the activity and work that needs your attention.' },
  { id: 'sales', title: 'Grow customer relationships', description: 'Keep prospects, customers and follow-ups organized.' },
  { id: 'operations', title: 'Deliver work reliably', description: 'Coordinate tasks, ownership and day-to-day execution.' },
  { id: 'finance', title: 'Get clearer on money', description: 'Review invoices, payments and financial activity.' },
  { id: 'people', title: 'Bring the team together', description: 'Clarify roles, responsibilities and collaboration.' },
]

function teamSizeLabel(value?: string | null): string | null {
  if (!value) return null
  return value === '1-5' ? '1–5 people' : value === '6-15' ? '6–15 people' : value === '16-30' ? '16–30 people' : value === '31-75' ? '31–75 people' : value === '76+' ? '76+ people' : value
}

function firstWinLabel(value?: string | null): string | null {
  if (!value) return null
  const labels: Record<string, string> = {
    visibility: 'Know what is happening',
    sales: 'Capture and convert demand',
    operations: 'Keep work moving',
    finance: 'See money clearly',
    people: 'Organize the team',
  }
  return labels[value] ?? value
}

export default function Onboarding() {
  const navigate = useNavigate()
  const [searchParams] = useSearchParams()
  const { session, refreshStaff, signOut } = useAuth()
  const [postSetupDestination] = useState(() => {
    const returnTo = searchParams.get('returnTo') ?? consumePostAuthRedirect('/app')
    return resolvePostLoginDestination(returnTo, 'member')
  })
  const [step, setStep] = useState(0)
  const [error, setError] = useState<string | null>(null)
  const [loading, setLoading] = useState(false)

  // Onboarding-start timestamp for the #14 completion telemetry (duration).
  const startedAtRef = useRef<number>(Date.now())

  // Routing is owned by OnboardingGate (which reads AuthContext's canonical
  // membership state): this component only renders for `onboarding_required`.
  // No local staff lookups — a transient or errored read must never decide
  // whether an already-onboarded user sees the wizard.

  // Form data
  const preSignupContext = readPreSignupContext()
  const metadataBusinessName = session?.user.user_metadata?.business_name as string | undefined
  const metadataFullName = (session?.user.user_metadata?.full_name as string | undefined) ?? (session?.user.user_metadata?.name as string | undefined)
  const metadataIndustry = session?.user.user_metadata?.industry as string | undefined
  const metadataTeamSize = session?.user.user_metadata?.team_size as string | undefined
  const metadataFirstWin = session?.user.user_metadata?.first_win as string | undefined
  const initialIndustry = metadataIndustry || preSignupContext?.industry || ''
  const initialTeamSize = metadataTeamSize || preSignupContext?.teamSize || null
  const initialFirstWin = getFirstWinGuide(metadataFirstWin || preSignupContext?.firstWin)?.key ?? ''

  const [businessName, setBusinessName] = useState(metadataBusinessName || preSignupContext?.businessName || '')
  const [fullName, setFullName] = useState(metadataFullName || preSignupContext?.fullName || '')
  const [jobTitle, setJobTitle] = useState(() => (session?.user.user_metadata?.job_title as string | undefined) ?? '')
  const [industry, setIndustry] = useState(initialIndustry)
  const [teamSize] = useState(initialTeamSize)
  const [firstWin, setFirstWin] = useState<FirstWinKey | ''>(initialFirstWin)
  const [selectedColor, setSelectedColor] = useState<typeof BRAND_COLORS[0] | null>(null)
  // Tools the user chose to surface in their workspace. Seeded with sensible
  // industry defaults once they pick an industry (step 4); the user can toggle
  // on the tools step (step 3). Persisted after business creation succeeds.
  const [selectedTools, setSelectedToolsState] = useState<ToolKey[]>(() => INDUSTRY_DEFAULT_TOOLS[initialIndustry] || [])

  // Resume the same user's setup after refresh, browser close or an OAuth
  // callback. Drafts are account-scoped and contain no passwords/tokens.
  const onboardingUserId = session?.user.id ?? null
  const [draftOwner, setDraftOwner] = useState<string | null>(null)

  useEffect(() => {
    if (!onboardingUserId) {
      setDraftOwner(null)
      return
    }

    const draft = readOnboardingDraft(onboardingUserId)
    if (draft) {
      setStep(draft.step)
      setBusinessName(draft.businessName)
      if (draft.fullName) setFullName(draft.fullName)
      setJobTitle(draft.jobTitle)
      setIndustry(draft.industry || initialIndustry)
      setFirstWin(draft.firstWin === undefined ? initialFirstWin : draft.firstWin ?? '')
      setSelectedColor(draft.selectedColorId
        ? BRAND_COLORS.find((color) => color.id === draft.selectedColorId) ?? null
        : null)
      setSelectedToolsState(draft.selectedTools.length
        ? draft.selectedTools as ToolKey[]
        : INDUSTRY_DEFAULT_TOOLS[draft.industry || initialIndustry] || [])
    }
    setDraftOwner(onboardingUserId)
  // The draft is loaded once for each authenticated identity. Later edits are
  // handled by the persistence effect below.
  // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [onboardingUserId])

  useEffect(() => {
    if (!onboardingUserId || draftOwner !== onboardingUserId) return
    saveOnboardingDraft(onboardingUserId, {
      step,
      businessName,
      fullName,
      jobTitle,
      industry,
      firstWin: firstWin || null,
      selectedColorId: selectedColor ? selectedColor.id as 'midnight' | 'slate' | 'cloud' : null,
      selectedTools,
    })
  }, [onboardingUserId, draftOwner, step, businessName, fullName, jobTitle, industry, firstWin, selectedColor, selectedTools])

  const handleNext = async () => {
    if (step === 0 && !businessName.trim()) {
      setError('Please enter your business name')
      return
    }
    if (step === 1 && !fullName.trim()) {
      setError('Please enter your name')
      return
    }
    if (step === 2 && !selectedColor) {
      setError('Please select a color theme')
      return
    }
    if (step === 3 && !industry) {
      setError('Please select your industry')
      return
    }

    setError(null)

    // When the user picks an industry (step 3) and advances, refresh the
    // selection with sensible defaults only if no explicit tools were selected.
    if (step === 3 && industry && selectedTools.length === 0) {
      setSelectedToolsState(INDUSTRY_DEFAULT_TOOLS[industry] || INDUSTRY_DEFAULT_TOOLS.other)
    }

    if (step < 5) {
      setStep(step + 1)
    } else {
      await completeSetup()
    }
  }

  const completeSetup = async () => {
    // The SECURITY DEFINER RPC is granted only to `authenticated` and keys
    // every write off auth.uid(). If the session isn't restored into the
    // client yet (getSession() still pending) or has expired, this call goes
    // out as `anon` -> the function 404s (no anon grant) or inserts with
    // user_id = NULL. Bail before firing it. (This mirrors the guard the
    // useEffect above already uses for the staff-status check.)
    if (!session?.user.id) {
      setError('Your session has expired. Please log in again to continue.')
      navigate('/login', { replace: true })
      return
    }

    setLoading(true)
    setError(null)

    try {
      // Keep the final onboarding choices authoritative while preserving the
      // discovery context that arrived before signup. user_metadata is not used
      // for authorization; this is only product personalization/provenance.
      await supabase.auth.updateUser({
        data: {
          industry: industry || null,
          team_size: teamSize,
          first_win: firstWin || null,
          pre_signup_captured_at: preSignupContext?.capturedAt ?? null,
        },
      })

      // The SECURITY DEFINER RPC is the single authoritative onboarding path
      // (migration 074 blocks direct business/staff inserts). The canonical
      // contract — signature, drift fallback, result shape — is owned by
      // src/lib/onboarding.ts.
      const result = await createBusinessAndOwner({
        businessName,
        industry,
        staffName: fullName,
        jobTitle: jobTitle.trim() || null,
      })

      if (!result.ok) {
        // The user may already have a business (e.g. a prior partial
        // onboarding). The RPC raises 'User already belongs to a business' in
        // that case — correct recovery is to refresh the authoritative staff
        // record and go to the app, NOT to attempt direct inserts (RLS denies
        // those by design post-074) and show a misleading error.
        if (result.reason === 'already_member') {
          clearOnboardingDraft(onboardingUserId)
          clearPreSignupContext()
          await refreshStaff()
          navigate(postSetupDestination, { replace: true })
          return
        }
        if (result.reason === 'unavailable') {
          setError('Your account is set up, but the business creation service is not yet configured on this deployment. Please contact support.')
        } else {
          setError(result.message || 'Setup failed. Please try again.')
        }
        return
      }

      const businessId = result.businessId

      logPlatformActivity('onboarding.completed', {
        feature: 'onboarding',
        businessId,
        result: 'completed',
        payload: { industry, teamSize, firstWin },
      })

      if (selectedColor) {
        try {
          localStorage.setItem(`avenize_theme_preset:${session.user.id}`, selectedColor.id)
        } catch {
          // Local appearance preference is optional and must not block setup.
        }
      }
      // Persist the workspace tool selection (best-effort — if the table is
      // missing on this deployment, the cache + show-all default keep things
      // working). Done before redirect so the app mounts with the curation.
      if (selectedTools.length > 0 && session.user.id) {
        try {
          if (isSchemaAvailable('user_workspace_selections')) {
            const { error: selectionError } = await supabase
              .from('user_workspace_selections')
              .upsert(
                {
                  user_id: session.user.id,
                  business_id: businessId,
                  selected_tools: selectedTools,
                  selection_completed: true,
                },
                { onConflict: 'user_id' },
              )
            if (selectionError && isPermanentSchemaError(selectionError)) {
              markSchemaUnavailable('user_workspace_selections')
            }
          }
        } catch {
          /* non-blocking — selection is advisory, not a hard requirement */
        }
      }

      // #14 self-instrumentation: log onboarding completion (fire-and-forget).
      // steps_reached + duration_seconds feed the funnel/conversion RPCs. The
      // abandonment metric (auth.users with no staff) is derived server-side,
      // so this event only needs to capture the SUCCESS path's steps + duration.
      logUsageEvent({
        businessId,
        staffId: undefined,
        moduleKey: 'onboarding',
        action: 'onboarding_complete',
        context: {
          steps_reached: step,
          duration_seconds: Math.round((Date.now() - startedAtRef.current) / 1000),
          industry,
          team_size: teamSize,
          first_win: firstWin,
        },
      })


      // Clear the pre-signup context only after onboarding succeeds so it can
      // safely act as a fallback across auth/callback transitions.
      clearPreSignupContext()
      clearOnboardingDraft(onboardingUserId)

      // Wait for AuthContext to resolve the new membership, then enter the
      // app via the router (no full-page reload). Without the refresh,
      // RequireAuth would see the stale 'onboarding_required' state and bounce
      // the brand-new owner straight back here.
      await refreshStaff()
      navigate(postSetupDestination, { replace: true })
    } catch (err: any) {
      console.error('Setup error:', err)
      setError(err.message || 'Setup failed. Please try again.')
    } finally {
      setLoading(false)
    }
  }

  return (
    <div className="av-product-surface av-onboarding-experience min-h-screen flex" data-avenize-onboarding="true" data-avenize-surface="onboarding" data-avenize-perspective="see-understand-decide-act-learn-improve" style={{ background: BRAND.surface }}>
      {/* Progress Sidebar */}
      <div className="hidden md:flex w-80 bg-white border-r flex-col" style={{ borderColor: BRAND.border }}>
        <div className="p-8">
          <AvenizeMark size={48} aria-label="Avenize" className="text-[var(--av-primary)] mb-4" />
          <h1 className="text-xl font-bold" style={{ color: BRAND.text }}>Welcome to Avenize</h1>
          <p className="text-sm mt-1" style={{ color: BRAND.textSecondary }}>Let&apos;s set up your business</p>
          <p className="text-xs mt-3 leading-relaxed" style={{ color: BRAND.textMuted }}>
            Your whole business, connected. We&apos;ll set up what matters to you — you can change anything later.
          </p>
          {teamSize || firstWin ? (
            <div className="mt-5 rounded-2xl border p-4" style={{ borderColor: BRAND.border, background: BRAND.primarySoft }}>
              <p className="text-[10px] font-bold uppercase tracking-[0.14em]" style={{ color: BRAND.primary }}>Your starting point</p>
              {teamSize && <p className="text-xs mt-2" style={{ color: BRAND.textSecondary }}>Team: <strong style={{ color: BRAND.text }}>{teamSizeLabel(teamSize)}</strong></p>}
              {firstWin && <p className="text-xs mt-1" style={{ color: BRAND.textSecondary }}>First win: <strong style={{ color: BRAND.text }}>{firstWinLabel(firstWin)}</strong></p>}
            </div>
          ) : null}
        </div>

        <div className="flex-1 px-8">
          {STEPS.map((s, i) => {
            const active = i === step
            const done = i < step
            return (
            <div key={i} className="flex items-start gap-3 mb-6">
              <div className="w-8 h-8 rounded-full flex items-center justify-center flex-shrink-0"
                style={{
                  background: done ? BRAND.success : active ? BRAND.primary : 'transparent',
                  border: !done && !active ? `1.5px solid ${BRAND.border}` : 'none',
                }}>
                {done ? <Check size={16} className="text-white" /> : <s.icon size={16} style={{ color: active ? '#fff' : BRAND.textMuted }} />}
              </div>
              <div>
                <p className="font-medium text-sm" style={{ color: active ? BRAND.text : BRAND.textSecondary }}>
                  {s.title}
                </p>
                <p className="text-xs" style={{ color: BRAND.textSecondary }}>{s.description}</p>
              </div>
            </div>
            )
          })}
        </div>

        <div className="p-8 border-t" style={{ borderColor: BRAND.border }}>
          <button
            onClick={signOut}
            className="av-direct-manipulation text-sm hover:underline"
            style={{ color: BRAND.textSecondary }}
          >
            Sign out
          </button>
        </div>
      </div>

      {/* Main Content */}
      <div className="flex-1 flex items-center justify-center p-8">
        <div className="w-full max-w-md">
          {/* Mobile Progress */}
          <div className="md:hidden mb-8">
            <div className="flex items-center justify-between mb-2">
              <span className="text-sm font-medium text-[var(--av-text)]">Step {step + 1} of {STEPS.length}</span>
              <span className="text-sm text-[var(--av-text)]">{Math.round(((step + 1) / STEPS.length) * 100)}%</span>
            </div>
            <div className="h-2 bg-white rounded-full">
              <div 
                className="h-2 bg-[var(--av-primary)] rounded-full transition-all"
                style={{ width: `${((step + 1) / STEPS.length) * 100}%` }}
              />
            </div>
          </div>

          {error && (
            <div className="bg-[var(--av-danger-soft)] border border-[var(--av-danger)]/30 text-[var(--av-danger)] rounded-lg px-4 py-3 text-sm mb-6">
              {error}
            </div>
          )}

          {/* Step 0: Business Name */}
          {step === 0 && (
            <div className="space-y-6">
              <div>
                <h2 className="text-2xl font-bold text-[var(--av-text)]">What's your business called?</h2>
                <p className="text-[var(--av-text-secondary)] mt-2">This will be your workspace name in Avenize.</p>
              </div>
              <input
                type="text"
                value={businessName}
                onChange={(e) => setBusinessName(e.target.value)}
                placeholder="Your Company Ltd"
                className="w-full px-5 py-4 rounded-lg border-2 border-[var(--av-border)] text-lg text-[var(--av-text)] placeholder-[#9AA0A6] focus:border-[var(--av-primary)] focus:outline-none focus:ring-2 focus:ring-[var(--av-primary)]/20 transition-all bg-white"
                autoFocus
              />
            </div>
          )}

          {/* Step 1: Full Name + Position */}
          {step === 1 && (
            <div className="space-y-6">
              <div>
                <h2 className="text-2xl font-bold text-[var(--av-text)]">And your name?</h2>
                <p className="text-[var(--av-text-secondary)] mt-2">How should we address you?</p>
              </div>
              <input
                type="text"
                value={fullName}
                onChange={(e) => setFullName(e.target.value)}
                placeholder="Chinedu Okonkwo"
                className="w-full px-5 py-4 rounded-lg border-2 border-[var(--av-border)] text-lg text-[var(--av-text)] placeholder-[#9AA0A6] focus:border-[var(--av-primary)] focus:outline-none focus:ring-2 focus:ring-[var(--av-primary)]/20 transition-all bg-white"
                autoFocus
              />
              <div>
                <label className="block text-sm font-medium text-[var(--av-text-secondary)] mb-1.5">
                  Your role or position
                </label>
                <input
                  type="text"
                  value={jobTitle}
                  onChange={(e) => setJobTitle(e.target.value)}
                  placeholder="e.g. Founder & CEO, Operations Director"
                  className="w-full px-5 py-4 rounded-lg border-2 border-[var(--av-border)] text-base text-[var(--av-text)] placeholder-[#9AA0A6] focus:border-[var(--av-primary)] focus:outline-none focus:ring-2 focus:ring-[var(--av-primary)]/20 transition-all bg-white"
                />
                <p className="text-xs text-[var(--av-text-secondary)] mt-1.5">Optional — helps your team know who you are.</p>
              </div>
            </div>
          )}

          {/* Step 2: Theme Color Picker */}
          {step === 2 && (
            <div className="space-y-6">
              <div>
                <h2 className="text-2xl font-bold text-[var(--av-text)]">Choose your theme</h2>
                <p className="text-[var(--av-text-secondary)] mt-2">Pick a background color for your workspace.</p>
              </div>
              <div className="grid grid-cols-3 gap-4">
                {BRAND_COLORS.map((color) => (
                  <button
                    key={color.id}
                    onClick={() => setSelectedColor(color)}
                    className={`relative p-4 rounded-xl border-2 transition-all hover:scale-105 ${
                      selectedColor?.id === color.id
                        ? 'shadow-lg ring-2 ring-[var(--av-primary)] ring-offset-2'
                        : 'hover:shadow-md'
                    }`}
                    style={{ backgroundColor: color.hex }}
                  >
                    <div 
                      className="w-full h-12 rounded-lg mb-2 flex items-center justify-center text-lg font-bold shadow-sm"
                      style={{ 
                        backgroundColor: color.previewBg,
                        color: color.previewText,
                        borderColor: color.id === 'cloud' ? '#cbd5e1' : '#1e293b'
                      }}
                    >
                      A
                    </div>
                    <span className="block text-sm font-semibold text-center text-[var(--av-text)]">
                      {color.name}
                    </span>
                    {selectedColor?.id === color.id && (
                      <div className="absolute -top-2 -right-2 w-6 h-6 bg-[var(--av-primary)] rounded-full flex items-center justify-center shadow-md">
                        <Check size={14} className="text-white" />
                      </div>
                    )}
                  </button>
                ))}
              </div>
              <div className="bg-[var(--av-primary)]/8 border border-[var(--av-primary)]/30 rounded-lg px-4 py-3">
                <p className="text-xs text-[var(--av-primary)] text-center">
                  Text color auto-adjusts for optimal readability
                </p>
              </div>
            </div>
          )}

          {/* Step 3: Industry */}
          {step === 3 && (
            <div className="space-y-6">
              <div>
                <h2 className="text-2xl font-bold text-[var(--av-text)]">What industry are you in?</h2>
                <p className="text-[var(--av-text-secondary)] mt-2">This helps us customize Avenize for you.</p>
                {initialIndustry && <p className="text-xs font-medium text-[var(--av-primary)] mt-2">We started with your answer from the quick setup. Change it anytime.</p>}
              </div>
              <div className="grid grid-cols-2 gap-3">
                {INDUSTRIES.map((ind) => (
                  <button
                    key={ind.id}
                    onClick={() => setIndustry(ind.id)}
                    className={`p-4 rounded-xl border-2 text-left transition-all ${
                      industry === ind.id
                        ? 'border-[var(--av-primary, var(--av-primary))] bg-[var(--av-primary, var(--av-primary))]/5'
                        : 'border-[var(--av-border)] hover:border-[var(--av-primary)]/40'
                    }`}
                  >
                    <span className="text-2xl mb-2 block">{ind.emoji}</span>
                    <span className="text-sm font-medium">{ind.name}</span>
                  </button>
                ))}
              </div>
              <div className="space-y-3 pt-2">
                <div>
                  <h3 className="text-sm font-semibold text-[var(--av-text)]">What would make Avenize useful first?</h3>
                  <p className="mt-1 text-xs text-[var(--av-text-secondary)]">Optional: choose a starting focus. It guides your next steps; it does not change your access or create records.</p>
                </div>
                <div className="grid grid-cols-1 sm:grid-cols-2 gap-2">
                  {FIRST_WIN_OPTIONS.map((option) => (
                    <button
                      key={option.id}
                      type="button"
                      aria-pressed={firstWin === option.id}
                      onClick={() => setFirstWin(option.id)}
                      className={`rounded-xl border-2 p-3 text-left transition-colors ${
                        firstWin === option.id
                          ? 'border-[var(--av-primary)] bg-[var(--av-primary)]/8'
                          : 'border-[var(--av-border)] hover:border-[var(--av-primary)]/40'
                      }`}
                    >
                      <span className="block text-sm font-medium text-[var(--av-text)]">{option.title}</span>
                      <span className="mt-1 block text-xs leading-relaxed text-[var(--av-text-secondary)]">{option.description}</span>
                    </button>
                  ))}
                </div>
                <button type="button" onClick={() => setFirstWin('')} className="text-xs font-medium text-[var(--av-text-muted)] underline underline-offset-2">
                  {firstWin ? 'Clear my starting focus' : 'Skip for now'}
                </button>
              </div>
            </div>
          )}

          {/* Step 4: Tool selection — curate the workspace */}
          {step === 4 && (
            <div className="space-y-6">
              <div>
                <h2 className="text-2xl font-bold text-[var(--av-text)]">What will you use most?</h2>
                <p className="text-[var(--av-text-secondary)] mt-2">
                  Pick the tools you want front and center. You can change these anytime in Settings.
                </p>
              </div>
              <div className="grid grid-cols-2 gap-3 max-h-[320px] overflow-y-auto pr-1">
                {SELECTABLE_TOOLS.map((tool) => {
                  const on = selectedTools.includes(tool.key)
                  return (
                    <button
                      key={tool.key}
                      type="button"
                      onClick={() =>
                        setSelectedToolsState((prev) =>
                          on ? prev.filter((t) => t !== tool.key) : [...prev, tool.key],
                        )
                      }
                      className={`p-3 rounded-xl border-2 text-left transition-all flex items-start gap-2 ${
                        on
                          ? 'border-[var(--av-primary)] bg-[var(--av-primary)]/8'
                          : 'border-[var(--av-border)] hover:border-[var(--av-primary)]/40'
                      }`}
                    >
                      <span
                        className={`mt-0.5 w-5 h-5 rounded flex items-center justify-center flex-shrink-0 ${
                          on ? 'bg-[var(--av-primary)] text-white' : 'bg-[var(--av-border)] text-transparent'
                        }`}
                      >
                        <Check size={14} />
                      </span>
                      <span className="min-w-0">
                        <span className="block text-sm font-medium text-[var(--av-text)]">{tool.label}</span>
                        <span className="block text-xs text-[#9AA0A6] leading-snug mt-0.5">{tool.description}</span>
                      </span>
                    </button>
                  )
                })}
              </div>
              <p className="text-xs text-[#9AA0A6]">
                {selectedTools.length === 0
                  ? "No tools selected — we'll show everything you're authorized for."
                  : `${selectedTools.length} selected. Other tools stay available but out of your way.`}
              </p>
            </div>
          )}

          {/* Step 5: Ready */}
          {step === 5 && (
            <div className="text-center space-y-6">
              <div className="w-20 h-20 rounded-full bg-[#E8F5EE] flex items-center justify-center mx-auto">
                <Check size={40} className="text-[#157342]" />
              </div>
              <div>
                <h2 className="text-2xl font-bold text-[var(--av-text)]">You're all set!</h2>
                <p className="text-[var(--av-text-secondary)] mt-2">
                  {businessName} is ready. Let's build something great.
                </p>
              </div>
              {(teamSize || firstWin || industry) && (
                <div className="bg-white rounded-xl p-4 text-left border" style={{ borderColor: BRAND.border }}>
                  <p className="text-sm font-medium text-[var(--av-text)] mb-3">Your setup is tuned for:</p>
                  <div className="space-y-2 text-sm text-[var(--av-text-secondary)]">
                    {industry && <p>Industry: <strong className="text-[var(--av-text)]">{INDUSTRIES.find((item) => item.id === industry)?.name ?? industry}</strong></p>}
                    {teamSize && <p>Team: <strong className="text-[var(--av-text)]">{teamSizeLabel(teamSize)}</strong></p>}
                    {firstWin && <p>First win: <strong className="text-[var(--av-text)]">{firstWinLabel(firstWin)}</strong></p>}
                  </div>
                </div>
              )}
              <div className="bg-white rounded-xl p-4 text-left">
                <p className="text-sm font-medium text-[var(--av-text)] mb-2">What you get with Avenize:</p>
                <ul className="space-y-2 text-sm text-[var(--av-text)]">
                  <li className="flex items-center gap-2">
                    <Check size={16} className="text-[#157342]" />
                    Job & project tracking
                  </li>
                  <li className="flex items-center gap-2">
                    <Check size={16} className="text-[#157342]" />
                    Inventory management
                  </li>
                  <li className="flex items-center gap-2">
                    <Check size={16} className="text-[#157342]" />
                    Invoicing & payments
                  </li>
                  <li className="flex items-center gap-2">
                    <Check size={16} className="text-[#157342]" />
                    Team coordination
                  </li>
                </ul>
              </div>
            </div>
          )}

          {/* Navigation */}
          <div className="flex gap-3 mt-8">
            {step > 0 && (
              <button
                onClick={() => setStep(step - 1)}
                className="px-6 py-3 rounded-lg border-2 border-[var(--av-border)] font-medium text-[var(--av-text)] hover:bg-white transition-colors bg-white"
              >
                Back
              </button>
            )}
            <button
              onClick={handleNext}
              disabled={loading}
              className="av-direct-manipulation flex-1 flex items-center justify-center gap-2 rounded-lg bg-[var(--av-primary)] text-white py-3 font-semibold disabled:opacity-50 hover:bg-[#1247A0] transition-colors shadow-sm hover:shadow-md"
            >
              {loading ? (
                <Loader2 size={20} className="animate-spin" />
              ) : step === 5 ? (
                <>Launch Avenize <ArrowRight size={20} /></>
              ) : (
                <>Continue <ArrowRight size={20} /></>
              )}
            </button>
          </div>
        </div>
      </div>
    </div>
  )
}
