import { AvenizeMark } from './AvenizeMark'
import { Link } from 'react-router-dom'

/** Shared public-site footer keeps the marketing and checkout journey in one brand system. */
export default function MarketingFooter() {
  return (
    <footer data-avenize-surface="public" className="border-t border-black/10 bg-white text-[var(--av-text)]">
      <div className="mx-auto grid max-w-7xl gap-8 px-4 py-10 sm:px-6 md:grid-cols-[1.4fr_1fr_1fr] md:items-start">
        <div className="max-w-sm">
          <Link to="/" aria-label="Avenize home" className="inline-flex items-center gap-2.5">
            <AvenizeMark size={30} aria-label="Avenize" />
            <span className="text-base font-semibold tracking-tight">Avenize</span>
          </Link>
          <p className="mt-3 max-w-xs text-sm leading-6 text-[var(--av-text-muted)]">The Avenue for Business. The Business Operating System. See what matters, understand what is connected, and move the business forward.</p>
          <p className="mt-4 text-xs text-[var(--av-text-muted)]">Built for doers who want better results.</p>
        </div>
        <div>
          <h2 className="text-xs font-semibold uppercase tracking-[0.14em] text-[var(--av-text-muted)]">Explore</h2>
          <nav className="mt-3 flex flex-col items-start gap-2.5 text-sm" aria-label="Explore Avenize">
            <Link className="hover:text-[var(--av-primary)]" to="/pricing">Pricing</Link>
            <Link className="hover:text-[var(--av-primary)]" to="/resources">Resources</Link>
            <Link className="hover:text-[var(--av-primary)]" to="/answers">Answers</Link>
            <Link className="hover:text-[var(--av-primary)]" to="/compare">Compare solutions</Link>
          </nav>
        </div>
        <div>
          <h2 className="text-xs font-semibold uppercase tracking-[0.14em] text-[var(--av-text-muted)]">Trust & support</h2>
          <nav className="mt-3 flex flex-col items-start gap-2.5 text-sm" aria-label="Legal and support">
            <Link className="hover:text-[var(--av-primary)]" to="/knowledge">Help centre</Link>
            <Link className="hover:text-[var(--av-primary)]" to="/contact">Contact</Link>
            <Link className="hover:text-[var(--av-primary)]" to="/privacy">Privacy</Link>
            <Link className="hover:text-[var(--av-primary)]" to="/terms">Terms</Link>
            <Link className="hover:text-[var(--av-primary)]" to="/cookies">Cookies</Link>
          </nav>
        </div>
      </div>
      <div className="border-t border-black/5">
        <div className="mx-auto flex max-w-7xl flex-col gap-2 px-4 py-4 text-xs text-[var(--av-text-muted)] sm:px-6 sm:flex-row sm:items-center sm:justify-between">
          <span>© {new Date().getFullYear()} Avenize. All rights reserved.</span>
          <span>One connected view of the business.</span>
        </div>
      </div>
    </footer>
  )
}
