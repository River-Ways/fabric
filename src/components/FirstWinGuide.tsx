import { useEffect, useState } from 'react'
import { Link } from 'react-router-dom'
import { ArrowRight, Sparkles, X } from 'lucide-react'
import { getFirstWinGuide, getFirstWinPresentation } from '../lib/firstWinGuide'

interface Props {
  firstWin: string | null | undefined
  userId: string | null
  hasAccess: boolean
}

/**
 * A quiet, dismissible bridge from the user's stated first-win goal to one
 * real next action. It never creates sample records or bypasses module access.
 */
export default function FirstWinGuide({ firstWin, userId, hasAccess }: Props) {
  const guide = getFirstWinGuide(firstWin)
  const storageKey = userId && firstWin ? `avenize_first_win_dismissed:${userId}:${firstWin}` : null
  const [dismissed, setDismissed] = useState(false)

  useEffect(() => {
    if (!storageKey) {
      setDismissed(true)
      return
    }
    try {
      setDismissed(window.localStorage.getItem(storageKey) === '1')
    } catch {
      setDismissed(false)
    }
  }, [storageKey])

  if (!guide || dismissed) return null
  const presentation = getFirstWinPresentation(guide, hasAccess)

  const dismiss = () => {
    setDismissed(true)
    if (!storageKey) return
    try { window.localStorage.setItem(storageKey, '1') } catch { /* best effort */ }
  }

  return (
    <section
      data-first-win-guide={guide.key}
      aria-label="Your first business win"
      className="rounded-2xl border border-[var(--av-border)] bg-[var(--av-surface)] p-4 sm:p-5 shadow-sm"
    >
      <div className="flex items-start gap-3">
        <span className="flex h-10 w-10 shrink-0 items-center justify-center rounded-xl bg-[var(--av-primary-soft)] text-[var(--av-primary)]">
          <Sparkles size={19} aria-hidden="true" />
        </span>
        <div className="min-w-0 flex-1">
          <p className="text-[11px] font-semibold uppercase tracking-[0.14em] text-[var(--av-primary)]">Your first win</p>
          <h2 className="mt-1 text-base font-semibold text-[var(--av-text)]">{guide.title}</h2>
          <p className="mt-1 text-sm leading-6 text-[var(--av-text-secondary)]">{presentation.description}</p>
          <Link
            to={presentation.destination}
            className="mt-3 inline-flex min-h-10 items-center gap-2 rounded-lg bg-[var(--av-primary)] px-3.5 text-sm font-semibold text-white hover:opacity-90 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)] focus-visible:ring-offset-2"
          >
            {presentation.actionLabel}
            <ArrowRight size={15} aria-hidden="true" />
          </Link>
        </div>
        <button
          type="button"
          onClick={dismiss}
          aria-label="Hide first-win suggestion"
          className="rounded-lg p-2 text-[var(--av-text-muted)] hover:bg-[var(--av-surface-2)] hover:text-[var(--av-text)] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)]"
        >
          <X size={16} aria-hidden="true" />
        </button>
      </div>
    </section>
  )
}
