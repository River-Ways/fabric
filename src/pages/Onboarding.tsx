import { AvenizeMark } from '../components/AvenizeMark'
import { AvenizeMotif } from '../components/AvenizeMotif'
import { useRef, useState } from 'react'
import { useNavigate, useSearchParams } from 'react-router-dom'
import { supabase } from '../lib/supabase'
import { useAuth } from '../lib/AuthContext'
import { resolvePostLoginDestination } from '../lib/loginRedirect'
import { createBusinessAndOwner } from '../lib/onboarding'
import { consumePostAuthRedirect } from '../lib/postAuthRedirect'
import { logUsageEvent } from '../lib/useUsageTracking'
import { logPlatformActivity } from '../lib/riverwaysActivity'
import { recordDiscoveryReferral } from '../lib/businessOS'
import { isSchemaAvailable, markSchemaUnavailable, isPermanentSchemaError } from '../lib/schemaAvailability'
import { getStoredAttribution, clearStoredAttribution } from '../lib/attribution'
import { TOOLS, type ToolKey } from '../lib/useToolAccess'
import { getRecommendedToolKeys, getVisibleOnboardingTools } from '../lib/onboardingRecommendations'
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
    title: 'Workspace appearance',
    description: 'Choose how your workspace should look',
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

const FIRST_WIN_OPTIONS = [
  { id: 'visibility', title: 'Understand the business', description: 'See what is happening and what needs attention.' },
  { id: 'sales', title: 'Win more customers', description: 'Keep leads, conversations and sales moving.' },
  { id: 'operations', title: 'Keep work on track', description: 'Coordinate projects, tasks and daily operations.' },
  { id: 'finance', title: 'Get clearer on money', description: 'Understand income, spending and financial health.' },
  { id: 'people', title: 'Bring the team together', description: 'Organize people, responsibilities and collaboration.' },
]

const TEAM_SIZE_OPTIONS = [
  { id: '1-5', label: '1–5 people' },
  { id: '6-15', label: '6–15 people' },
  { id: '16-30', label: '16–30 people' },
  { id: '31-75', label: '31–75 people' },
  { id: '76+', label: '76+ people' },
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
    const raw = window.sessionStorage.getItem('avenize_pre_signup')
    if (!raw) return null
    const parsed = JSON.parse(raw) as PreSignupContext
    return parsed && typeof parsed === 'object' ? parsed : null
  } catch {
    return null
  }
}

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
  const postSetupDestination = resolvePostLoginDestination(searchParams.get('returnTo'), 'member')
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
  const metadataIndustry = session?.user.user_metadata?.industry as string | undefined
  const metadataTeamSize = session?.user.user_metadata?.team_size as string | undefined
  const metadataFirstWin = session?.user.user_metadata?.first_win as string | undefined
  const initialIndustry = metadataIndustry || preSignupContext?.industry || ''
  const initialTeamSize = metadataTeamSize || preSignupContext?.teamSize || null
  const initialFirstWin = metadataFirstWin || preSignupContext?.firstWin || null

  const [businessName, setBusinessName] = useState('')
  const [fullName, setFullName] = useState(() => {
    // OAuth signups: AuthCallback stashes the provider profile so the wizard
    // opens with the person's name already filled. Consumed once here.
    const metaName = (session?.user.user_metadata?.full_name as string | undefined) ?? ''
    if (metaName) return metaName
    try {
      const pending = sessionStorage.getItem('avenize_oauth_pending')
      if (!pending) return ''
      const parsed = JSON.parse(pending) as { fullName?: string }
      return parsed.fullName ?? ''
    } catch {
      return ''
    }
  })
  const [jobTitle, setJobTitle] = useState('')
  const [industry, setIndustry] = useState(initialIndustry)
  const [teamSize, setTeamSize] = useState<string | null>(initialTeamSize)
  const [firstWin, setFirstWin] = useState<string | null>(initialFirstWin)
  const [showAllTools, setShowAllTools] = useState(false)
  const [selectedColor, setSelectedColor] = useState<typeof BRAND_COLORS[0] | null>(null)
  // Tools the user chose to surface in their workspace. Seeded with sensible
  // industry defaults once they pick an industry (step 4); the user can toggle
  // on the tools step (step 3). Persisted after business creation succeeds.
  const [selectedTools, setSelectedToolsState] = useState<ToolKey[]>([])
  const recommendedToolKeys = getRecommendedToolKeys(industry, firstWin, INDUSTRY_DEFAULT_TOOLS, selectedTools)
  const visibleTools = getVisibleOnboardingTools(SELECTABLE_TOOLS, recommendedToolKeys, showAllTools)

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
          first_win: firstWin,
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
        localStorage.setItem('avenize_theme_bg', selectedColor.hex)
        localStorage.setItem('avenize_theme_text', selectedColor.previewText)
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

      // B14 attribution: if this signup arrived with UTM/referrer provenance
      // (captured on the public surface), record it linked to the new
      // business so Discovery Intelligence can close discovery → revenue.
      const attribution = getStoredAttribution()
      if (attribution) {
        recordDiscoveryReferral(businessId, {
          source: attribution.source,
          medium: attribution.medium,
          campaign: attribution.campaign,
          referrer: attribution.referrer,
          landingPath: attribution.landingPath,
          entityType: 'business',
          entityId: businessId,
        }).finally(() => clearStoredAttribution())
      }

      // Clear the pre-signup context only after onboarding succeeds so it can
      // safely act as a fallback across auth/callback transitions.
      try { sessionStorage.removeItem('avenize_pre_signup') } catch { /* best effort */ }

      // Wait for AuthContext to resolve the new membership, then enter the
      // app via the router (no full-page reload). Without the refresh,
      // RequireAuth would see the stale 'onboarding_required' state and bounce
      // the brand-new owner straight back here.
      await refreshStaff()
      sessionStorage.removeItem('avenize_oauth_pending')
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
      <div className="hidden md:flex w-80 bg-[var(--av-surface-elevated)] border-r flex-col" style={{ borderColor: BRAND.border }}>
        <div className="p-8">
          <AvenizeMark size={48} aria-label="Avenize" className="text-[var(--av-primary)] mb-4" />
          <AvenizeMotif variant="owner" className="mb-5 max-w-[220px] opacity-70" />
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
                {done ? <Check size={16} className="text-white" /> : <s.icon size={16} style={{ color: active ? 'var(--av-on-primary)' : BRAND.textMuted }} />}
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
            <div className="h-2 bg-[var(--av-surface-elevated)] rounded-full">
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
                className="w-full px-5 py-4 rounded-lg border-2 border-[var(--av-border)] text-lg text-[var(--av-text)] placeholder:text-[var(--av-text-muted)] focus:border-[var(--av-primary)] focus:outline-none focus:ring-2 focus:ring-[var(--av-primary)]/20 transition-all bg-[var(--av-surface-elevated)]"
                autoFocus
              />

              <section className="space-y-3" aria-labelledby="first-win-question">
                <div>
                  <h3 id="first-win-question" className="text-sm font-semibold text-[var(--av-text)]">What would you like to make easier first?</h3>
                  <p className="mt-1 text-xs text-[var(--av-text-muted)]">Choose what matters most right now. You can change it later.</p>
                </div>
                <div className="grid gap-2 sm:grid-cols-2">
                  {FIRST_WIN_OPTIONS.map((option) => {
                    const selected = firstWin === option.id
                    return (
                      <button
                        key={option.id}
                        type="button"
                        aria-pressed={selected}
                        onClick={() => { setFirstWin(option.id); setShowAllTools(false) }}
                        className={`rounded-xl border p-3 text-left transition ${selected ? 'border-[var(--av-primary)] bg-[var(--av-primary-soft)]' : 'border-[var(--av-border)] hover:border-[var(--av-primary)]/40'}`}
                      >
                        <span className="block text-sm font-semibold text-[var(--av-text)]">{option.title}</span>
                        <span className="mt-1 block text-xs leading-5 text-[var(--av-text-secondary)]">{option.description}</span>
                      </button>
                    )
                  })}
                </div>
              </section>

              {firstWin && (
                <section className="space-y-3" aria-labelledby="team-size-question">
                  <div>
                    <h3 id="team-size-question" className="text-sm font-semibold text-[var(--av-text)]">How many people will use Avenize at first?</h3>
                    <p className="mt-1 text-xs text-[var(--av-text-muted)]">This helps us set up the right starting experience.</p>
                  </div>
                  <div className="flex flex-wrap gap-2">
                    {TEAM_SIZE_OPTIONS.map((option) => {
                      const selected = teamSize === option.id
                      return (
                        <button
                          key={option.id}
                          type="button"
                          aria-pressed={selected}
                          onClick={() => setTeamSize(option.id)}
                          className={`rounded-full border px-3 py-2 text-xs font-medium transition ${selected ? 'border-[var(--av-primary)] bg-[var(--av-primary)] text-[var(--av-on-primary)]' : 'border-[var(--av-border)] text-[var(--av-text-secondary)] hover:border-[var(--av-primary)]/40'}`}
                        >
                          {option.label}
                        </button>
                      )
                    })}
                  </div>
                </section>
              )}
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
                className="w-full px-5 py-4 rounded-lg border-2 border-[var(--av-border)] text-lg text-[var(--av-text)] placeholder:text-[var(--av-text-muted)] focus:border-[var(--av-primary)] focus:outline-none focus:ring-2 focus:ring-[var(--av-primary)]/20 transition-all bg-[var(--av-surface-elevated)]"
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
                  className="w-full px-5 py-4 rounded-lg border-2 border-[var(--av-border)] text-base text-[var(--av-text)] placeholder:text-[var(--av-text-muted)] focus:border-[var(--av-primary)] focus:outline-none focus:ring-2 focus:ring-[var(--av-primary)]/20 transition-all bg-[var(--av-surface-elevated)]"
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
                      Aa
                    </div>
                    <span className="block text-sm font-semibold text-center text-[var(--av-text)]">
                      {color.name}
                    </span>
                    {selectedColor?.id === color.id && (
                      <div className="absolute -top-2 -right-2 w-6 h-6 bg-[var(--av-primary)] rounded-full flex items-center justify-center shadow-md">
                        <Check size={14} className="text-[var(--av-on-primary)]" />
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
                    onClick={() => {
                      if (industry !== ind.id) {
                        const previousDefaults = INDUSTRY_DEFAULT_TOOLS[industry] || []
                        const nextDefaults = INDUSTRY_DEFAULT_TOOLS[ind.id] || INDUSTRY_DEFAULT_TOOLS.other
                        setSelectedToolsState((previous) => [
                          ...new Set([...nextDefaults, ...previous.filter((tool) => !previousDefaults.includes(tool))]),
                        ])
                        setShowAllTools(false)
                      }
                      setIndustry(ind.id)
                    }}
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
            </div>
          )}

          {/* Step 4: Tool selection — curate the workspace */}
          {step === 4 && (
            <div className="space-y-6">
              <div>
                <h2 className="text-2xl font-bold text-[var(--av-text)]">A workspace that starts with what matters.</h2>
                <p className="text-[var(--av-text-secondary)] mt-2">
                  We’ve brought forward tools that fit your industry and first priority. Choose what you want close at hand.
                </p>
                {firstWin && <p className="mt-2 text-xs font-medium text-[var(--av-primary)]">Starting with: {firstWinLabel(firstWin)}</p>}
                <button type="button" onClick={() => setShowAllTools((value) => !value)} className="mt-3 text-sm font-semibold text-[var(--av-primary)] underline underline-offset-4">
                  {showAllTools ? 'Show recommended tools' : 'Explore all tools'}
                </button>
              </div>
              <div className="grid grid-cols-2 gap-3 max-h-[320px] overflow-y-auto pr-1">
                {visibleTools.map((tool) => {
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
                          on ? 'bg-[var(--av-primary)] text-[var(--av-on-primary)]' : 'bg-[var(--av-border)] text-transparent'
                        }`}
                      >
                        <Check size={14} />
                      </span>
                      <span className="min-w-0">
                        <span className="block text-sm font-medium text-[var(--av-text)]">{tool.label}</span>
                        <span className="block text-xs text-[var(--av-text-muted)] leading-snug mt-0.5">{tool.description}</span>
                      </span>
                    </button>
                  )
                })}
              </div>
              <p className="text-xs text-[var(--av-text-muted)]">
                {selectedTools.length === 0
                  ? "No tools selected — we'll show everything you're authorized for."
                  : `${selectedTools.length} selected. Other tools stay available but out of your way.`}
              </p>
            </div>
          )}

          {/* Step 5: Ready */}
          {step === 5 && (
            <div className="text-center space-y-6">
              <div className="w-20 h-20 rounded-full bg-[var(--av-success-soft)] flex items-center justify-center mx-auto">
                <Check size={40} className="text-[var(--av-success)]" />
              </div>
              <div>
                <h2 className="text-2xl font-bold text-[var(--av-text)]">You're all set!</h2>
                <p className="text-[var(--av-text-secondary)] mt-2">
                  {businessName} is ready. Let's build something great.
                </p>
              </div>
              {(teamSize || firstWin || industry) && (
                <div className="bg-[var(--av-surface-elevated)] rounded-xl p-4 text-left border" style={{ borderColor: BRAND.border }}>
                  <p className="text-sm font-medium text-[var(--av-text)] mb-3">Your setup is tuned for:</p>
                  <div className="space-y-2 text-sm text-[var(--av-text-secondary)]">
                    {industry && <p>Industry: <strong className="text-[var(--av-text)]">{INDUSTRIES.find((item) => item.id === industry)?.name ?? industry}</strong></p>}
                    {teamSize && <p>Team: <strong className="text-[var(--av-text)]">{teamSizeLabel(teamSize)}</strong></p>}
                    {firstWin && <p>First win: <strong className="text-[var(--av-text)]">{firstWinLabel(firstWin)}</strong></p>}
                  </div>
                </div>
              )}
              <div className="bg-[var(--av-surface-elevated)] rounded-xl p-4 text-left">
                <p className="text-sm font-medium text-[var(--av-text)] mb-2">What you get with Avenize:</p>
                <ul className="space-y-2 text-sm text-[var(--av-text)]">
                  <li className="flex items-center gap-2">
                    <Check size={16} className="text-[var(--av-success)]" />
                    Job & project tracking
                  </li>
                  <li className="flex items-center gap-2">
                    <Check size={16} className="text-[var(--av-success)]" />
                    Inventory management
                  </li>
                  <li className="flex items-center gap-2">
                    <Check size={16} className="text-[var(--av-success)]" />
                    Invoicing & payments
                  </li>
                  <li className="flex items-center gap-2">
                    <Check size={16} className="text-[var(--av-success)]" />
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
                className="px-6 py-3 rounded-lg border-2 border-[var(--av-border)] font-medium text-[var(--av-text)] hover:bg-[var(--av-surface-elevated)] transition-colors bg-[var(--av-surface-elevated)]"
              >
                Back
              </button>
            )}
            <button
              onClick={handleNext}
              disabled={loading}
              className="av-direct-manipulation flex-1 flex items-center justify-center gap-2 rounded-lg bg-[var(--av-primary)] text-[var(--av-on-primary)] py-3 font-semibold disabled:opacity-50 hover:bg-[var(--av-primary-hover)] transition-colors shadow-sm hover:shadow-md"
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
