import { Link } from 'react-router-dom'
import { ArrowLeft, Home, Search } from 'lucide-react'

export default function NotFound() {
  return (
    <main className="min-h-screen flex items-center justify-center px-6 py-16" style={{ backgroundColor: '#F5F1E6', color: '#101614' }}>
      <section className="w-full max-w-xl text-center">
        <p className="mb-8 text-sm font-semibold tracking-[0.22em] uppercase" style={{ color: '#55615C' }}>avenize</p>

        <div className="mb-6 select-none font-semibold leading-none" aria-hidden="true" style={{ color: '#12372A', fontSize: 'clamp(5rem, 18vw, 9rem)', letterSpacing: '-0.08em' }}>
          404
        </div>

        <p className="mb-3 text-xs font-semibold tracking-[0.18em] uppercase" style={{ color: '#0F7A55' }}>
          This path has reached its end
        </p>
        <h1 className="mb-4 text-3xl font-semibold tracking-tight sm:text-4xl" style={{ color: '#101614' }}>
          Page not found
        </h1>
        <p className="mx-auto mb-9 max-w-md text-base leading-relaxed" style={{ color: '#55615C' }}>
          The page may have moved, or the address may be incomplete. Your work is still safe. Head back to your business or find the right place from here.
        </p>

        <div className="flex flex-col justify-center gap-3 sm:flex-row">
          <Link
            to="/app"
            className="inline-flex items-center justify-center gap-2 rounded-xl px-6 py-3 font-semibold transition-opacity hover:opacity-90"
            style={{ backgroundColor: '#12372A', color: '#F5F1E6' }}
          >
            <Home size={18} aria-hidden="true" />
            Go to your business
          </Link>
          <Link
            to="/"
            className="inline-flex items-center justify-center gap-2 rounded-xl border px-6 py-3 font-semibold transition-colors hover:bg-black/5"
            style={{ borderColor: '#C9D0C9', color: '#12372A' }}
          >
            <ArrowLeft size={18} aria-hidden="true" />
            Visit Avenize home
          </Link>
        </div>

        <div className="mt-10 border-t pt-6" style={{ borderColor: '#D9DED6' }}>
          <p className="mb-3 text-sm" style={{ color: '#55615C' }}>Looking for something specific?</p>
          <nav aria-label="Helpful links" className="flex flex-wrap justify-center gap-x-5 gap-y-3 text-sm font-medium">
            <Link to="/pricing" style={{ color: '#12372A' }}>Pricing</Link>
            <Link to="/login" style={{ color: '#12372A' }}>Sign in</Link>
            <Link to="/signup" style={{ color: '#12372A' }}>Create an account</Link>
            <Link to="/contact" className="inline-flex items-center gap-1" style={{ color: '#12372A' }}>
              <Search size={14} aria-hidden="true" /> Contact
            </Link>
          </nav>
        </div>
      </section>
    </main>
  )
}
