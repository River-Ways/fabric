import { Link } from 'react-router-dom'
import { ArrowLeft, ShieldAlert } from 'lucide-react'
import { findLegalDocument } from '../lib/legalDocuments'

/**
 * The single legal-page shell. Every /legal/* document renders through this so
 * the version header, the change history and the counsel notice cannot drift
 * between pages (one primitive, one implementation).
 */

export function LegalPage({
  path,
  children,
}: {
  path: string
  children: React.ReactNode
}) {
  const doc = findLegalDocument(path)

  return (
    <div className="min-h-screen bg-[var(--av-surface-muted)]">
      <header className="bg-white border-b border-[var(--av-border)] sticky top-0 z-10">
        <div className="max-w-3xl mx-auto px-4 py-4 flex items-center justify-between gap-4">
          <Link
            to="/trust"
            className="flex items-center gap-2 min-h-11 text-[var(--av-text-muted)] hover:text-[var(--av-primary)] transition"
          >
            <ArrowLeft size={18} aria-hidden="true" />
            <span className="font-medium">Trust centre</span>
          </Link>
          {/* The document title is the page's single h1, below. This is a
              compact header label, so it must not be a second heading. */}
          <span className="text-base font-semibold text-[var(--av-text)] truncate">{doc?.title ?? 'Legal'}</span>
          <div className="w-24 hidden sm:block" />
        </div>
      </header>

      <main className="max-w-3xl mx-auto px-4 py-10">
        <article className="bg-white rounded-2xl shadow-[var(--av-shadow-sm)] p-6 sm:p-10">
          <h1 className="text-2xl sm:text-3xl font-bold text-[var(--av-text)] mb-3">{doc?.title}</h1>
          {doc && (
            <dl className="flex flex-wrap gap-x-6 gap-y-1 text-sm text-[var(--av-text-muted)] mb-8">
              <div className="flex gap-1.5">
                <dt>Version</dt>
                <dd className="font-medium text-[var(--av-text)]">{doc.version}</dd>
              </div>
              <div className="flex gap-1.5">
                <dt>Effective</dt>
                <dd>{doc.effectiveDate}</dd>
              </div>
              <div className="flex gap-1.5">
                <dt>Last updated</dt>
                <dd>{doc.updatedDate}</dd>
              </div>
            </dl>
          )}

          {doc?.requiresCounsel && (
            <div className="flex gap-3 rounded-xl bg-[var(--av-warning-soft)] p-4 mb-8">
              <ShieldAlert className="w-5 h-5 text-[var(--av-warning)] shrink-0 mt-0.5" aria-hidden="true" />
              <p className="text-sm text-[var(--av-text)]">
                Parts of this document describe obligations that vary by jurisdiction and have not yet been
                reviewed by qualified counsel. Avenize publishes it so its actual behaviour is disclosed,
                not as settled legal advice.
              </p>
            </div>
          )}

          <div className="space-y-8 text-[var(--av-text)]">{children}</div>

          {doc && doc.history.length > 1 && (
            <section className="mt-12 pt-8 border-t border-[var(--av-border)]">
              <h2 className="text-sm font-semibold text-[var(--av-text)] mb-3">Change history</h2>
              <ul className="space-y-2 text-sm text-[var(--av-text-muted)]">
                {doc.history.map(change => (
                  <li key={change.version}>
                    <span className="font-medium text-[var(--av-text)]">v{change.version}</span>
                    {' — '}
                    {change.date}: {change.summary}
                  </li>
                ))}
              </ul>
            </section>
          )}
        </article>

        <nav className="mt-6 flex flex-wrap gap-3 text-sm" aria-label="Other legal documents">
          <Link to="/legal/privacy" className="text-[var(--av-primary)] hover:underline">Privacy</Link>
          <Link to="/legal/terms" className="text-[var(--av-primary)] hover:underline">Terms</Link>
          <Link to="/legal/cookies" className="text-[var(--av-primary)] hover:underline">Cookies</Link>
          <Link to="/trust" className="text-[var(--av-primary)] hover:underline">All documents</Link>
        </nav>
      </main>
    </div>
  )
}

/** A titled section — keeps heading levels consistent across documents. */
export function LegalSection({ title, children }: { title: string; children: React.ReactNode }) {
  return (
    <section>
      <h2 className="text-lg font-semibold text-[var(--av-text)] mb-3">{title}</h2>
      <div className="space-y-3 text-sm leading-relaxed text-[var(--av-text)]">{children}</div>
    </section>
  )
}

/** Definition rows for factual lists (provider, purpose, retention…). */
export function LegalTable({
  columns,
  rows,
  caption,
}: {
  columns: string[]
  rows: string[][]
  caption?: string
}) {
  return (
    <div className="overflow-x-auto -mx-2 px-2">
      <table className="w-full text-sm border-collapse min-w-[34rem]">
        {caption && <caption className="sr-only">{caption}</caption>}
        <thead>
          <tr className="text-left border-b border-[var(--av-border)]">
            {columns.map(col => (
              <th key={col} scope="col" className="py-2 pr-4 font-semibold text-[var(--av-text)]">
                {col}
              </th>
            ))}
          </tr>
        </thead>
        <tbody>
          {rows.map((row, i) => (
            <tr key={i} className="border-b border-[var(--av-border)] last:border-0 align-top">
              {row.map((cell, j) => (
                <td key={j} className="py-2.5 pr-4 text-[var(--av-text-muted)]">
                  {cell}
                </td>
              ))}
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  )
}
