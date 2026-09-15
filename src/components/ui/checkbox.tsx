import { forwardRef, type ButtonHTMLAttributes } from 'react'
import { Check } from 'lucide-react'
import { cn } from '@/lib/utils'

export const Checkbox = forwardRef<HTMLButtonElement, Omit<ButtonHTMLAttributes<HTMLButtonElement>, 'value'> & { checked?: boolean; onCheckedChange?: (checked: boolean) => void }>(
  ({ checked = false, onCheckedChange, className, disabled, ...props }, ref) => (
    <button ref={ref} type="button" role="checkbox" aria-checked={checked} disabled={disabled} onClick={() => onCheckedChange?.(!checked)} className={cn('peer h-4 w-4 shrink-0 rounded-[4px] border border-[var(--av-border)] shadow-sm outline-none transition-colors focus-visible:ring-2 focus-visible:ring-[var(--av-primary)] disabled:cursor-not-allowed disabled:opacity-50', checked && 'border-[var(--av-primary)] bg-[var(--av-primary)] text-white', className)} {...props}>{checked && <Check className="h-3.5 w-3.5" strokeWidth={3} />}</button>
  ),
)
Checkbox.displayName = 'Checkbox'
