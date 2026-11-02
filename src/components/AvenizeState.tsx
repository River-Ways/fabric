import type { ReactNode } from 'react'
import { AvenizeIcon } from './ui'

export type StateKind =
  | 'loading'
  | 'first-use'
  | 'empty'
  | 'refreshing'
  | 'saving'
  | 'success'
  | 'error'
  | 'warning'
  | 'partial'
  | 'offline'
  | 'reconnecting'
  | 'permission'
  | 'not-found'
  | 'no-results'
  | 'filtered-empty'
  | 'searching'
  | 'disabled'
  | 'confirming'

type StateAction =
  | { label: string; href: string; onClick?: never; disabled?: boolean }
  | { label: string; onClick: () => void; href?: never; disabled?: boolean }

type AvenizeStateProps = {
  kind: StateKind
  title?: string
  description?: string
  action?: StateAction
  secondaryAction?: StateAction
  children?: ReactNode
  compact?: boolean
  role?: 'status' | 'alert'
}

const defaults: Record<StateKind, { title: string; description: string }> = {
  loading: { title: 'Loading', description: 'Getting things ready.' },
  'first-use': { title: 'Start here', description: 'This is where your work will appear once you get started.' },
  empty: { title: 'Nothing here yet', description: 'There is nothing to show yet.' },
  refreshing: { title: 'Updating', description: 'Refreshing the latest information.' },
  saving: { title: 'Saving', description: 'Your changes are being saved.' },
  success: { title: 'Done', description: 'Your changes were saved.' },
  error: { title: 'We couldn’t complete that', description: 'Try again or choose another action.' },
  warning: { title: 'Please check this', description: 'Something needs your attention before you continue.' },
  partial: { title: 'Some information is unavailable', description: 'The rest of the page is still available.' },
  offline: { title: 'You’re offline', description: 'Your connection is unavailable. Check your network before trying again.' },
  reconnecting: { title: 'Reconnecting', description: 'Trying to restore your connection.' },
  permission: { title: 'You don’t have access', description: 'Your current permissions do not allow this action.' },
  'not-found': { title: 'We couldn’t find that', description: 'The item may have been moved, removed, or you may not have access to it.' },
  'no-results': { title: 'No matching results', description: 'Try changing your search or filters.' },
  'filtered-empty': { title: 'Nothing matches these filters', description: 'Change or clear your filters to see more results.' },
  searching: { title: 'Searching', description: 'Looking for matching information.' },
  disabled: { title: 'Currently unavailable', description: 'This action is not available right now.' },
  confirming: { title: 'Check before continuing', description: 'Please review the details before confirming this action.' },
}

function Icon({ kind }: { kind: StateKind }) {
  if (kind === 'loading' || kind === 'refreshing' || kind === 'saving' || kind === 'searching' || kind === 'reconnecting') {
    return <AvenizeIcon name="loading" size="lg" className="animate-spin" aria-hidden="true" />
  }
  if (kind === 'success') return <AvenizeIcon name="check" size="lg" aria-hidden="true" />
  if (kind === 'error' || kind === 'partial' || kind === 'warning' || kind === 'confirming') return <AvenizeIcon name="alert" size="lg" aria-hidden="true" />
  if (kind === 'offline') return <AvenizeIcon name="offline" size="lg" aria-hidden="true" />
  if (kind === 'permission' || kind === 'disabled') return <AvenizeIcon name="lock" size="lg" aria-hidden="true" />
  if (kind === 'not-found') return <AvenizeIcon name="document" size="lg" aria-hidden="true" />
  if (kind === 'no-results' || kind === 'filtered-empty') return <AvenizeIcon name="search" size="lg" aria-hidden="true" />
  return <AvenizeIcon name="refresh" size="lg" aria-hidden="true" />
}

export function AvenizeState({
  kind,
  title,
  description,
  action,
  secondaryAction,
  children,
  compact = false,
  role = kind === 'error' || kind === 'warning' || kind === 'offline' || kind === 'permission' ? 'alert' : 'status',
}: AvenizeStateProps) {
  const copy = defaults[kind]
  const isBusy = kind === 'loading' || kind === 'refreshing' || kind === 'saving' || kind === 'searching' || kind === 'reconnecting'
  const iconTone = kind === 'success'
    ? { backgroundColor: 'var(--av-success-soft)', color: 'var(--av-success)' }
    : kind === 'error' || kind === 'permission'
      ? { backgroundColor: 'var(--av-danger-soft)', color: 'var(--av-danger)' }
      : kind === 'warning' || kind === 'partial' || kind === 'offline' || kind === 'confirming'
        ? { backgroundColor: 'var(--av-warning-soft)', color: 'var(--av-warning)' }
        : { backgroundColor: 'var(--av-primary-soft)', color: 'var(--av-primary)' }

  const renderAction = (item: StateAction | undefined, primary = true) => {
    if (!item) return null
    const className = primary
      ? 'inline-flex min-h-11 items-center justify-center rounded-lg px-4 py-2.5 text-sm font-medium text-white transition hover:-translate-y-px focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:opacity-50'
      : 'inline-flex min-h-11 items-center justify-center rounded-lg px-4 py-2.5 text-sm font-medium transition hover:bg-[var(--av-surface-2)] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:opacity-50'

    const style = primary
      ? { backgroundColor: 'var(--av-primary)' }
      : { color: 'var(--av-text)', border: '1px solid var(--av-border)' }

    if ('href' in item && item.href) {
      if (item.disabled) return <span className={className} style={style} aria-disabled="true">{item.label}</span>
      return <a href={item.href} className={className} style={style}>{item.label}</a>
    }
    return <button type="button" onClick={item.onClick} disabled={item.disabled} className={className} style={style}>{item.label}</button>
  }

  return (
    <section
      className={`av-state av-state-${kind} ${compact ? 'py-6' : 'py-12'} px-4 text-center`}
      role={role}
      aria-live={isBusy ? 'polite' : undefined}
      aria-busy={isBusy || undefined}
    >
      <div className="mx-auto flex max-w-md flex-col items-center">
        <div
          className="mb-4 flex h-12 w-12 items-center justify-center rounded-xl"
          style={iconTone}
          aria-hidden="true"
        >
          <Icon kind={kind} />
        </div>

        <h3 className="text-base font-semibold" style={{ color: 'var(--av-text)' }}>
          {title ?? copy.title}
        </h3>

        <p className="mt-1.5 text-sm leading-6" style={{ color: 'var(--av-text-secondary)' }}>
          {description ?? copy.description}
        </p>

        {children}

        {(action || secondaryAction) && (
          <div className="mt-5 flex flex-col gap-2 sm:flex-row">
            {renderAction(action, true)}
            {renderAction(secondaryAction, false)}
          </div>
        )}
      </div>
    </section>
  )
}

export function StateSkeleton({ children, label = 'Loading content' }: { children: ReactNode; label?: string }) {
  return (
    <div className="av-state-skeleton" role="status" aria-label={label} aria-busy="true">
      <span className="sr-only">{label}</span>
      <div aria-hidden="true">{children}</div>
    </div>
  )
}

export default AvenizeState
