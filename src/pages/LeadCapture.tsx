import { AvenizeMark } from '../components/AvenizeMark'
import { useState } from 'react'
import { captureAttribution, getStoredAttribution } from '../lib/attribution'
import { CheckCircle2, Building2, UserRound, Mail, Phone, MessageSquare, ArrowRight, Sparkles } from 'lucide-react'
import { Link } from 'react-router-dom'
import { supabase } from '../lib/supabase'

interface LeadCaptureProps {
  source?: string
  businessId?: string
  onSuccess?: () => void
}

type LeadForm = {
  full_name: string
  company_name: string
  email: string
  phone: string
  industry: string
  team_size: string
  message: string
  interested_in: string
  marketing_opt_in: boolean
}

const INTERESTS = [
  { value: 'full', label: 'The complete Avenize platform' },
  { value: 'crm', label: 'Customers, sales and CRM' },
  { value: 'finance', label: 'Finance and invoicing' },
  { value: 'projects', label: 'Projects and everyday work' },
  { value: 'hr', label: 'People and team management' },
  { value: 'other', label: 'Something else' },
]

const INDUSTRIES = [
  'Professional services', 'Retail and ecommerce', 'Construction and real estate',
  'Education', 'Healthcare', 'Hospitality and food', 'Manufacturing',
  'Technology', 'Logistics and transport', 'Marketing and creative',
  'Non-profit', 'Other',
]

const TEAM_SIZES = [
  { value: 'solo', label: 'Just me' },
  { value: '2-10', label: '2–10 people' },
  { value: '11-50', label: '11–50 people' },
  { value: '51-200', label: '51–200 people' },
  { value: '201-1000', label: '201–1,000 people' },
  { value: '1000+', label: 'More than 1,000 people' },
]

const ALLOWED_SOURCES = new Set(['website', 'referral', 'social', 'ad', 'email', 'phone', 'event', 'other'])

function getAttribution(sourceProp?: string) {
  // Reuse Avenize's canonical first-touch / last-touch attribution store so
  // marketing forms, signup and revenue attribution share one data contract.
  captureAttribution()
  const stored = getStoredAttribution()
  const latest = stored?.lastTouch
  const params = new URLSearchParams(window.location.search)
  const pathSource = window.location.pathname.startsWith('/lead/')
    ? window.location.pathname.split('/')[2]
    : null
  const requestedSource = (sourceProp || params.get('source') || pathSource || latest?.source || 'website').toLowerCase()
  const source = ALLOWED_SOURCES.has(requestedSource) ? requestedSource : 'website'
  return {
    source,
    utm_source: latest?.source ?? params.get('utm_source')?.slice(0, 200) ?? null,
    utm_medium: latest?.medium ?? params.get('utm_medium')?.slice(0, 200) ?? null,
    utm_campaign: latest?.campaign ?? params.get('utm_campaign')?.slice(0, 200) ?? null,
    referrer: latest?.referrer ?? document.referrer?.slice(0, 1000) ?? null,
    landing_path: latest?.landingPath ?? window.location.pathname.slice(0, 500),
    utm_term: latest?.term ?? params.get('utm_term')?.slice(0, 200) ?? null,
    utm_content: latest?.content ?? params.get('utm_content')?.slice(0, 200) ?? null,
    click_ids: {
      gclid: latest?.gclid ?? params.get('gclid')?.slice(0, 500) ?? null,
      fbclid: latest?.fbclid ?? params.get('fbclid')?.slice(0, 500) ?? null,
      ttclid: latest?.ttclid ?? params.get('ttclid')?.slice(0, 500) ?? null,
      msclkid: latest?.msclkid ?? params.get('msclkid')?.slice(0, 500) ?? null,
    },
    first_touch: stored?.firstTouch ?? null,
    last_touch: latest ?? null,
  }
}

const INITIAL_FORM: LeadForm = {
  full_name: '',
  company_name: '',
  email: '',
  phone: '',
  industry: '',
  team_size: '',
  message: '',
  interested_in: 'full',
  marketing_opt_in: false,
}

export default function LeadCapture({ source: sourceProp, businessId, onSuccess }: LeadCaptureProps) {
  const [form, setForm] = useState<LeadForm>(INITIAL_FORM)
  const [submitted, setSubmitted] = useState(false)
  const [loading, setLoading] = useState(false)
  const [error, setError] = useState<string | null>(null)

  function update<K extends keyof LeadForm>(key: K, value: LeadForm[K]) {
    setForm((previous) => ({ ...previous, [key]: value }))
  }

  const handleSubmit = async (event: React.FormEvent<HTMLFormElement>) => {
    event.preventDefault()
    if (loading) return
    setLoading(true)
    setError(null)

    const submittedAt = new Date().toISOString()
    const attribution = getAttribution(sourceProp)
    const payload = {
      business_id: businessId || null,
      full_name: form.full_name.trim(),
      company_name: form.company_name.trim() || null,
      email: form.email.trim().toLowerCase(),
      phone: form.phone.trim() || null,
      message: form.message.trim() || null,
      interested_in: form.interested_in,
      source: attribution.source,
      utm_source: attribution.utm_source,
      utm_medium: attribution.utm_medium,
      utm_campaign: attribution.utm_campaign,
      referrer: attribution.referrer,
      metadata: {
        capture_version: 2,
        industry: form.industry || null,
        team_size: form.team_size || null,
        landing_path: attribution.landing_path,
        utm_term: attribution.utm_term,
        utm_content: attribution.utm_content,
        click_ids: attribution.click_ids,
        first_touch: attribution.first_touch,
        last_touch: attribution.last_touch,
        marketing_opt_in: form.marketing_opt_in,
        marketing_opt_in_at: form.marketing_opt_in ? submittedAt : null,
        marketing_consent_text_version: '2026-12-18',
      },
    }

    try {
      const { error: dbError } = await supabase.from('leads').insert(payload)
      if (dbError) {
        console.error('Failed to save marketing lead:', dbError)
        setError('We could not save your details just now. Please try again in a moment.')
        return
      }
      setSubmitted(true)
      try {
        onSuccess?.()
      } catch (callbackError) {
        // The lead is already persisted. A parent callback must not turn that
        // successful write into a misleading submission failure.
        console.warn('Lead capture success callback failed:', callbackError)
      }
    } catch (submitError) {
      console.error('Lead capture error:', submitError)
      setError('We could not send your details just now. Please check your connection and try again.')
    } finally {
      setLoading(false)
    }
  }

  if (submitted) {
    return (
      <main className="min-h-screen bg-[var(--av-surface)] px-4 py-10 flex items-center justify-center">
        <section className="w-full max-w-lg rounded-3xl border border-[var(--av-border)] bg-[var(--av-surface-elevated)] p-8 text-center shadow-xl">
          <div className="mx-auto mb-6 flex h-16 w-16 items-center justify-center rounded-2xl bg-[var(--av-success-soft)] text-[var(--av-success)]">
            <CheckCircle2 size={34} aria-hidden="true" />
          </div>
          <AvenizeMark size={38} aria-label="Avenize" className="mx-auto mb-5 text-[var(--av-primary)]" />
          <p className="mb-2 text-sm font-semibold uppercase tracking-[0.16em] text-[var(--av-primary)]">Details received</p>
          <h1 className="text-3xl font-semibold tracking-tight text-[var(--av-text)]">Thank you, {form.full_name.split(' ')[0]}.</h1>
          <p className="mx-auto mt-3 max-w-sm text-[var(--av-text-secondary)]">
            Your enquiry has been recorded. You can close this page; there is nothing else you need to do right now.
          </p>
          <Link to="/" className="mt-7 inline-flex items-center gap-2 rounded-xl bg-[var(--av-primary)] px-5 py-3 font-semibold text-white transition hover:opacity-90">
            Back to Avenize <ArrowRight size={16} aria-hidden="true" />
          </Link>
        </section>
      </main>
    )
  }

  return (
    <main className="min-h-screen bg-[var(--av-surface)] px-4 py-8 sm:py-12" data-avenize-surface="marketing-lead-capture">
      <div className="mx-auto grid w-full max-w-6xl gap-8 lg:grid-cols-[0.9fr_1.1fr] lg:items-start">
        <section className="pt-2 lg:sticky lg:top-10 lg:pt-8">
          <AvenizeMark size={48} aria-label="Avenize" className="mb-8 text-[var(--av-primary)]" />
          <div className="mb-5 inline-flex items-center gap-2 rounded-full border border-[var(--av-border)] bg-[var(--av-surface)] px-3 py-1.5 text-xs font-semibold text-[var(--av-primary)]">
            <Sparkles size={14} aria-hidden="true" /> A simpler way to run your business
          </div>
          <h1 className="max-w-xl text-4xl font-semibold leading-[1.08] tracking-tight text-[var(--av-text)] sm:text-5xl">
            Tell us what you want your business to do better.
          </h1>
          <p className="mt-5 max-w-lg text-base leading-7 text-[var(--av-text-secondary)]">
            Share a little about your business. We’ll use it to understand what matters to you and which parts of Avenize may help.
          </p>
          <div className="mt-8 grid max-w-lg gap-3 sm:grid-cols-2">
            {[
              ['One connected workspace', 'Keep customers, people, money and work together.'],
              ['A starting point that fits', 'Focus on what your business needs now.'],
              ['Clear next steps', 'Understand what deserves your attention.'],
              ['Room to grow', 'Add capabilities as your business changes.'],
            ].map(([title, description]) => (
              <div key={title} className="rounded-2xl border border-[var(--av-border)] bg-[var(--av-surface)] p-4">
                <p className="text-sm font-semibold text-[var(--av-text)]">{title}</p>
                <p className="mt-1 text-sm leading-5 text-[var(--av-text-secondary)]">{description}</p>
              </div>
            ))}
          </div>
        </section>

        <section className="rounded-3xl border border-[var(--av-border)] bg-[var(--av-surface-elevated)] p-5 shadow-xl sm:p-8">
          <div className="mb-7">
            <p className="text-xs font-semibold uppercase tracking-[0.16em] text-[var(--av-primary)]">Let’s get to know your business</p>
            <h2 className="mt-2 text-2xl font-semibold tracking-tight text-[var(--av-text)]">A few details to get started</h2>
            <p className="mt-2 text-sm text-[var(--av-text-secondary)]">Fields marked with * are required. This should take about a minute.</p>
          </div>

          <form onSubmit={handleSubmit} className="space-y-5">
            <div className="grid gap-4 sm:grid-cols-2">
              <div>
                <label htmlFor="lead-full-name" className="mb-1.5 block text-sm font-medium text-[var(--av-text)]">Your name *</label>
                <div className="relative">
                  <UserRound size={17} className="pointer-events-none absolute left-3 top-1/2 -translate-y-1/2 text-[var(--av-text-muted)]" aria-hidden="true" />
                  <input id="lead-full-name" name="name" autoComplete="name" required maxLength={160} value={form.full_name} onChange={(e) => update('full_name', e.target.value)} placeholder="Your full name" className="w-full rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] py-3 pl-10 pr-4 text-[var(--av-text)] outline-none transition focus:border-[var(--av-primary)] focus:ring-2 focus:ring-[var(--av-primary-soft)]" />
                </div>
              </div>
              <div>
                <label htmlFor="lead-company" className="mb-1.5 block text-sm font-medium text-[var(--av-text)]">Business or company</label>
                <div className="relative">
                  <Building2 size={17} className="pointer-events-none absolute left-3 top-1/2 -translate-y-1/2 text-[var(--av-text-muted)]" aria-hidden="true" />
                  <input id="lead-company" name="organization" autoComplete="organization" maxLength={180} value={form.company_name} onChange={(e) => update('company_name', e.target.value)} placeholder="Your business name" className="w-full rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] py-3 pl-10 pr-4 text-[var(--av-text)] outline-none transition focus:border-[var(--av-primary)] focus:ring-2 focus:ring-[var(--av-primary-soft)]" />
                </div>
              </div>
              <div>
                <label htmlFor="lead-email" className="mb-1.5 block text-sm font-medium text-[var(--av-text)]">Email address *</label>
                <div className="relative">
                  <Mail size={17} className="pointer-events-none absolute left-3 top-1/2 -translate-y-1/2 text-[var(--av-text-muted)]" aria-hidden="true" />
                  <input id="lead-email" name="email" type="email" autoComplete="email" required maxLength={254} value={form.email} onChange={(e) => update('email', e.target.value)} placeholder="you@yourbusiness.com" className="w-full rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] py-3 pl-10 pr-4 text-[var(--av-text)] outline-none transition focus:border-[var(--av-primary)] focus:ring-2 focus:ring-[var(--av-primary-soft)]" />
                </div>
              </div>
              <div>
                <label htmlFor="lead-phone" className="mb-1.5 block text-sm font-medium text-[var(--av-text)]">Phone or WhatsApp</label>
                <div className="relative">
                  <Phone size={17} className="pointer-events-none absolute left-3 top-1/2 -translate-y-1/2 text-[var(--av-text-muted)]" aria-hidden="true" />
                  <input id="lead-phone" name="tel" type="tel" autoComplete="tel" maxLength={40} value={form.phone} onChange={(e) => update('phone', e.target.value)} placeholder="+234 ..." className="w-full rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] py-3 pl-10 pr-4 text-[var(--av-text)] outline-none transition focus:border-[var(--av-primary)] focus:ring-2 focus:ring-[var(--av-primary-soft)]" />
                </div>
              </div>
              <div>
                <label htmlFor="lead-industry" className="mb-1.5 block text-sm font-medium text-[var(--av-text)]">What kind of business do you run?</label>
                <select id="lead-industry" value={form.industry} onChange={(e) => update('industry', e.target.value)} className="w-full rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] px-4 py-3 text-[var(--av-text)] outline-none transition focus:border-[var(--av-primary)] focus:ring-2 focus:ring-[var(--av-primary-soft)]">
                  <option value="">Choose an industry</option>
                  {INDUSTRIES.map((industry) => <option key={industry} value={industry}>{industry}</option>)}
                </select>
              </div>
              <div>
                <label htmlFor="lead-team-size" className="mb-1.5 block text-sm font-medium text-[var(--av-text)]">How many people are in your team?</label>
                <select id="lead-team-size" value={form.team_size} onChange={(e) => update('team_size', e.target.value)} className="w-full rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] px-4 py-3 text-[var(--av-text)] outline-none transition focus:border-[var(--av-primary)] focus:ring-2 focus:ring-[var(--av-primary-soft)]">
                  <option value="">Choose team size</option>
                  {TEAM_SIZES.map((size) => <option key={size.value} value={size.value}>{size.label}</option>)}
                </select>
              </div>
            </div>

            <div>
              <label htmlFor="lead-interest" className="mb-1.5 block text-sm font-medium text-[var(--av-text)]">What would you like help with?</label>
              <select id="lead-interest" value={form.interested_in} onChange={(e) => update('interested_in', e.target.value)} className="w-full rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] px-4 py-3 text-[var(--av-text)] outline-none transition focus:border-[var(--av-primary)] focus:ring-2 focus:ring-[var(--av-primary-soft)]">
                {INTERESTS.map((interest) => <option key={interest.value} value={interest.value}>{interest.label}</option>)}
              </select>
            </div>

            <div>
              <label htmlFor="lead-message" className="mb-1.5 block text-sm font-medium text-[var(--av-text)]">What would you like to improve?</label>
              <div className="relative">
                <MessageSquare size={17} className="pointer-events-none absolute left-3 top-3 text-[var(--av-text-muted)]" aria-hidden="true" />
                <textarea id="lead-message" rows={4} maxLength={3000} value={form.message} onChange={(e) => update('message', e.target.value)} placeholder="For example, keeping track of customers, following up on work, managing your team or understanding your finances..." className="w-full resize-y rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] py-3 pl-10 pr-4 text-[var(--av-text)] outline-none transition focus:border-[var(--av-primary)] focus:ring-2 focus:ring-[var(--av-primary-soft)]" />
              </div>
            </div>

            <div className="rounded-2xl bg-[var(--av-surface)] p-4">
              <label className="flex cursor-pointer items-start gap-3">
                <input type="checkbox" checked={form.marketing_opt_in} onChange={(e) => update('marketing_opt_in', e.target.checked)} className="mt-1 h-4 w-4 accent-[var(--av-primary)]" />
                <span className="text-sm leading-6 text-[var(--av-text-secondary)]">
                  I’d also like to receive occasional Avenize product news, useful business tips and updates. I can unsubscribe at any time. This is optional and does not affect my enquiry.
                </span>
              </label>
            </div>

            {error && (
              <div role="alert" className="rounded-xl border border-[var(--av-danger)]/30 bg-[var(--av-danger-soft)] px-4 py-3 text-sm text-[var(--av-danger)]">
                {error}
              </div>
            )}

            <button type="submit" disabled={loading || !form.full_name.trim() || !form.email.trim()} className="flex w-full items-center justify-center gap-2 rounded-xl bg-[var(--av-primary)] px-5 py-3.5 font-semibold text-white transition hover:opacity-90 disabled:cursor-not-allowed disabled:opacity-50">
              {loading ? 'Sending your details…' : 'Send my enquiry'} {!loading && <ArrowRight size={17} aria-hidden="true" />}
            </button>

            <p className="text-center text-xs leading-5 text-[var(--av-text-muted)]">
              By sending this form, you ask Avenize to use your details to respond to your enquiry. Read our <Link to="/privacy" className="font-medium text-[var(--av-primary)] underline underline-offset-2">Privacy Notice</Link>. Marketing updates are separate and optional.
            </p>
          </form>
        </section>
      </div>
    </main>
  )
}
