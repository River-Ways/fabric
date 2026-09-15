import { forwardRef, type ButtonHTMLAttributes } from 'react'
import { cn } from '@/lib/utils'

export const Switch = forwardRef<HTMLButtonElement, Omit<ButtonHTMLAttributes<HTMLButtonElement>, 'value'> & { checked?: boolean; onCheckedChange?: (checked: boolean) => void }>(
  ({ checked = false, onCheckedChange, className, disabled, ...props }, ref) => (
    <button ref={ref} type="button" role="switch" aria-checked={checked} disabled={disabled} onClick={() => onCheckedChange?.(!checked)} className={cn('peer inline-flex h-5 w-9 shrink-0 cursor-pointer items-center rounded-full border-2 border-transparent bg-[var(--av-border)] shadow-sm transition-colors focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)] disabled:cursor-not-allowed disabled:opacity-50', checked && 'bg-[var(--av-primary)]', className)} {...props}>
      <span className={cn('pointer-events-none block h-4 w-4 rounded-full bg-white shadow-sm transition-transform', checked ? 'translate-x-4' : 'translate-x-0')} />
    </button>
  ),
)
Switch.displayName = 'Switch'
