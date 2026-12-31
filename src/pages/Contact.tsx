import { AvenizeMark } from '../components/AvenizeMark'
import { useRef, useState } from 'react'
import { Link } from 'react-router-dom'
import MarketingFooter from '../components/MarketingFooter'
import { CheckCircle, Building2, User, Mail, Phone, MessageSquare } from 'lucide-react'
import { supabase } from '../lib/supabase'
import { getStoredAttribution } from '../lib/attribution'

interface ContactProps {
  source?: string
  onSuccess?: () => void
}

function reportPublicLeadFailure(): void {
  try {
    void supabase.rpc('log_public_platform_failure', {
      p_event: 'lead_capture',
      p_client_event_id: crypto.randomUUID(),
    }).then(() => undefined, () => undefined)
  } catch {
    // Best effort only: telemetry must never block the enquiry form.
  }
}

export default function Contact({ source: sourceProp, onSuccess }: ContactProps) {
  const source = sourceProp || 'contact'
  const [form, setForm] = useState({
    full_name: '',
    company_name: '',
    email: '',
    phone: '',
    message: '',
    interested_in: 'crm',
  })
  const [marketingOptIn, setMarketingOptIn] = useState(false)
  const [honeypot, setHoneypot] = useState('')
  const [submitted, setSubmitted] = useState(false)
  const [loading, setLoading] = useState(false)
  const submittingRef = useRef(false)
  const [error, setError] = useState<string | null>(null)

  const interests = [
    { value: 'crm', label: 'CRM & Sales' },
    { value: 'finance', label: 'Finance & Invoicing' },
    { value: 'projects', label: 'Projects & Tasks' },
    { value: 'hr', label: 'HR & People' },
    { value: 'full', label: 'Complete Business Suite' },
  ]

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault()
    if (submittingRef.current) return
    submittingRef.current = true
    setLoading(true)
    setError(null)

    try {
      const attribution = getStoredAttribution()
      const params = new URLSearchParams(window.location.search)

      // One server-side entry point. The browser sends the enquiry only: the
      // destination tenant, the rate-limit verdict and the consent record are
      // decided by the database.
      const { data, error: rpcError } = await supabase.rpc('submit_public_lead', {
        p_payload: {
          full_name: form.full_name.trim(),
          company_name: form.company_name.trim(),
          email: form.email.trim(),
          phone: form.phone.trim(),
          message: form.message.trim(),
          interested_in: form.interested_in,
          source,
          referrer: document.referrer || attribution?.referrer || '',
          landing_path: window.location.pathname,
          utm_source: params.get('utm_source') ?? attribution?.source ?? '',
          utm_medium: params.get('utm_medium') ?? attribution?.medium ?? '',
          utm_campaign: params.get('utm_campaign') ?? attribution?.campaign ?? '',
          utm_term: params.get('utm_term') ?? attribution?.term ?? '',
          utm_content: params.get('utm_content') ?? attribution?.content ?? '',
          marketing_opt_in: marketingOptIn,
          company_website: honeypot,
          user_agent: navigator.userAgent,
        },
      })

      const rateLimited =
        'We have already received a recent enquiry from this email address. Please wait a little while before sending another.'

      if (rpcError) {
        console.error('Lead intake failed:', rpcError)
        const message = rpcError.message || ''
        if (message.includes('LEAD_INTAKE_CLOSED')) {
          setError('We are not accepting new enquiries through this form at the moment. Please try again shortly.')
        } else if (message.includes('LEAD_RATE_LIMITED')) {
          setError(rateLimited)
        } else if (message.includes('LEAD_INVALID_EMAIL')) {
          setError('That email address does not look right. Please check it and try again.')
        } else if (message.includes('LEAD_INVALID')) {
          setError('Please include your name and a valid email address.')
        } else {
          reportPublicLeadFailure()
          setError('We could not send your details just now. Please check your connection and try again.')
        }
        return
      }

      const result = (data ?? {}) as { ok?: boolean; accepted?: boolean; error?: string }
      if (result.ok !== true) {
        setError(result.error === 'LEAD_RATE_LIMITED'
          ? rateLimited
          : 'We could not send your details just now. Please try again.')
        return
      }

      setSubmitted(true)
      onSuccess?.()
    } catch (err) {
      console.error('Lead capture error:', err)
      reportPublicLeadFailure()
      setError('We could not send your details just now. Please check your connection and try again.')
    } finally {
      submittingRef.current = false
      setLoading(false)
    }
  }

  if (submitted) {
    return (
    <>
      <div data-avenize-perspective="see-understand-decide-act-learn-improve" className="min-h-screen bg-[var(--av-primary)] flex items-center justify-center p-4">
        <div className="bg-[var(--av-surface-elevated)] rounded-2xl p-8 max-w-md w-full text-center shadow-2xl">
          <div className="w-20 h-20 rounded-full bg-[var(--av-success-soft)] flex items-center justify-center mx-auto mb-6">
            <CheckCircle size={40} className="text-[var(--av-success)]" />
          </div>
          <h2 className="text-2xl font-bold text-[var(--av-text)] mb-2">Thank You!</h2>
          <p className="text-[var(--av-text)] mb-6">
            We've received your enquiry and will review it shortly.
          </p>
          <div className="bg-[var(--av-primary-soft)] rounded-xl p-4 text-left">
            <p className="text-sm text-[var(--av-primary)]">
              <strong>What happens next:</strong>
            </p>
            <ul className="mt-2 space-y-1 text-sm text-[var(--av-primary)]">
              <li>1. Our team will review your requirements</li>
              <li>2. A team member will review your enquiry and reply with next steps</li>
              <li>3. If a walkthrough would help, we'll arrange one with you</li>
            </ul>
          </div>
          <Link
            to="/"
            className="mt-6 inline-block text-[var(--av-text)] hover:text-[var(--av-primary)] text-sm underline"
          >
            Back to Avenize
          </Link>
        </div>
      </div>
      <MarketingFooter />
    </>
    )
  }

  return (
    <>
    <div className="min-h-screen bg-[var(--av-primary)] flex items-center justify-center p-4">
      <div className="bg-[var(--av-surface-elevated)] rounded-2xl p-8 max-w-md w-full shadow-2xl">
        <div className="text-center mb-8">
          <AvenizeMark size={48} aria-label="Avenize" className="text-[var(--av-primary)] mx-auto mb-4" />
          <h1 className="text-2xl font-bold text-[var(--av-text)]">Get Started with Avenize</h1>
          <p className="text-[var(--av-text)] mt-2">Tell us about your business and we'll help you get started</p>
        </div>

        <form onSubmit={handleSubmit} className="space-y-4">
          <div>
            <label className="block text-sm font-medium text-[var(--av-text)] mb-1">Full Name *</label>
            <div className="relative">
              <User size={18} className="absolute left-3 top-1/2 -translate-y-1/2 text-[var(--av-text)]" />
              <input
                type="text"
                required
                value={form.full_name}
                onChange={(e) => setForm({ ...form, full_name: e.target.value })}
                className="w-full pl-10 pr-4 py-3 rounded-xl border border-[var(--av-border-strong)] focus:ring-2 focus:ring-[var(--av-primary)] focus:border-[var(--av-primary)]"
                placeholder="Chinedu Okafor"
              />
            </div>
          </div>

          <div>
            <label className="block text-sm font-medium text-[var(--av-text)] mb-1">Company Name *</label>
            <div className="relative">
              <Building2 size={18} className="absolute left-3 top-1/2 -translate-y-1/2 text-[var(--av-text)]" />
              <input
                type="text"
                required
                value={form.company_name}
                onChange={(e) => setForm({ ...form, company_name: e.target.value })}
                className="w-full pl-10 pr-4 py-3 rounded-xl border border-[var(--av-border-strong)] focus:ring-2 focus:ring-[var(--av-primary)] focus:border-[var(--av-primary)]"
                placeholder="TechCorp Nigeria Ltd"
              />
            </div>
          </div>

          <div>
            <label className="block text-sm font-medium text-[var(--av-text)] mb-1">Email *</label>
            <div className="relative">
              <Mail size={18} className="absolute left-3 top-1/2 -translate-y-1/2 text-[var(--av-text)]" />
              <input
                type="email"
                required
                value={form.email}
                onChange={(e) => setForm({ ...form, email: e.target.value })}
                className="w-full pl-10 pr-4 py-3 rounded-xl border border-[var(--av-border-strong)] focus:ring-2 focus:ring-[var(--av-primary)] focus:border-[var(--av-primary)]"
                placeholder="chinedu@techcorp.ng"
              />
            </div>
          </div>

          <div>
            <label className="block text-sm font-medium text-[var(--av-text)] mb-1">Phone Number</label>
            <div className="relative">
              <Phone size={18} className="absolute left-3 top-1/2 -translate-y-1/2 text-[var(--av-text)]" />
              <input
                type="tel"
                value={form.phone}
                onChange={(e) => setForm({ ...form, phone: e.target.value })}
                className="w-full pl-10 pr-4 py-3 rounded-xl border border-[var(--av-border-strong)] focus:ring-2 focus:ring-[var(--av-primary)] focus:border-[var(--av-primary)]"
                placeholder="08012345678"
              />
            </div>
          </div>

          <div>
            <label className="block text-sm font-medium text-[var(--av-text)] mb-1">Interested In</label>
            <select
              value={form.interested_in}
              onChange={(e) => setForm({ ...form, interested_in: e.target.value })}
              className="w-full px-4 py-3 rounded-xl border border-[var(--av-border-strong)] focus:ring-2 focus:ring-[var(--av-primary)] focus:border-[var(--av-primary)]"
            >
              {interests.map(i => (
                <option key={i.value} value={i.value}>{i.label}</option>
              ))}
            </select>
          </div>

          <div>
            <label className="block text-sm font-medium text-[var(--av-text)] mb-1">Message</label>
            <div className="relative">
              <MessageSquare size={18} className="absolute left-3 top-3 text-[var(--av-text)]" />
              <textarea
                value={form.message}
                onChange={(e) => setForm({ ...form, message: e.target.value })}
                rows={3}
                className="w-full pl-10 pr-4 py-3 rounded-xl border border-[var(--av-border-strong)] focus:ring-2 focus:ring-[var(--av-primary)] focus:border-[var(--av-primary)]"
                placeholder="Tell us about your business needs..."
              />
            </div>
          </div>

          {/* Hidden from people; a bot fills it. The server discards silently. */}
          <div className="hidden" aria-hidden="true">
            <label htmlFor="company_website">Company website</label>
            <input
              id="company_website"
              name="company_website"
              type="text"
              tabIndex={-1}
              autoComplete="off"
              value={honeypot}
              onChange={(e) => setHoneypot(e.target.value)}
            />
          </div>

          <label className="flex items-start gap-3 text-sm text-[var(--av-text-muted)]">
            <input
              type="checkbox"
              checked={marketingOptIn}
              onChange={(e) => setMarketingOptIn(e.target.checked)}
              className="mt-0.5 h-4 w-4 rounded border-[var(--av-border-strong)]"
            />
            <span>
              Send me occasional product updates. This is optional and separate from your enquiry — we will
              still reply if you leave it unticked.
            </span>
          </label>


          {error && (
            <div
              role="alert"
              className="rounded-xl bg-[var(--av-danger-soft)] border border-[var(--av-danger)]/20 px-4 py-3 text-sm text-[var(--av-danger)]"
            >
              {error}
            </div>
          )}

          <button
            type="submit"
            disabled={loading}
            className="w-full py-3 bg-[var(--av-primary)] text-white font-semibold rounded-xl hover:shadow-lg transition disabled:opacity-50"
          >
            {loading ? (
              <span className="flex items-center justify-center gap-2">
                <svg className="animate-spin h-5 w-5" viewBox="0 0 24 24">
                  <circle className="opacity-25" cx="12" cy="12" r="10" stroke="currentColor" strokeWidth="4" fill="none" />
                  <path className="opacity-75" fill="currentColor" d="M4 12a8 8 0 018-8V0C5.373 0 0 5.373 0 12h4z" />
                </svg>
                Submitting...
              </span>
            ) : (
              'Send Enquiry'
            )}
          </button>


        </form>

        <p className="text-center text-xs text-[var(--av-text)] mt-6">
          By submitting, you acknowledge our <Link to="/privacy" className="underline hover:text-[var(--av-primary)]">Privacy Policy</Link> and <Link to="/terms" className="underline hover:text-[var(--av-primary)]">Terms of Service</Link>.
        </p>
      </div>
    </div>
    <MarketingFooter />
    </>
  )
}
