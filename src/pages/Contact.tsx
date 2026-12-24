import { Link } from 'react-router-dom'
import MarketingFooter from '../components/MarketingFooter'
import { ArrowLeft, HelpCircle } from 'lucide-react'
import { AvenizeMark } from '../components/AvenizeMark'

export default function Contact() {
  return (
    <div className="min-h-screen bg-[var(--av-color-parchment)]">
      <header className="bg-[var(--av-color-parchment)] border-b border-[var(--av-border)] sticky top-0 z-10">
        <div className="max-w-4xl mx-auto px-4 py-4 flex items-center justify-between">
          <Link to="/" className="flex items-center gap-2 text-[var(--av-color-obsidian)] hover:text-[var(--av-primary)] transition">
            <ArrowLeft size={20} />
            <span className="font-medium">Back</span>
          </Link>
          <h1 className="text-lg font-semibold text-[var(--av-color-obsidian)]">Contact Us</h1>
          <div className="w-20" aria-hidden="true" />
        </div>
      </header>

      <main className="max-w-3xl mx-auto px-4 py-12">
        <section className="bg-[var(--av-color-parchment)] rounded-2xl border border-[var(--av-border)] p-8 sm:p-12 text-center">
          <div className="inline-flex items-center justify-center w-16 h-16 rounded-2xl bg-[var(--av-primary-soft)] mb-6">
            <AvenizeMark size={38} aria-label="avenize" className="text-[var(--av-primary)]" />
          </div>
          <h2 className="text-2xl font-semibold tracking-tight text-[var(--av-text)] mb-3">How can we help?</h2>
          <p className="text-[var(--av-text-secondary)] mb-4 max-w-xl mx-auto leading-7">
            We want to make sure every message reaches a monitored team. Our verified contact form is being prepared; until it is ready, the Help Center is the safest place to start.
          </p>
          <p className="text-sm text-[var(--av-text-muted)] mb-8 max-w-xl mx-auto">
            Please do not send payment details, passwords, or other sensitive information through an unverified channel.
          </p>
          <Link
            to="/knowledge"
            className="inline-flex items-center justify-center gap-2 px-6 py-3 bg-[var(--av-text)] text-[var(--av-color-parchment)] rounded-xl font-medium hover:bg-black/90 transition"
          >
            <HelpCircle size={18} />
            Visit Help Center
          </Link>
        </section>
      </main>
      <MarketingFooter />
    </div>
  )
}
