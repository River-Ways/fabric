import { Link } from 'react-router-dom'
import { ArrowLeft, Home, Search } from 'lucide-react'

export default function NotFound() {
  return (
    <main className="min-h-screen flex items-center justify-center bg-[var(--av-home-bg)] px-6 py-16 text-[var(--av-text)]">
      <section className="w-full max-w-xl text-center">
        <p className="mb-8 text-sm font-semibold tracking-[0.22em] uppercase text-[var(--av-text-secondary)]">avenize</p>

        <div
          className="mb-6 select-none font-semibold leading-none text-[var(--av-primary)]"
          aria-hidden="true"
          style={{ fontSize: 'clamp(5rem, 18vw, 9rem)', letterSpacing: '-0.08em' }}
        >
          404
        </div>

        <p className="mb-3 text-xs font-semibold tracking-[0.18em] uppercase text-[var(--av-success)]">
          This path has reached its end
        </p>
        <h1 className="mb-4 text-3xl font-semibold tracking-tight text-[var(--av-text)] sm:text-4xl">
          Page not found
        </h1>
        <p className="mx-auto mb-9 max-w-md text-base leading-relaxed text-[var(--av-text-secondary)]">
          The page may have moved, or the address may be incomplete. Your work is still safe. Head back to your business or find the right place from here.
        </p>

        <div className="flex flex-col justify-center gap-3 sm:flex-row">
          <Link
            to="/app"
            className="inline-flex items-center justify-center gap-2 rounded-xl bg-[var(--av-primary)] px-6 py-3 font-semibold text-[var(--av-surface)] transition-opacity hover:opacity-90"
          >
            <Home size={18} aria-hidden="true" />
            Go to your business
          </Link>
          <Link
            to="/"
            className="inline-flex items-center justify-center gap-2 rounded-xl border border-[var(--av-border-strong)] px-6 py-3 font-semibold text-[var(--av-primary)] transition-colors hover:bg-[var(--av-primary-subtle)]"
          >
            <ArrowLeft size={18} aria-hidden="true" />
            Visit Avenize home
          </Link>
        </div>

        <div className="mt-10 border-t border-[var(--av-border)] pt-6">
          <p className="mb-3 text-sm text-[var(--av-text-secondary)]">Looking for something specific?</p>
          <nav aria-label="Helpful links" className="flex flex-wrap justify-center gap-x-5 gap-y-3 text-sm font-medium">
            <Link to="/pricing" className="text-[var(--av-primary)]">Pricing</Link>
            <Link to="/login" className="text-[var(--av-primary)]">Sign in</Link>
            <Link to="/signup" className="text-[var(--av-primary)]">Create an account</Link>
            <Link to="/contact" className="inline-flex items-center gap-1 text-[var(--av-primary)]">
              <Search size={14} aria-hidden="true" /> Contact
            </Link>
          </nav>
        </div>
      </section>
    </main>
  )
}
