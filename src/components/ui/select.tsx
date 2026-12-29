import { forwardRef, type ButtonHTMLAttributes, type HTMLAttributes, type OptionHTMLAttributes, type ReactNode, type SelectHTMLAttributes } from 'react'
import { cn } from '@/lib/utils'

export const Select = forwardRef<HTMLSelectElement, SelectHTMLAttributes<HTMLSelectElement>>(({ className, children, ...props }, ref) => (
  <select ref={ref} className={cn('flex min-h-11 w-full rounded-[var(--av-radius-control)] border border-[var(--av-border)] bg-[var(--av-surface)] px-3 py-2 text-sm text-[var(--av-text)] shadow-sm outline-none transition-colors focus-visible:ring-2 focus-visible:ring-[var(--av-primary)] disabled:cursor-not-allowed disabled:opacity-50', className)} {...props}>{children}</select>
))
Select.displayName = 'Select'
export const SelectTrigger = forwardRef<HTMLButtonElement, ButtonHTMLAttributes<HTMLButtonElement>>(({ className, ...props }, ref) => <button ref={ref} type="button" className={cn('flex min-h-11 w-full items-center justify-between rounded-[var(--av-radius-control)] border border-[var(--av-border)] bg-[var(--av-surface)] px-3 py-2 text-sm shadow-sm focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)]', className)} {...props} />)
SelectTrigger.displayName = 'SelectTrigger'
export const SelectValue = ({ children }: { children?: ReactNode }) => <span>{children}</span>
export const SelectContent = ({ className, ...props }: HTMLAttributes<HTMLDivElement>) => <div className={cn('z-50 min-w-[8rem] rounded-md border border-[var(--av-border)] bg-[var(--av-surface)] p-1 text-[var(--av-text)] shadow-md', className)} {...props} />
export const SelectItem = forwardRef<HTMLOptionElement, OptionHTMLAttributes<HTMLOptionElement>>(({ className, ...props }, ref) => <option ref={ref} className={cn('text-sm', className)} {...props} />)
SelectItem.displayName = 'SelectItem'
