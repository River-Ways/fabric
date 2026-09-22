import { Link } from 'react-router-dom'
import { ArrowLeft, ShieldCheck, FileText, Lock, Database, CreditCard, Cpu } from 'lucide-react'
import { LEGAL_DOCUMENTS, type LegalDocument } from '../lib/legalDocuments'

const GROUP_ICON: Record<LegalDocument['group'], typeof FileText> = {
  Privacy: Lock,
  Terms: FileText,
  Trust: ShieldCheck,
  Data: Database,
  Billing: CreditCard,
}

const GROUP_ORDER: LegalDocument['group'][] = ['Trust', 'Privacy', 'Terms', 'Data', 'Billing']

const GROUP_BLURB: Record<LegalDocument['group'], string> = {
  Trust: 'How the platform behaves and where AI is involved.',
  Privacy: 'What we collect, why, and how you control it.',
  Terms: 'The agreement between you and Avenize.',
  Data: 'Where data lives, who processes it, and how it leaves.',
  Billing: 'Payments, refunds and cancellation.',
}

/**
 * Trust centre — the single entry point for every legal and trust document.
 *
 * The footer links a curated subset; this hub is the complete index, grouped so
 * a reader can find the right document without scanning an alphabetical list.
 */
export default function Trust() {
  return (
    <div className="min-h-screen bg-[var(--av-surface-muted)]">
      <header className="bg-white border-b border-[var(--av-border)]">
        <div className="max-w-4xl mx-auto px-4 py-4 flex items-center gap-3">
          <Link
            to="/"
            className="flex items-center gap-2 min-h-11 text-[var(--av-text-muted)] hover:text-[var(--av-primary)] transition"
          >
            <ArrowLeft size={18} aria-hidden="true" />
            <span className="font-medium">Avenize</span>
          </Link>
        </div>
      </header>

      <main className="max-w-4xl mx-auto px-4 py-12">
        <div className="mb-10">
          <div className="inline-flex items-center justify-center w-14 h-14 rounded-2xl bg-[var(--av-primary-soft)] mb-4">
            <ShieldCheck className="w-7 h-7 text-[var(--av-primary)]" aria-hidden="true" />
          </div>
          <h1 className="text-3xl font-bold text-[var(--av-text)] mb-3">Trust centre</h1>
          <p className="text-[var(--av-text-muted)] max-w-2xl">
            Every policy that governs how Avenize handles your business, your data and your payments.
            Each document states its version and effective date, and each one describes what the
            product actually does.
          </p>
        </div>

        <div className="space-y-10">
          {GROUP_ORDER.map(group => {
            const docs = LEGAL_DOCUMENTS.filter(d => d.group === group)
            if (docs.length === 0) return null
            const Icon = GROUP_ICON[group]
            return (
              <section key={group}>
                <div className="flex items-center gap-2 mb-1">
                  <Icon className="w-4 h-4 text-[var(--av-text-muted)]" aria-hidden="true" />
                  <h2 className="text-sm font-semibold uppercase tracking-wide text-[var(--av-text-muted)]">
                    {group}
                  </h2>
                </div>
                <p className="text-sm text-[var(--av-text-muted)] mb-4">{GROUP_BLURB[group]}</p>
                <ul className="grid sm:grid-cols-2 gap-3">
                  {docs.map(doc => (
                    <li key={doc.path}>
                      <Link
                        to={doc.path}
                        className="block h-full rounded-xl bg-white p-4 shadow-[var(--av-shadow-sm)] hover:shadow-[var(--av-shadow-md)] transition-shadow"
                      >
                        <div className="flex items-start justify-between gap-3">
                          <h3 className="font-semibold text-[var(--av-text)]">{doc.title}</h3>
                          <span className="text-xs text-[var(--av-text-muted)] shrink-0">v{doc.version}</span>
                        </div>
                        <p className="text-sm text-[var(--av-text-muted)] mt-1">{doc.summary}</p>
                        {doc.requiresCounsel && (
                          <p className="text-xs text-[var(--av-warning)] mt-2">Pending legal review</p>
                        )}
                      </Link>
                    </li>
                  ))}
                </ul>
              </section>
            )
          })}
        </div>

        <section className="mt-12 rounded-2xl bg-white p-6 shadow-[var(--av-shadow-sm)]">
          <div className="flex items-center gap-2 mb-2">
            <Cpu className="w-4 h-4 text-[var(--av-text-muted)]" aria-hidden="true" />
            <h2 className="font-semibold text-[var(--av-text)]">Questions about any of this</h2>
          </div>
          <p className="text-sm text-[var(--av-text-muted)]">
            Contact us through the{' '}
            <Link to="/contact" className="text-[var(--av-primary)] hover:underline">
              contact form
            </Link>{' '}
            for privacy, security, billing or data requests. The{' '}
            <Link to="/legal/contact" className="text-[var(--av-primary)] hover:underline">
              contact policy
            </Link>{' '}
            explains what to include for each kind of request.
          </p>
        </section>
      </main>
    </div>
  )
}
