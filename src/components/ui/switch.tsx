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
      'peer inline-flex h-11 w-11 shrink-0 cursor-pointer items-center justify-center rounded-full outline-none',
      'focus-visible:ring-2 focus-visible:ring-[var(--av-primary)] focus-visible:ring-offset-2',
      'disabled:cursor-not-allowed disabled:opacity-50',
      className,
    )}
    {...props}
  >
    <span
      aria-hidden="true"
      className={cn(
        'relative block h-5 w-9 rounded-full border-2 border-transparent bg-[var(--av-border)] shadow-sm transition-colors',
        checked && 'bg-[var(--av-primary)]',
      )}
    >
      <span
        className={cn(
          'pointer-events-none absolute left-0 top-0 block h-4 w-4 rounded-full bg-[var(--av-color-parchment)] shadow-sm transition-transform',
          checked ? 'translate-x-4' : 'translate-x-0',
        )}
      />
    </span>
  </button>
))
Switch.displayName = 'Switch'
