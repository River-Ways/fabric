import { forwardRef, type ButtonHTMLAttributes } from 'react'
import { cn } from '@/lib/utils'

export const Switch = forwardRef<
  HTMLButtonElement,
  Omit<ButtonHTMLAttributes<HTMLButtonElement>, 'value'> & {
    checked?: boolean
    onCheckedChange?: (checked: boolean) => void
  }
>(({ checked = false, onCheckedChange, className, disabled, ...props }, ref) => (
  <button
    ref={ref}
    type="button"
    role="switch"
    aria-checked={checked}
    disabled={disabled}
    onClick={() => onCheckedChange?.(!checked)}
    className={cn(
      'peer inline-flex h-11 w-11 min-h-11 min-w-11 shrink-0 cursor-pointer items-center justify-center rounded-full outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)] disabled:cursor-not-allowed disabled:opacity-50',
      className,
    )}
    {...props}
  >
    <span
      aria-hidden="true"
      className={cn(
        'inline-flex h-5 w-9 items-center rounded-full border-2 border-transparent bg-[var(--av-border)] shadow-sm transition-colors',
        checked && 'bg-[var(--av-primary)]',
      )}
    >
      <span className={cn('pointer-events-none block h-4 w-4 rounded-full bg-[var(--av-surface)] shadow-sm transition-transform', checked ? 'translate-x-4' : 'translate-x-0')} />
    </span>
  </button>
))
Switch.displayName = 'Switch'
