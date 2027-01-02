import { Link } from 'react-router-dom'
import MarketingFooter from '../components/MarketingFooter'
import ContactForm from '../components/ContactForm'
import { ArrowLeft, HelpCircle } from 'lucide-react'
import { AvenizeMark } from '../components/AvenizeMark'

export default function Contact() {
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
        <section className="bg-white rounded-2xl border border-black/5 p-8 sm:p-12 text-center">
          <div className="inline-flex items-center justify-center w-16 h-16 rounded-2xl bg-[var(--av-primary-soft)] mb-6">
            <AvenizeMark size={38} aria-label="Avenize" className="text-[var(--av-primary)]" />
          </div>
          <h2 className="text-2xl font-semibold tracking-tight text-[var(--av-text)] mb-3">How can we help?</h2>
          <p className="text-[var(--av-text-secondary)] mb-6 max-w-xl mx-auto leading-7">
            Send our team a message. We will use your details to respond to your enquiry.
          </p>
          <div className="max-w-md mx-auto mb-6">
            <ContactForm />
          </div>
          <p className="text-sm text-[var(--av-text-muted)] max-w-xl mx-auto">
            Please do not include payment details, passwords, or other sensitive information.
          </p>
          <Link to="/knowledge" className="mt-6 inline-flex items-center justify-center gap-2 text-sm font-medium text-[var(--av-primary)] hover:underline">
            <HelpCircle size={16} /> Visit Help Center
          </Link>
        </section>
      </main>
      <MarketingFooter />
    </div>
  )
}
