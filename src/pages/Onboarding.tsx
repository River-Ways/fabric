import { useRef, useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { supabase } from '../lib/supabase'
import { useAuth } from '../lib/AuthContext'
import { createBusinessAndOwner } from '../lib/onboarding'
import { logUsageEvent } from '../lib/useUsageTracking'
import { logPlatformActivity } from '../lib/riverwaysActivity'
import { recordDiscoveryReferral } from '../lib/businessOS'
import { isSchemaAvailable, markSchemaUnavailable, isPermanentSchemaError } from '../lib/schemaAvailability'
import { getStoredAttribution, clearStoredAttribution } from '../lib/attribution'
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

// Shared brand tokens — kept in lockstep with LandingEnhanced so the public
// site → onboarding → app share ONE visual language (P1.9 #2). The public
// landing page uses these exact values; onboarding previously used raw
// Tailwind `bg-[#155BB4]` (#2563EB) + `border-black`, a jarring color/border
// jump from the landing's refined tokens. Inline styles anchor the key visual
// elements here since onboarding predates the --av-* CSS tokens.
const BRAND = {
  primary: '#155BB4',
  primaryHover: '#1247A0',
  primarySoft: 'rgba(21, 91, 180, 0.08)',
  gradient: 'linear-gradient(135deg, #155BB4 0%, #4285F4 52%, #34A853 100%)',
  surface: '#F7F9FC',
  text: '#202124',
  textSecondary: '#5F6368',
  textMuted: '#9AA0A6',
  border: '#E4E8EF',
  success: '#157342',
  successSoft: '#E8F5EE',
}

const STEPS = [
  { icon: Building2, title: 'Your Business', description: 'Set up your company details' },
  { icon: Users, title: 'Your Profile', description: 'Tell us about yourself' },
  { icon: Palette, title: 'Your Theme', description: 'Choose your look' },
  { icon: TrendingUp, title: 'Your Industry', description: 'How you work' },
  { icon: Wrench, title: 'What You Do', description: 'Pick your tools' },
  { icon: Check, title: 'Ready to Go', description: "You're all set!" },
]

const SELECTABLE_TOOLS = TOOLS.filter((t) =>
  ['crm', 'projects', 'finance', 'inventory', 'people', 'tasks', 'calendar', 'meetings', 'campaigns', 'social', 'reports', 'chat', 'tickets', 'knowledge', 'time-tracking', 'approvals'].includes(t.key),
)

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

export default function Onboarding() {
  const navigate = useNavigate()
  const { session, refreshStaff, signOut } = useAuth()
  const [step, setStep] = useState(0)
  const [error, setError] = useState<string | null>(null)
  const [loading, setLoading] = useState(false)
  const startedAtRef = useRef<number>(Date.now())

  const [businessName, setBusinessName] = useState('')
  const [fullName, setFullName] = useState(() => {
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
  const [industry, setIndustry] = useState('')
  const [selectedColor, setSelectedColor] = useState<typeof BRAND_COLORS[0] | null>(null)
  const [selectedTools, setSelectedToolsState] = useState<ToolKey[]>([])

  const handleNext = async () => {
    if (step === 0 && !businessName.trim()) { setError('Please enter your business name'); return }
    if (step === 1 && !fullName.trim()) { setError('Please enter your name'); return }
    if (step === 2 && !selectedColor) { setError('Please select a color theme'); return }
    if (step === 3 && !industry) { setError('Please select your industry'); return }
    setError(null)
    if (step === 3 && industry && selectedTools.length === 0) {
      setSelectedToolsState(INDUSTRY_DEFAULT_TOOLS[industry] || INDUSTRY_DEFAULT_TOOLS.other)
    }
    if (step < 5) setStep(step + 1)
    else await completeSetup()
  }

  const completeSetup = async () => {
    if (!session?.user.id) {
      setError('Your session has expired. Please log in again to continue.')
      navigate('/login', { replace: true })
      return
    }
    setLoading(true)
    setError(null)
    try {
      const result = await createBusinessAndOwner({ businessName, industry, staffName: fullName, jobTitle: jobTitle.trim() || null })
      if (!result.ok) {
        if (result.reason === 'already_member') { await refreshStaff(); navigate('/app', { replace: true }); return }
        if (result.reason === 'unavailable') setError('Your account is set up, but the business creation service is not yet configured on this deployment. Please contact support.')
        else setError(result.message || 'Setup failed. Please try again.')
        return
      }
      const businessId = result.businessId
      logPlatformActivity('onboarding.completed', { feature: 'onboarding', businessId, result: 'completed', payload: { industry } })
      if (selectedColor) {
        localStorage.setItem('avenize_theme_bg', selectedColor.hex)
        localStorage.setItem('avenize_theme_text', selectedColor.previewText)
      }
      if (selectedTools.length > 0 && session.user.id) {
        try {
          if (isSchemaAvailable('user_workspace_selections')) {
            const { error: selectionError } = await supabase.from('user_workspace_selections').upsert(
              { user_id: session.user.id, business_id: businessId, selected_tools: selectedTools, selection_completed: true },
              { onConflict: 'user_id' },
            )
            if (selectionError && isPermanentSchemaError(selectionError)) markSchemaUnavailable('user_workspace_selections')
          }
        } catch {
          /* non-blocking — selection is advisory, not a hard requirement */
        }
      }
      logUsageEvent({
        businessId, staffId: undefined, moduleKey: 'onboarding', action: 'onboarding_complete',
        context: { steps_reached: step, duration_seconds: Math.round((Date.now() - startedAtRef.current) / 1000), industry },
      })
      const attribution = getStoredAttribution()
      if (attribution) {
        recordDiscoveryReferral(businessId, {
          source: attribution.source, medium: attribution.medium, campaign: attribution.campaign,
          referrer: attribution.referrer, landingPath: attribution.landingPath,
          entityType: 'business', entityId: businessId,
        }).finally(() => clearStoredAttribution())
      }
      await refreshStaff()
      sessionStorage.removeItem('avenize_oauth_pending')
      navigate('/app', { replace: true })
    } catch (err: any) {
      console.error('Setup error:', err)
      setError(err.message || 'Setup failed. Please try again.')
    } finally { setLoading(false) }
  }

  return (
    <div className="min-h-screen flex" style={{ background: BRAND.surface }}>
      <div className="hidden md:flex w-80 bg-white border-r flex-col" style={{ borderColor: BRAND.border }}>
        <div className="p-8">
          <div className="w-12 h-12 rounded-xl flex items-center justify-center mb-4" style={{ background: BRAND.gradient }}><span className="text-white font-bold text-xl">A</span></div>
          <h1 className="text-xl font-bold" style={{ color: BRAND.text }}>Welcome to Avenize</h1>
          <p className="text-sm mt-1" style={{ color: BRAND.textSecondary }}>Let&apos;s set up your business</p>
          <p className="text-xs mt-3 leading-relaxed" style={{ color: BRAND.textMuted }}>Your whole business, connected. We&apos;ll set up what matters to you — you can change anything later.</p>
        </div>
        <div className="flex-1 px-8">
          {STEPS.map((s, i) => {
            const active = i === step, done = i < step
            return <div key={i} className="flex items-start gap-3 mb-6">
              <div className="w-8 h-8 rounded-full flex items-center justify-center flex-shrink-0" style={{ background: done ? BRAND.success : active ? BRAND.primary : 'transparent', border: !done && !active ? `1.5px solid ${BRAND.border}` : 'none' }}>
                {done ? <Check size={16} className="text-white" /> : <s.icon size={16} style={{ color: active ? '#fff' : BRAND.textMuted }} />}
              </div>
              <div><p className="font-medium text-sm" style={{ color: active ? BRAND.text : BRAND.textSecondary }}>{s.title}</p><p className="text-xs" style={{ color: BRAND.textSecondary }}>{s.description}</p></div>
            </div>
          })}
        </div>
        <div className="p-8 border-t" style={{ borderColor: BRAND.border }}><button onClick={signOut} className="text-sm hover:underline" style={{ color: BRAND.textSecondary }}>Sign out</button></div>
      </div>
      <div className="flex-1 flex flex-col min-w-0">
        <div className="md:hidden p-4 bg-white border-b" style={{ borderColor: BRAND.border }}><div className="flex items-center gap-3"><div className="w-9 h-9 rounded-lg flex items-center justify-center" style={{ background: BRAND.gradient }}><span className="text-white font-bold">A</span></div><div><p className="font-semibold" style={{ color: BRAND.text }}>Welcome to Avenize</p><p className="text-xs" style={{ color: BRAND.textSecondary }}>Step {step + 1} of {STEPS.length}</p></div></div></div>
        <div className="flex-1 flex items-center justify-center p-6 md:p-10">
          <div className="w-full max-w-2xl">
            {error && <div className="mb-6 rounded-xl border px-4 py-3 text-sm" style={{ borderColor: '#F2B8B5', background: '#FDECEA', color: '#B3261E' }}>{error}</div>}
            {step === 0 && <div className="space-y-6"><div><h2 className="text-3xl font-bold" style={{ color: BRAND.text }}>Tell us about your business</h2><p className="mt-2" style={{ color: BRAND.textSecondary }}>This helps Avenize tailor your workspace.</p></div><div><label className="block text-sm font-medium mb-2" style={{ color: BRAND.text }}>Business name</label><input value={businessName} onChange={(e) => setBusinessName(e.target.value)} className="w-full rounded-xl border px-4 py-3 outline-none focus:ring-2" style={{ borderColor: BRAND.border }} placeholder="e.g. Acme Ltd" autoFocus /></div></div>}
            {step === 1 && <div className="space-y-6"><div><h2 className="text-3xl font-bold" style={{ color: BRAND.text }}>Tell us about you</h2><p className="mt-2" style={{ color: BRAND.textSecondary }}>Your profile helps your team know who&apos;s who.</p></div><div><label className="block text-sm font-medium mb-2" style={{ color: BRAND.text }}>Full name</label><input value={fullName} onChange={(e) => setFullName(e.target.value)} className="w-full rounded-xl border px-4 py-3 outline-none focus:ring-2" style={{ borderColor: BRAND.border }} placeholder="Your full name" autoFocus /><label className="block text-sm font-medium mb-2 mt-4" style={{ color: BRAND.text }}>Job title <span className="font-normal" style={{ color: BRAND.textMuted }}>(optional)</span></label><input value={jobTitle} onChange={(e) => setJobTitle(e.target.value)} className="w-full rounded-xl border px-4 py-3 outline-none focus:ring-2" style={{ borderColor: BRAND.border }} placeholder="e.g. Managing Director" /></div></div>}
            {step === 2 && <div className="space-y-6"><div><h2 className="text-3xl font-bold" style={{ color: BRAND.text }}>Choose your look</h2><p className="mt-2" style={{ color: BRAND.textSecondary }}>You can change this later.</p></div><div className="grid grid-cols-3 gap-4">{BRAND_COLORS.map((color) => <button key={color.id} onClick={() => setSelectedColor(color)} className="rounded-xl border p-4 text-left" style={{ borderColor: selectedColor?.id === color.id ? BRAND.primary : BRAND.border }}><div className="h-20 rounded-lg mb-3" style={{ background: color.previewBg }} /><p className="font-medium" style={{ color: BRAND.text }}>{color.name}</p></button>)}</div></div>}
            {step === 3 && <div className="space-y-6"><div><h2 className="text-3xl font-bold" style={{ color: BRAND.text }}>What kind of business are you?</h2><p className="mt-2" style={{ color: BRAND.textSecondary }}>We&apos;ll start you with useful tools.</p></div><div className="grid grid-cols-2 md:grid-cols-3 gap-3">{INDUSTRIES.map((item) => <button key={item.id} onClick={() => { setIndustry(item.id); setSelectedToolsState([]) }} className="rounded-xl border p-4 text-left" style={{ borderColor: industry === item.id ? BRAND.primary : BRAND.border }}><span className="text-2xl">{item.emoji}</span><p className="font-medium mt-2" style={{ color: BRAND.text }}>{item.name}</p></button>)}</div></div>}
            {step === 4 && <div className="space-y-6"><div><h2 className="text-3xl font-bold" style={{ color: BRAND.text }}>Choose your tools</h2><p className="mt-2" style={{ color: BRAND.textSecondary }}>You can change these later.</p></div><div className="grid grid-cols-2 md:grid-cols-3 gap-3">{SELECTABLE_TOOLS.map((tool) => { const selected = selectedTools.includes(tool.key); return <button key={tool.key} onClick={() => setSelectedToolsState((current) => selected ? current.filter((key) => key !== tool.key) : [...current, tool.key])} className="rounded-xl border p-4 text-left" style={{ borderColor: selected ? BRAND.primary : BRAND.border }}><p className="font-medium" style={{ color: BRAND.text }}>{tool.label}</p><p className="text-xs mt-1" style={{ color: BRAND.textSecondary }}>{tool.description}</p></button> })}</div></div>}
            {step === 5 && <div className="text-center space-y-6"><div className="w-20 h-20 rounded-full flex items-center justify-center mx-auto" style={{ background: BRAND.successSoft }}><Check size={36} style={{ color: BRAND.success }} /></div><div><h2 className="text-3xl font-bold" style={{ color: BRAND.text }}>You&apos;re ready to go</h2><p className="mt-2" style={{ color: BRAND.textSecondary }}>Your workspace is being prepared.</p></div></div>}
            <div className="flex items-center justify-between mt-10"><button onClick={() => setStep((current) => Math.max(0, current - 1))} disabled={step === 0 || loading} className="px-5 py-3 rounded-xl border disabled:opacity-50" style={{ borderColor: BRAND.border, color: BRAND.text }}>Back</button><button onClick={handleNext} disabled={loading} className="px-6 py-3 rounded-xl text-white disabled:opacity-50" style={{ background: BRAND.primary }}>{loading ? <Loader2 className="animate-spin" size={18} /> : step === 5 ? 'Enter Avenize' : <><span>Continue</span><ArrowRight size={18} className="inline ml-2" /></>}</button></div>
          </div>
        </div>
      </div>
    </div>
  )
}
