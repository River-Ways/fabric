import { Link } from 'react-router-dom'
import MarketingFooter from '../components/MarketingFooter'
import { AvenizeMark } from '../components/AvenizeMark'
import { ArrowLeft, AlertCircle, HelpCircle } from 'lucide-react'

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
          <div className="inline-flex items-center justify-center w-16 h-16 bg-amber-100 rounded-full mb-6">
            <AlertCircle className="w-8 h-8 text-[var(--av-warning)]" />
          </div>
          <h2 className="text-2xl font-bold text-black mb-3">Contact channel temporarily unavailable</h2>
          <p className="text-black mb-4 max-w-xl mx-auto">
            This page does not currently have a verified message-submission service connected. No contact form is provided here, and no message has been sent or stored by this page.
          </p>
          <p className="text-sm text-black mb-8 max-w-xl mx-auto">
            Please do not submit personal, confidential, payment, or security-sensitive information through an unverified channel. We will restore this page when an official support channel has been confirmed and tested.
          </p>
          <Link
            to="/knowledge"
            className="inline-flex items-center justify-center gap-2 px-6 py-3 bg-[var(--av-text)] text-white rounded-xl font-medium hover:bg-black/90 transition"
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
