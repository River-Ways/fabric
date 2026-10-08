import type { ReactNode } from 'react'

export type AvenizeActionTone = 'primary' | 'danger'

export interface AvenizeActionFooterAction {
  label: string
  onClick?: () => void
  /** `submit` lets the action participate in the surrounding <form>. */
  type?: 'button' | 'submit' | 'reset'
  /**
   * Id of the <form> this action submits. Needed when the footer is rendered
   * outside the form (the canonical layout keeps it out of the scroll area), so
   * the submit action is not a descendant of the element it submits.
   */
  form?: string
  disabled?: boolean
  loading?: boolean
  icon?: ReactNode
}

export interface AvenizeActionFooterProps {
  /** The action the user came to perform. Never hidden by layout. */
  primary: AvenizeActionFooterAction
  /** Cancel / Back / Close. */
  secondary?: AvenizeActionFooterAction
  tone?: AvenizeActionTone
  /** `end` (default) right-aligns on wide screens; `between` splits the row. */
  align?: 'end' | 'between'
  /** Optional destructive escape hatch (for example Delete) pinned to the left. */
  destructive?: AvenizeActionFooterAction
  className?: string
  /** Shown above the actions, for example a validation summary. */
  notice?: ReactNode
}

/**
 * The single action footer for forms, dialogs and creation cards.
 *
 * Why this exists: modal footers were hand-rolled per screen, so each one
 * re-decided positioning, wrapping, disabled and loading behaviour. The primary
 * action must never be clipped, off-screen or mistaken for a secondary one, and
 * that guarantee only holds if exactly one component owns the layout.
 *
 * Layout contract:
 * - Narrow screens stack the actions and put the primary on top, so it stays
 *   reachable above the keyboard and can never be pushed past the fold.
 * - Wide screens lay them out in a row with the primary last, right-aligned.
 * - Labels wrap instead of overflowing, so long translations cannot clip them.
 * - Every action keeps a >=44px touch target and a visible focus ring.
 */
export function AvenizeActionFooter({
  primary,
  secondary,
  tone = 'primary',
  align = 'end',
  destructive,
  className = '',
  notice,
}: AvenizeActionFooterProps) {
  return (
    <div className={['av-action-footer', 'av-card-footer', className].filter(Boolean).join(' ')}>
      {notice && <div className="av-action-footer-notice">{notice}</div>}
      <div className="av-action-footer-actions" data-align={align}>
        {destructive && <AvenizeActionButton action={destructive} tone="danger" variant="quiet" />}
        <div className="av-action-footer-spacer" />
        {secondary && <AvenizeActionButton action={secondary} tone={tone} variant="secondary" />}
        <AvenizeActionButton action={primary} tone={tone} variant="primary" />
      </div>
    </div>
  )
}

function AvenizeActionButton({
  action,
  tone,
  variant,
}: {
  action: AvenizeActionFooterAction
  tone: AvenizeActionTone
  variant: 'primary' | 'secondary' | 'quiet'
}) {
  const busy = Boolean(action.loading)
  // A loading action is temporarily unavailable, but it stays focusable and
  // announced rather than vanishing. `aria-disabled` communicates the state
  // without removing the action from the accessibility tree.
  const unavailable = busy || Boolean(action.disabled)
  return (
    <button
      type={action.type ?? 'button'}
      form={action.form}
      onClick={action.onClick}
      disabled={unavailable && !busy}
      aria-disabled={unavailable || undefined}
      aria-busy={busy || undefined}
      data-variant={variant}
      data-tone={tone}
      className="av-action-button"
    >
      {busy && <span className="av-action-spinner" aria-hidden="true" />}
      {!busy && action.icon}
      <span className="av-action-label">{action.loading ? `${action.label}...` : action.label}</span>
    </button>
  )
}
