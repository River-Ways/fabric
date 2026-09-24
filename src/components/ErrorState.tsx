import { ComponentType, ReactNode } from 'react'
import { AlertCircle, RefreshCw } from 'lucide-react'

interface ErrorStateProps {
  /** Plain business language. Say what failed, not which query failed (§14). */
  title?: string
  description?: string
  icon?: ComponentType<{ size?: number; className?: string }> | ReactNode
  /** When provided, renders a retry affordance so the state is recoverable (§8). */
  onRetry?: () => void
  retryLabel?: string
}

/**
 * The canonical error state (§5: one interaction pattern → one canonical
 * implementation).
 *
 * Exists because error handling had drifted into a different ad-hoc block per
 * surface — several of which rendered nothing at all when a fetch failed, so a
 * real failure looked like an empty or permanently-loading page. Every
 * data-driven surface renders this instead of inventing its own.
 *
 * Copy rules (§14): describe what happened and what the user can do next in
 * business language. Never surface RPC/Postgres/`undefined`/`null` internals.
 */
export default function ErrorState({
  title = 'We could not load this yet',
  description = 'Something went wrong on our side. Your data is safe — please try again.',
  icon,
  onRetry,
  retryLabel = 'Try again',
}: ErrorStateProps) {
  const renderIcon = () => {
    if (!icon) return <AlertCircle size={28} className="text-[var(--av-danger)]" />
    if (typeof icon === 'function' || (typeof icon === 'object' && icon !== null)) {
      const IconComponent = icon as ComponentType<{ size?: number; className?: string }>
      return <IconComponent size={28} className="text-[var(--av-danger)]" />
    }
    return icon
  }

  return (
    <div role="alert" className="flex flex-col items-center justify-center py-16 px-4 text-center">
      <div
        className="w-16 h-16 rounded-2xl flex items-center justify-center mb-4"
        style={{ backgroundColor: 'var(--av-danger-soft)' }}
      >
        {renderIcon()}
      </div>

      <h3 className="text-base font-semibold text-[var(--av-text)] mb-1">{title}</h3>

      {description && (
        <p className="text-sm text-[var(--av-text-muted)] max-w-sm mb-4">{description}</p>
      )}

      {onRetry && (
        <button
          type="button"
          onClick={onRetry}
          className="inline-flex items-center gap-2 px-4 min-h-11 rounded-lg text-sm font-medium
            bg-[var(--av-primary)] text-white hover:bg-[var(--av-primary-hover)]
            transition-colors focus-visible:outline focus-visible:outline-2
            focus-visible:outline-offset-2 focus-visible:outline-[var(--av-primary)]"
        >
          <RefreshCw size={16} className="shrink-0" />
          {retryLabel}
        </button>
      )}
    </div>
  )
}
