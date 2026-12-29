import { forwardRef, type ButtonHTMLAttributes } from 'react'
import { AvenizeIcon } from './avenize-icon'
import { cn } from '@/lib/utils'

export const Checkbox = forwardRef<
  HTMLButtonElement,
  Omit<ButtonHTMLAttributes<HTMLButtonElement>, 'value'> & {
    checked?: boolean
    onCheckedChange?: (checked: boolean) => void
  }
>(({ checked = false, onCheckedChange, className, disabled, ...props }, ref) => (
  <button
    ref={ref}
    type="button"
    role="checkbox"
    aria-checked={checked}
    disabled={disabled}
    onClick={() => onCheckedChange?.(!checked)}
    className={cn(
      'peer inline-flex h-11 w-11 min-h-11 min-w-11 shrink-0 items-center justify-center rounded-md outline-none transition focus-visible:ring-2 focus-visible:ring-[var(--av-primary)] disabled:cursor-not-allowed disabled:opacity-50',
      className,
    )}
    {...props}
  >
    <span
      aria-hidden="true"
      className={cn(
        'flex h-4 w-4 items-center justify-center rounded-[4px] border border-[var(--av-border)] shadow-sm transition-colors',
        checked && 'border-[var(--av-primary)] bg-[var(--av-primary)] text-[var(--av-on-primary)]',
      )}
    >
      {checked && <AvenizeIcon name="check" size="sm" strokeWidth={3} />}
    </span>
  </button>
))
Checkbox.displayName = 'Checkbox'
