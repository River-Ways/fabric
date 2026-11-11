import type { ReactNode } from 'react'
import { AvenizeIcon } from './ui'

type StateAction =
  | { label: string; onClick: () => void; href?: never }
  | { label: string; href: string; onClick?: never }

type StateKind =
  | 'loading'
  | 'first-use'
  | 'empty'
  | 'refreshing'
  | 'saving'
  | 'success'
  | 'error'
  | 'partial'
  | 'offline'
  | 'permission'
  | 'not-found'
  | 'no-results'

type AvenizeStateProps = {
  kind: StateKind
  title?: string
  description?: string
  action?: StateAction
  secondaryAction?: StateAction
  children?: ReactNode
  compact?: boolean
  role?: 'status' | 'alert'
  icon?: ReactNode
}

const defaults: Record<StateKind, { title: string; description: string }> = {
  loading: { title: 'Preparing your workspace', description: 'We’re bringing the latest information into view. You can stay here while it loads.' },
  'first-use': { title: 'A clear space to begin', description: 'Create your first item and this space will become your working view. You can build from a template or start with the essentials.' },
  empty: { title: 'Nothing here yet', description: 'New items will appear here as your team creates them. Start with one useful action to give this space momentum.' },
  refreshing: { title: 'Updating your view', description: 'We’re checking for the latest changes. Your current view stays available while we refresh it.' },
  saving: { title: 'Saving your changes', description: 'Keep this view open while we securely save your update.' },
  success: { title: 'Done', description: 'Your changes were saved.' },
  error: { title: 'We couldn’t complete that', description: 'Try again or choose another action.' },
  partial: { title: 'Some information is unavailable', description: 'The rest of the page is still available.' },
  offline: { title: 'You’re offline', description: 'We’ll keep your work safe where possible and reconnect when the connection returns.' },
  permission: { title: 'You don’t have access', description: 'Your current permissions do not allow this action.' },
  'not-found': { title: 'We couldn’t find that', description: 'The item may have been moved, removed, or you may not have access to it.' },
  'no-results': { title: 'No matching results', description: 'Try changing your search or filters.' },
}

function Icon({ kind }: { kind: StateKind }) {
  if (kind === 'loading' || kind === 'refreshing' || kind === 'saving') return <AvenizeIcon name="loading" size="lg" className="animate-spin" aria-hidden="true" />
  if (kind === 'success') return <AvenizeIcon name="check" size="lg" aria-hidden="true" />
  if (kind === 'error' || kind === 'partial') return <AvenizeIcon name="alert" size="lg" aria-hidden="true" />
  if (kind === 'offline') return <AvenizeIcon name="offline" size="lg" aria-hidden="true" />
  if (kind === 'permission') return <AvenizeIcon name="lock" size="lg" aria-hidden="true" />
  if (kind === 'not-found') return <AvenizeIcon name="document" size="lg" aria-hidden="true" />
  if (kind === 'no-results') return <AvenizeIcon name="search" size="lg" aria-hidden="true" />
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
  role = kind === 'error' || kind === 'offline' || kind === 'permission' ? 'alert' : 'status',
  icon,
}: AvenizeStateProps) {
  const copy = defaults[kind]
  const isBusy = kind === 'loading' || kind === 'refreshing' || kind === 'saving'

  const renderAction = (item?: StateAction, primary = true) => {
    if (!item) return null
    const className = primary
      ? 'inline-flex min-h-11 items-center justify-center rounded-lg px-4 py-2.5 text-sm font-medium text-[var(--av-on-primary)] transition hover:-translate-y-px focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-offset-2'
      : 'inline-flex min-h-11 items-center justify-center rounded-lg px-4 py-2.5 text-sm font-medium transition hover:bg-[var(--av-surface-2)] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-offset-2'

    const style = primary
      ? { backgroundColor: 'var(--av-primary)', color: 'var(--av-on-primary)' }
      : { color: 'var(--av-text)', border: '1px solid var(--av-border)' }

    if (item.href) {
      return <a href={item.href} className={className} style={style}>{item.label}</a>
    }
    return <button type="button" onClick={item.onClick} className={`${className} focus-visible:ring-[var(--av-primary)]`} style={style}>{item.label}</button>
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
          style={{ backgroundColor: 'var(--av-primary-soft)', color: 'var(--av-primary)' }}
          aria-hidden="true"
        >
          {icon ?? <Icon kind={kind} />}
        </div>

        <h3 className="text-base font-semibold" style={{ color: 'var(--av-text)' }}>
          {title ?? copy.title}
        </h3>

        <p className="mt-1.5 text-sm leading-6" style={{ color: 'var(--av-text-secondary)' }}>
          {description ?? copy.description}
        </p>

        {isBusy && (
          <div className="av-state-loading-preview" aria-hidden="true">
            <span className="av-state-loading-line av-state-loading-line--wide" />
            <span className="av-state-loading-line av-state-loading-line--medium" />
            <span className="av-state-loading-line av-state-loading-line--short" />
          </div>
        )}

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

export function StateSkeleton({ children }: { children: ReactNode }) {
  return (
    <div className="av-state-skeleton" aria-hidden="true">
      {children}
    </div>
  )
}

export default AvenizeState
