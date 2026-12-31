import { useState, type FormEvent } from 'react'
import { Link } from 'react-router-dom'
import MarketingFooter from '../components/MarketingFooter'
import { ArrowLeft, CheckCircle, HelpCircle, Send } from 'lucide-react'
import { AvenizeMark } from '../components/AvenizeMark'
import { supabase } from '../lib/supabase'

export default function Contact() {
  const [fullName, setFullName] = useState('')
  const [email, setEmail] = useState('')
  const [companyName, setCompanyName] = useState('')
  const [message, setMessage] = useState('')
  const [loading, setLoading] = useState(false)
  const [submitted, setSubmitted] = useState(false)
  const [error, setError] = useState<string | null>(null)

  const handleSubmit = async (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault()
    if (loading) return

    setLoading(true)
    setError(null)

    try {
      const { error: insertError } = await supabase.from('leads').insert({
        full_name: fullName.trim(),
        email: email.trim(),
        company_name: companyName.trim() || null,
        message: message.trim(),
        source: 'website_contact',
        referrer: document.referrer || null,
        metadata: { page_path: window.location.pathname },
      })

      if (insertError) {
        console.error('[Contact] Message submission failed:', insertError)
        setError('Your message could not be saved. Please try again in a moment.')
        return
      }

      setSubmitted(true)
    } catch (submissionError) {
      console.error('[Contact] Message submission failed:', submissionError)
      setError('We could not connect to receive your message. Please check your connection and try again.')
    } finally {
      setLoading(false)
    }
  }

  return (
    <div className="min-h-screen bg-[#F8F9FA]">
      <header className="bg-white border-b border-black/5 sticky top-0 z-10">
        <div className="max-w-4xl mx-auto px-4 py-4 flex items-center justify-between">
          <Link to="/" className="flex items-center gap-2 text-black hover:text-[var(--av-primary)] transition">
            <ArrowLeft size={20} />
            <span className="font-medium">Back</span>
          </Link>
          <h1 className="text-lg font-semibold text-black">Contact Us</h1>
          <div className="w-20" aria-hidden="true" />
        </div>
      </header>

      <main className="max-w-3xl mx-auto px-4 py-12">
        <section className="bg-white rounded-2xl border border-black/5 p-8 sm:p-12">
          <div className="text-center">
            <div className="inline-flex items-center justify-center w-16 h-16 rounded-2xl bg-[var(--av-primary-soft)] mb-6">
              <AvenizeMark size={38} aria-label="Avenize" className="text-[var(--av-primary)]" />
            </div>
            <h2 className="text-2xl font-semibold tracking-tight text-[var(--av-text)] mb-3">How can we help?</h2>
            <p className="text-[var(--av-text-secondary)] mb-8 max-w-xl mx-auto leading-7">
              Send our team a message. Please do not include passwords, payment-card details, or other sensitive information.
            </p>
          </div>

          {submitted ? (
            <div role="status" className="rounded-xl bg-[var(--av-success-soft)] p-6 text-center">
              <CheckCircle size={36} className="text-[var(--av-success)] mx-auto mb-3" />
              <h3 className="text-lg font-semibold text-[var(--av-text)]">Your message has been received</h3>
              <p className="text-sm text-[var(--av-text-secondary)] mt-2">
                Your message was saved successfully for the Avenize team to review.
              </p>
            </div>
          ) : (
            <form onSubmit={handleSubmit} className="space-y-5" aria-busy={loading}>
              <div>
                <label htmlFor="contact-full-name" className="block text-sm font-medium text-[var(--av-text)] mb-1">Full name *</label>
                <input id="contact-full-name" name="full_name" autoComplete="name" required maxLength={120}
                  value={fullName} onChange={event => setFullName(event.target.value)}
                  className="w-full rounded-xl border border-[var(--av-border-strong)] px-4 py-3"
                  placeholder="Your name" />
              </div>
              <div>
                <label htmlFor="contact-email" className="block text-sm font-medium text-[var(--av-text)] mb-1">Email *</label>
                <input id="contact-email" name="email" type="email" autoComplete="email" required maxLength={254}
                  value={email} onChange={event => setEmail(event.target.value)}
                  className="w-full rounded-xl border border-[var(--av-border-strong)] px-4 py-3"
                  placeholder="you@company.com" />
              </div>
              <div>
                <label htmlFor="contact-company" className="block text-sm font-medium text-[var(--av-text)] mb-1">Business name</label>
                <input id="contact-company" name="company_name" autoComplete="organization" maxLength={160}
                  value={companyName} onChange={event => setCompanyName(event.target.value)}
                  className="w-full rounded-xl border border-[var(--av-border-strong)] px-4 py-3"
                  placeholder="Your business (optional)" />
              </div>
              <div>
                <label htmlFor="contact-message" className="block text-sm font-medium text-[var(--av-text)] mb-1">How can we help? *</label>
                <textarea id="contact-message" name="message" required minLength={3} maxLength={4000} rows={5}
                  value={message} onChange={event => setMessage(event.target.value)}
                  className="w-full rounded-xl border border-[var(--av-border-strong)] px-4 py-3"
                  placeholder="Tell us what you need help with..." />
              </div>

              {error && <div role="alert" className="rounded-xl bg-[var(--av-danger-soft)] border border-[var(--av-danger)]/20 px-4 py-3 text-sm text-[var(--av-danger)]">{error}</div>}

              <button type="submit" disabled={loading || !fullName.trim() || !email.trim() || message.trim().length < 3}
                className="w-full inline-flex items-center justify-center gap-2 rounded-xl bg-[var(--av-primary)] px-6 py-3 font-semibold text-white transition disabled:opacity-50">
                <Send size={17} />
                {loading ? 'Sending message…' : 'Send message'}
              </button>
            </form>
          )}

          <div className="mt-8 border-t border-black/5 pt-6 text-center">
            <Link to="/knowledge" className="inline-flex items-center justify-center gap-2 text-sm text-[var(--av-text-secondary)] hover:text-[var(--av-primary)]">
              <HelpCircle size={17} />
              Visit the Help Center
            </Link>
          </div>
        </section>
      </main>
      <MarketingFooter />
    </div>
  )
}
