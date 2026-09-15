import { forwardRef } from 'react'
import type { ButtonHTMLAttributes } from 'react'
import { cn } from '../../lib/utils'

type Variant = 'default' | 'secondary' | 'outline' | 'ghost' | 'destructive' | 'link'
type Size = 'sm' | 'default' | 'lg' | 'icon'

const variants: Record<Variant, string> = {
  default: 'bg-[var(--av-primary)] text-white shadow-sm hover:opacity-90',
  secondary: 'bg-[var(--av-surface-muted)] text-[var(--av-text)] shadow-sm hover:opacity-90',
  outline: 'border border-[var(--av-border)] bg-transparent text-[var(--av-text)] shadow-sm hover:bg-[var(--av-surface-muted)]',
  ghost: 'bg-transparent text-[var(--av-text)] hover:bg-[var(--av-surface-muted)]',
  destructive: 'bg-red-600 text-white shadow-sm hover:bg-red-700',
  link: 'bg-transparent text-[var(--av-primary)] underline-offset-4 hover:underline',
}

const sizes: Record<Size, string> = {
  sm: 'h-8 rounded-md px-3 text-xs',
  default: 'h-9 rounded-md px-4 text-sm',
  lg: 'h-10 rounded-md px-5 text-sm',
  icon: 'h-9 w-9 rounded-md',
}

export const Button = forwardRef<HTMLButtonElement, ButtonHTMLAttributes<HTMLButtonElement> & { variant?: Variant; size?: Size }>(
  ({ className, variant = 'default', size = 'default', type = 'button', ...props }, ref) => (
    <button
      ref={ref}
      type={type}
      className={cn(
        'inline-flex shrink-0 items-center justify-center gap-2 whitespace-nowrap font-medium transition-colors outline-none',
        'focus-visible:ring-2 focus-visible:ring-[var(--av-primary)] focus-visible:ring-offset-2',
        'disabled:pointer-events-none disabled:opacity-50',
        'aria-[invalid=true]:ring-2 aria-[invalid=true]:ring-red-500',
        variants[variant],
        sizes[size],
        className,
      )}
      {...props}
    />
  ),
)
Button.displayName = 'Button'
