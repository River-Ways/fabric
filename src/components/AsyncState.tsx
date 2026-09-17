import type { ReactNode } from 'react'
import { AlertCircle, CheckCircle2, Inbox, Loader2, RefreshCw } from 'lucide-react'
import { Skeleton, PageSkeleton, ListSkeleton } from './Skeleton'

export type AvenizeAsyncStatus = 'loading' | 'success' | 'empty' | 'error'

export type AsyncDataState = {
  loading: boolean
  error?: unknown | null
  hasData: boolean
}

export function resolveAsyncStatus({ loading, error, hasData }: AsyncDataState): AvenizeAsyncStatus {
  if (loading) return 'loading'
  if (error) return 'error'
  if (!hasData) return 'empty'
  return 'success'
}

export function getErrorMessage(error: unknown, fallback = 'We could not load this right now.') {
  if (typeof error === 'string' && error.trim()) return error
  if (error instanceof Error && error.message.trim()) return error.message
  return fallback
}

export function InlineSpinner({ label = 'Working…' }: { label?: string }) {
  return (
    <span className="inline-flex items-center gap-2" role="status" aria-live="polite">
      <Loader2 size={16} className="animate-spin" aria-hidden="true" />
      <span>{label}</span>
    </span>
  )
}

export function LoadingState({
  variant = 'page',
  label = 'Loading',
  skeleton,
}: {
  variant?: 'page' | 'section' | 'inline' | 'list'
  label?: string
  skeleton?: ReactNode
}) {
  if (variant === 'inline') {
    return <InlineSpinner label={label} />
  }

  if (skeleton) {
    return (
      <div aria-busy="true" aria-live="polite">
        <span className="sr-only">{label}…</span>
        {skeleton}
      </div>
    )
  }

  return (
    <div aria-busy="true" aria-live="polite">
      <span className="sr-only">{label}…</span>
      {variant === 'page' ? <PageSkeleton /> : variant === 'list' ? <ListSkeleton /> : <SectionSkeleton />}
    </div>
  )
}

function SectionSkeleton() {
  return (
    <div className="space-y-4 py-2">
      <div className="flex items-center justify-between gap-4">
        <Skeleton height={20} width="28%" />
        <Skeleton height={36} width={96} variant="rounded" />
      </div>
      <Skeleton height={12} width="54%" />
      <div className="grid grid-cols-1 sm:grid-cols-2 gap-4">
        <Skeleton height={132} variant="rounded" />
        <Skeleton height={132} variant="rounded" />
      </div>
    </div>
  )
}

export function EmptyState({
  title,
  description,
  action,
}: {
  title: string
  description: string
  action?: { label: string; onClick: () => void }
}) {
  return (
    <div className="flex flex-col items-center justify-center py-12 px-4 text-center" role="status">
      <div
        className="w-14 h-14 rounded-2xl flex items-center justify-center mb-4"
        style={{ backgroundColor: 'var(--av-primary-soft)' }}
      >
        <Inbox size={26} className="text-[var(--av-primary)]" aria-hidden="true" />
      </div>
      <h3 className="text-lg font-semibold mb-2" style={{ color: 'var(--av-text)' }}>{title}</h3>
      <p className="max-w-sm mb-5 text-sm" style={{ color: 'var(--av-text-secondary)' }}>{description}</p>
      {action && (
        <button
          type="button"
          onClick={action.onClick}
          className="inline-flex items-center justify-center gap-2 px-4 py-2.5 rounded-xl text-sm font-medium text-white transition hover:shadow-[var(--av-shadow-md)] active:scale-[0.98]"
          style={{ backgroundColor: 'var(--av-primary)' }}
        >
          {action.label}
        </button>
      )}
    </div>
  )
}

export function ErrorState({
  message = 'We could not load this right now.',
  onRetry,
  retryLabel = 'Try again',
}: {
  message?: string
  onRetry?: () => void
  retryLabel?: string
}) {
  return (
    <div className="flex flex-col items-center justify-center py-12 px-4 text-center" role="alert">
      <div
        className="w-14 h-14 rounded-2xl flex items-center justify-center mb-4"
        style={{ backgroundColor: 'var(--av-danger-soft)' }}
      >
        <AlertCircle size={26} className="text-[var(--av-danger)]" aria-hidden="true" />
      </div>
      <h3 className="text-lg font-semibold mb-2" style={{ color: 'var(--av-text)' }}>We hit a snag</h3>
      <p className="max-w-sm mb-5 text-sm" style={{ color: 'var(--av-text-secondary)' }}>{message}</p>
      {onRetry && (
        <button
          type="button"
          onClick={onRetry}
          className="inline-flex items-center justify-center gap-2 px-4 py-2.5 rounded-xl text-sm font-medium text-white transition hover:shadow-[var(--av-shadow-md)] active:scale-[0.98]"
          style={{ backgroundColor: 'var(--av-primary)' }}
        >
          <RefreshCw size={16} aria-hidden="true" />
          {retryLabel}
        </button>
      )}
    </div>
  )
}

export function SuccessState({
  title = 'Done',
  description,
}: {
  title?: string
  description?: string
}) {
  return (
    <div className="flex items-center gap-3 rounded-xl px-4 py-3" style={{ backgroundColor: 'var(--av-success-soft)' }} role="status">
      <CheckCircle2 size={20} className="text-[var(--av-success)] shrink-0" aria-hidden="true" />
      <div className="min-w-0">
        <p className="text-sm font-medium" style={{ color: 'var(--av-text)' }}>{title}</p>
        {description && <p className="text-xs mt-0.5" style={{ color: 'var(--av-text-secondary)' }}>{description}</p>}
      </div>
    </div>
  )
}

export function OperationProgress({
  value,
  label,
  detail,
}: {
  value: number
  label: string
  detail?: string
}) {
  const clamped = Math.min(100, Math.max(0, value))

  return (
    <div className="space-y-2" role="status" aria-live="polite" aria-label={`${label}: ${Math.round(clamped)}%`}>
      <div className="flex items-center justify-between gap-4">
        <span className="text-sm font-medium" style={{ color: 'var(--av-text)' }}>{label}</span>
        <span className="text-sm font-semibold tabular-nums" style={{ color: 'var(--av-primary)' }}>
          {Math.round(clamped)}%
        </span>
      </div>
      <div className="h-2.5 w-full overflow-hidden rounded-full" style={{ backgroundColor: 'var(--av-surface-muted)' }}>
        <div
          className="h-full rounded-full transition-[width] duration-300 ease-out"
          style={{ width: `${clamped}%`, backgroundColor: 'var(--av-primary)' }}
        />
      </div>
      {detail && <p className="text-xs" style={{ color: 'var(--av-text-muted)' }}>{detail}</p>}
    </div>
  )
}

export function AsyncState({
  loading,
  error,
  hasData,
  children,
  loadingView,
  emptyView,
  errorView,
  emptyTitle = 'Nothing here yet',
  emptyDescription = 'There is no data to show yet. Add something to get started.',
  onEmpty,
  emptyActionLabel = 'Get started',
  errorFallback = 'We could not load this right now.',
  onRetry,
  errorRetryLabel = 'Try again',
  section = false,
}: {
  loading: boolean
  error?: unknown | null
  hasData: boolean
  children: ReactNode
  loadingView?: ReactNode
  emptyView?: ReactNode
  errorView?: ReactNode
  emptyTitle?: string
  emptyDescription?: string
  onEmpty?: () => void
  emptyActionLabel?: string
  errorFallback?: string
  onRetry?: () => void
  errorRetryLabel?: string
  section?: boolean
}) {
  const status = resolveAsyncStatus({ loading, error, hasData })

  switch (status) {
    case 'loading':
      return <LoadingState variant={section ? 'section' : 'page'} skeleton={loadingView} />
    case 'error':
      return errorView ?? <ErrorState message={getErrorMessage(error, errorFallback)} onRetry={onRetry} retryLabel={errorRetryLabel} />
    case 'empty':
      return emptyView ?? <EmptyState title={emptyTitle} description={emptyDescription} action={onEmpty ? { label: emptyActionLabel, onClick: onEmpty } : undefined} />
    case 'success':
      return <>{children}</>
  }
}
