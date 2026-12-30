import { Link } from 'react-router-dom'
import { ArrowLeft, Mail, HelpCircle, Book, FileText } from 'lucide-react'
import { useLocale } from '../lib/LocaleContext'

const FAQ_ITEMS = [
  {
    q: 'Do I need an IT person to set this up?',
    a: 'No. Avenize is designed for owner-led setup, so you can create your workspace and add your business details without an implementation consultant. How long setup takes depends on your business and the modules you choose.',
  },
  {
    q: 'What if my field staff have bad internet on site?',
    a: 'Attendance and field-visit events can be queued on the device while offline and synced when the connection returns. Offline support does not cover every screen or photo and file upload. SMS delivery is not available in this deployment; use in-app and email notifications where configured.',
  },
  {
    q: 'Does this replace my accountant?',
    a: 'No. Avenize helps you keep day-to-day business information and workflows organised, but it does not replace your accountant or tax adviser. Confirm tax treatment, statutory filings and any accounting-system export requirements with your accountant before relying on a workflow.',
  },
  {
    q: 'My team uses chat apps. Won’t they just ignore this?',
    a: 'Avenize brings team communication and work workflows into the same workspace. The records and actions connected to a message depend on the workflow and modules enabled, so check that the specific job, invoice or stock process your team needs is supported before rolling it out.',
  },
  {
    q: 'Can my subscription price change?',
    a: 'Your subscription renews according to the plan and terms shown when you subscribed. Some founding subscriptions may include a price lock; it applies only where it is explicitly part of your subscription terms. A future catalog price must not silently change an existing locked renewal price. Contact us if you need help confirming what applies to your account.',
  },
]

const HELP_RESOURCES = [
  {
    icon: Book,
    title: 'Guides & Answers',
    description: 'Browse available guides for common business workflows',
    link: '/app/knowledge',
  },
  {
    icon: FileText,
    title: 'API Documentation',
    description: 'Reference material for API capabilities available to your account',
    link: '/app/api',
  },
]

export default function HelpCenter() {
  const { translations } = useLocale()
  const tr = (key: string, fallback: string) => (translations as unknown as Record<string, string>)?.[key] || fallback

  return (
    <div className="min-h-screen bg-[var(--av-color-parchment)] text-[var(--av-color-obsidian)]">
      <header className="bg-[var(--av-color-forest)] border-b border-[var(--av-color-slate)]/30">
        <div className="max-w-4xl mx-auto px-4 py-4">
          <Link
            to="/"
            className="inline-flex items-center gap-2 text-[var(--av-color-parchment)] hover:text-[var(--av-color-parchment)]/80 text-sm transition"
          >
            <ArrowLeft size={16} />
            {tr('backToAvenize', 'Back to Avenize')}
          </Link>
        </div>
      </header>

      <section className="py-16 px-4">
        <div className="max-w-3xl mx-auto text-center">
          <div className="inline-flex items-center justify-center w-16 h-16 rounded-full bg-[var(--av-color-forest)]/10 mb-6">
            <HelpCircle className="w-8 h-8 text-[var(--av-color-forest)]" />
          </div>
          <h1 className="font-[var(--av-font-display)] text-4xl font-semibold text-[var(--av-color-obsidian)] mb-4">
            {tr('helpTitle', 'How can we help you?')}
          </h1>
          <p className="text-lg text-[var(--av-color-slate)] mb-8">
            {tr('helpSubtitle', 'Find answers to common questions, or get in touch with our team.')}
          </p>
        </div>
      </section>

      <section className="py-12 px-4 bg-[var(--av-color-parchment)]">
        <div className="max-w-3xl mx-auto">
          <h2 className="font-[var(--av-font-display)] text-2xl font-semibold text-[var(--av-color-obsidian)] mb-8 text-center">
            {tr('faqTitle', 'Frequently Asked Questions')}
          </h2>
          <div className="space-y-4">
            {FAQ_ITEMS.map((item) => (
              <article
                key={item.q}
                className="bg-[var(--av-color-parchment)] border border-[var(--av-color-slate)]/20 rounded-xl p-6 shadow-sm"
              >
                <h3 className="font-semibold text-[var(--av-color-obsidian)] mb-2">{item.q}</h3>
                <p className="text-[var(--av-color-slate)] leading-relaxed">{item.a}</p>
              </article>
            ))}
          </div>
        </div>
      </section>

      <section className="py-12 px-4">
        <div className="max-w-3xl mx-auto">
          <h2 className="font-[var(--av-font-display)] text-2xl font-semibold text-[var(--av-color-obsidian)] mb-8 text-center">
            {tr('resourcesTitle', 'More Resources')}
          </h2>
          <div className="grid md:grid-cols-2 gap-4">
            {HELP_RESOURCES.map((resource) => {
              const Icon = resource.icon
              return (
                <Link
                  key={resource.title}
                  to={resource.link}
                  className="bg-[var(--av-color-parchment)] border border-[var(--av-color-slate)]/20 rounded-xl p-6 hover:shadow-md transition group"
                >
                  <div className="w-10 h-10 rounded-lg bg-[var(--av-color-forest)]/10 flex items-center justify-center mb-4 group-hover:bg-[var(--av-color-forest)]/15 transition">
                    <Icon className="w-5 h-5 text-[var(--av-color-forest)]" />
                  </div>
                  <h3 className="font-semibold text-[var(--av-color-obsidian)] mb-1">{resource.title}</h3>
                  <p className="text-sm text-[var(--av-color-slate)]">{resource.description}</p>
                </Link>
              )
            })}
          </div>
        </div>
      </section>

      <section className="py-16 px-4 bg-[var(--av-color-forest)] text-[var(--av-color-parchment)]">
        <div className="max-w-3xl mx-auto text-center">
          <h2 className="font-[var(--av-font-display)] text-2xl font-semibold mb-4">
            {tr('stillNeedHelp', 'Still need help?')}
          </h2>
          <p className="text-[var(--av-color-parchment)]/85 mb-8">
            {tr('contactSubtitle', 'Our verified support intake is not available yet. Check the Contact page for current status.')}
          </p>
          <Link
            to="/contact"
            className="inline-flex items-center gap-2 px-6 py-3 bg-[var(--av-color-parchment)] text-[var(--av-color-forest)] font-semibold rounded-lg hover:brightness-95 transition"
          >
            <Mail size={18} />
            {tr('contactSupport', 'Contact Support')}
          </Link>
        </div>
      </section>

      <footer className="py-8 px-4 bg-[var(--av-color-forest)] text-[var(--av-color-parchment)]/80 text-sm">
        <div className="max-w-4xl mx-auto text-center">
          <p>&copy; {new Date().getFullYear()} Avenize. {tr('allRights', 'All rights reserved.')}</p>
          <div className="flex items-center justify-center gap-4 mt-4">
            <Link to="/privacy" className="hover:text-[var(--av-color-parchment)] transition">{tr('privacy', 'Privacy')}</Link>
            <Link to="/terms" className="hover:text-[var(--av-color-parchment)] transition">{tr('terms', 'Terms')}</Link>
            <Link to="/cookies" className="hover:text-[var(--av-color-parchment)] transition">{tr('cookies', 'Cookies')}</Link>
          </div>
        </div>
      </footer>
    </div>
  )
}
