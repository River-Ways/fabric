import { Link } from 'react-router-dom'
import { Home, ArrowLeft, Search } from 'lucide-react'

export default function NotFound() {
  return (
    <div className="min-h-screen bg-[var(--av-home-bg)] flex items-center justify-center p-4">
      <main className="text-center max-w-md">
        {/* 404 Graphic */}
        <div className="mb-8">
          <div className="text-[120px] font-bold text-transparent bg-clip-text leading-none" style={{ WebkitTextStroke: '2px rgba(21,56,44,.18)' }}>
            404
          </div>
          <div className="flex justify-center gap-2 -mt-4">
            <span className="text-6xl">🔍</span>
          </div>
        </div>

        {/* Message */}
        <h1 className="text-2xl font-bold text-[var(--av-text)] mb-2">
          Page Not Found
        </h1>
        <p className="text-[var(--av-text-secondary)] mb-8">
          Sorry, we couldn't find the page you're looking for. It might have been moved or doesn't exist.
        </p>

        {/* Actions */}
        <div className="flex flex-col sm:flex-row gap-3 justify-center">
          <Link
            to="/"
            className="inline-flex items-center justify-center gap-2 px-6 py-3 bg-[var(--av-text)] text-[var(--av-primary-contrast)] rounded-xl font-medium hover:bg-[var(--av-primary-hover)] transition"
          >
            <Home size={18} />
            Go Home
          </Link>
          <Link
            to="/app"
            className="inline-flex items-center justify-center gap-2 px-6 py-3 bg-[var(--av-surface)] border border-[var(--av-border)] text-[var(--av-text)] rounded-xl font-medium hover:bg-[var(--av-surface-2)] transition"
          >
            <ArrowLeft size={18} />
            Back to App
          </Link>
        </div>

        {/* Search suggestion */}
        <div className="mt-8 p-4 bg-[var(--av-surface)] rounded-2xl border border-[var(--av-border)]">
          <p className="text-sm text-[var(--av-text)] mb-2">Need help finding something?</p>
          <a
            href="/app"
            className="inline-flex items-center gap-2 text-sm text-[var(--av-primary)] hover:text-[var(--av-primary)] font-medium"
          >
            <Search size={14} />
            Browse all features
          </a>
        </div>

        {/* Quick Links */}
        <div className="mt-6 flex flex-wrap justify-center gap-4 text-sm">
          <Link to="/pricing" className="text-[var(--av-text-secondary)] hover:text-[var(--av-text)]">Pricing</Link>
          <Link to="/login" className="text-[var(--av-text-secondary)] hover:text-[var(--av-text)]">Login</Link>
          <Link to="/signup" className="text-[var(--av-text-secondary)] hover:text-[var(--av-text)]">Sign Up</Link>
          <Link to="/contact" className="text-[var(--av-text-secondary)] hover:text-[var(--av-text)]">Contact</Link>
        </div>
      </main>
    </div>
  )
}
