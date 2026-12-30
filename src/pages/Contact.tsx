import { Link } from 'react-router-dom'
import MarketingFooter from '../components/MarketingFooter'
import { ArrowLeft, BookOpen, CalendarDays, HelpCircle, LockKeyhole, MessageCircle, ShieldCheck } from 'lucide-react'
import { AvenizeMark } from '../components/AvenizeMark'

const routes = [
  {
    icon: CalendarDays,
    title: 'Explore Avenize and check product fit',
    body: 'Review the published plans and feature descriptions to understand the product scope before deciding whether Avenize fits your business.',
    links: [{ label: 'View pricing', to: '/pricing' }, { label: 'Explore features', to: '/features/crm' }],
  },
  {
    icon: BookOpen,
    title: 'Get help with an existing workspace',
    body: 'Start with the Help Center for product guidance and common questions. It is the current self-service route linked from this page.',
    links: [{ label: 'Open Help Center', to: '/knowledge' }],
  },
  {
    icon: ShieldCheck,
    title: 'Privacy, security or legal questions',
    body: 'Read the published policies for the information currently available. Do not treat a policy page as a secure channel for submitting sensitive reports.',
    links: [{ label: 'Security', to: '/security' }, { label: 'Privacy', to: '/privacy' }, { label: 'Terms', to: '/terms' }],
  },
]

export default function Contact() {
  return (
    <div className="min-h-screen bg-[var(--av-color-parchment)] text-[var(--av-color-obsidian)]">
      <header className="bg-[var(--av-color-parchment)] border-b border-[var(--av-color-slate)]/20 sticky top-0 z-10">
        <div className="max-w-5xl mx-auto px-4 py-4 flex items-center justify-between">
          <Link to="/" className="inline-flex items-center gap-2 text-[var(--av-color-obsidian)] hover:text-[var(--av-color-forest)] transition">
            <ArrowLeft size={20} />
            <span className="font-medium">Home</span>
          </Link>
          <Link to="/" aria-label="Avenize home" className="inline-flex items-center gap-2">
            <AvenizeMark size={28} aria-hidden="true" className="text-[var(--av-color-forest)]" />
            <span className="font-semibold tracking-tight">Avenize</span>
          </Link>
          <Link to="/pricing" className="text-sm font-medium text-[var(--av-color-forest)]">Pricing</Link>
        </div>
      </header>

      <main className="max-w-5xl mx-auto px-4 py-12 md:py-16">
        <section className="rounded-3xl bg-[var(--av-color-parchment)] border border-[var(--av-color-slate)]/20 p-7 md:p-12 mb-6">
          <p className="text-xs font-semibold tracking-[0.16em] uppercase text-[var(--av-color-forest)] mb-4">CONTACT & NEXT STEPS</p>
          <h1 className="text-3xl md:text-5xl font-semibold tracking-tight leading-tight max-w-3xl">Find the right way forward with Avenize.</h1>
          <p className="mt-5 text-base md:text-lg leading-8 text-[var(--av-color-slate)] max-w-3xl">
            Whether you are evaluating Avenize, already use a workspace, or need to understand a policy, start with the route that matches your question.
          </p>
          <p className="mt-4 text-sm leading-6 text-[var(--av-color-slate)]">
            A direct contact form is not currently offered on this page. We will not collect your details through an unverified form or promise a response time that has not been confirmed.
          </p>
        </section>

        <section aria-labelledby="contact-routes" className="mb-6">
          <div className="mb-5">
            <p className="text-xs font-semibold tracking-[0.14em] uppercase text-[var(--av-color-slate)]">CHOOSE YOUR REASON</p>
            <h2 id="contact-routes" className="text-2xl font-semibold mt-2">Where should you start?</h2>
          </div>
          <div className="grid md:grid-cols-3 gap-4">
            {routes.map(({ icon: Icon, title, body, links }) => (
              <article key={title} className="bg-[var(--av-color-parchment)] rounded-2xl border border-[var(--av-color-slate)]/20 p-6 flex flex-col">
                <span className="w-11 h-11 rounded-xl bg-[var(--av-primary-soft)] text-[var(--av-color-forest)] flex items-center justify-center mb-5">
                  <Icon size={21} aria-hidden="true" />
                </span>
                <h3 className="text-lg font-semibold">{title}</h3>
                <p className="text-sm leading-6 text-[var(--av-color-slate)] mt-3 flex-1">{body}</p>
                <div className="flex flex-wrap gap-x-4 gap-y-2 mt-5">
                  {links.map(link => (
                    <Link key={link.to} to={link.to} className="text-sm font-semibold text-[var(--av-color-forest)] underline underline-offset-4">{link.label}</Link>
                  ))}
                </div>
              </article>
            ))}
          </div>
        </section>

        <section aria-labelledby="prepare-question" className="bg-[var(--av-color-parchment)] rounded-2xl border border-[var(--av-color-slate)]/20 p-7 md:p-9 mb-6">
          <div className="flex items-start gap-4">
            <span className="w-11 h-11 shrink-0 rounded-xl bg-[var(--av-primary-soft)] text-[var(--av-color-forest)] flex items-center justify-center">
              <MessageCircle size={21} aria-hidden="true" />
            </span>
            <div>
              <h2 id="prepare-question" className="text-xl font-semibold">What to have ready</h2>
              <p className="text-sm leading-7 text-[var(--av-color-slate)] mt-3">
                To make your next step more useful, be ready to describe the business or workspace involved, your role, the page or workflow you are asking about, and what you expected to happen. For a technical issue, include the steps to reproduce it and a non-sensitive error message.
              </p>
            </div>
          </div>
        </section>

        <section aria-labelledby="protect-information" className="bg-[var(--av-color-parchment)] rounded-2xl border border-[var(--av-color-slate)]/20 p-7 md:p-9 mb-6">
          <div className="flex items-start gap-4">
            <span className="w-11 h-11 shrink-0 rounded-xl bg-[var(--av-primary-soft)] text-[var(--av-color-forest)] flex items-center justify-center">
              <LockKeyhole size={21} aria-hidden="true" />
            </span>
            <div>
              <h2 id="protect-information" className="text-xl font-semibold">Keep sensitive information private</h2>
              <p className="text-sm leading-7 text-[var(--av-color-slate)] mt-3">
                Do not send passwords, one-time codes, payment-card details, bank credentials, private customer records or authentication tokens through general enquiry routes. Use the account's supported security controls for account access and review the privacy policy before sharing personal information.
              </p>
              <div className="mt-4 flex flex-wrap gap-4 text-sm font-semibold">
                <Link to="/security" className="text-[var(--av-color-forest)] underline underline-offset-4">Security overview</Link>
                <Link to="/privacy" className="text-[var(--av-color-forest)] underline underline-offset-4">Privacy policy</Link>
              </div>
            </div>
          </div>
        </section>

        <section aria-labelledby="what-next" className="bg-[var(--av-color-parchment)] rounded-2xl border border-[var(--av-color-slate)]/20 p-7 md:p-9 mb-6">
          <h2 id="what-next" className="text-xl font-semibold">What happens next?</h2>
          <p className="text-sm leading-7 text-[var(--av-color-slate)] mt-3">
            Choose one of the available routes above and follow the instructions on that page. Booking requests are not confirmed until the booking flow reports a successful confirmation. Reading a policy or opening the Help Center does not create a support ticket.
          </p>
          <p className="text-sm leading-7 text-[var(--av-color-slate)] mt-3">
            If your question is about whether Avenize fits your business, compare the published plans and review the relevant feature pages before creating a workspace.
          </p>
          <div className="mt-5 flex flex-wrap gap-4">
            <Link to="/features/crm" className="text-sm font-semibold text-[var(--av-color-forest)] underline underline-offset-4">Explore the platform</Link>
            <Link to="/answers" className="text-sm font-semibold text-[var(--av-color-forest)] underline underline-offset-4">Browse answers</Link>
          </div>
        </section>

        <section aria-labelledby="contact-faq" className="bg-[var(--av-color-parchment)] rounded-2xl border border-[var(--av-color-slate)]/20 p-7 md:p-9">
          <div className="flex items-center gap-3 mb-5">
            <HelpCircle size={21} className="text-[var(--av-color-forest)]" aria-hidden="true" />
            <h2 id="contact-faq" className="text-xl font-semibold">Contact questions</h2>
          </div>
          <div className="divide-y divide-black/5">
            <details className="py-4">
              <summary className="font-medium cursor-pointer">Can I submit a message from this page?</summary>
              <p className="text-sm leading-7 text-[var(--av-color-slate)] mt-3">No. A direct contact form is not currently available here. Use the self-service routes linked above where they match your need.</p>
            </details>
            <details className="py-4">
              <summary className="font-medium cursor-pointer">Where can I check plan details?</summary>
              <p className="text-sm leading-7 text-[var(--av-color-slate)] mt-3">The <Link to="/pricing" className="underline underline-offset-4">pricing page</Link> is the source for currently published plans and prices.</p>
            </details>
            <details className="py-4">
              <summary className="font-medium cursor-pointer">Does a booking request mean my appointment is confirmed?</summary>
              <p className="text-sm leading-7 text-[var(--av-color-slate)] mt-3">No. Treat an appointment as confirmed only when the booking flow explicitly displays a successful confirmation.</p>
            </details>
          </div>
        </section>
      </main>
      <div className="max-w-5xl mx-auto px-4 pb-10 text-sm text-[var(--av-color-slate)] flex items-center gap-2">
        <ShieldCheck size={16} aria-hidden="true" /> Clear routes, honest expectations and safer information sharing.
      </div>
      <MarketingFooter />
    </div>
  )
}
