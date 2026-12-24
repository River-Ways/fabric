import { forwardRef } from 'react'
import type { ButtonHTMLAttributes } from 'react'
import { cn } from '../../lib/utils'

type Variant = 'default' | 'secondary' | 'outline' | 'ghost' | 'destructive' | 'link'
type Size = 'sm' | 'default' | 'lg' | 'icon'

const variants: Record<Variant, string> = {
  default: 'bg-[var(--av-primary)] text-[var(--av-color-parchment)] shadow-sm hover:bg-[var(--av-primary-hover)] active:bg-[var(--av-primary-active)]',
  secondary: 'bg-[var(--av-surface-2)] text-[var(--av-text)] shadow-none hover:bg-[var(--av-surface-3)]',
  outline: 'border border-[var(--av-border)] bg-[var(--av-surface)] text-[var(--av-text)] shadow-none hover:bg-[var(--av-surface-2)] hover:border-[var(--av-border-strong)]',
  ghost: 'bg-transparent text-[var(--av-text-secondary)] shadow-none hover:bg-[var(--av-surface-2)] hover:text-[var(--av-text)]',
  destructive: 'bg-[var(--av-danger)] text-[var(--av-color-parchment)] shadow-sm hover:opacity-90 active:opacity-95',
  link: 'bg-transparent text-[var(--av-primary)] shadow-none underline-offset-4 hover:underline',
}

const sizes: Record<Size, string> = {
  sm: 'min-h-9 rounded-[var(--av-design-radius-md)] px-3 text-xs',
  default: 'min-h-11 rounded-[var(--av-design-radius-md)] px-4 text-sm',
  lg: 'min-h-12 rounded-[var(--av-design-radius-lg)] px-5 text-sm',
  icon: 'h-11 w-11 rounded-[var(--av-design-radius-md)]',
}

export const Button = forwardRef<HTMLButtonElement, ButtonHTMLAttributes<HTMLButtonElement> & { variant?: Variant; size?: Size }>(
  ({ className, variant = 'default', size = 'default', type = 'button', ...props }, ref) => (
    <button
      ref={ref}
      type={type}
      data-slot="button"
      data-variant={variant}
      data-size={size}
      className={cn(
        'av-button inline-flex shrink-0 items-center justify-center gap-2 whitespace-nowrap font-medium',
        'transition-[background-color,color,border-color,box-shadow,transform] duration-[var(--av-motion-normal)]',
        'outline-none active:translate-y-px',
        'focus-visible:ring-2 focus-visible:ring-[var(--av-primary)] focus-visible:ring-offset-2 focus-visible:ring-offset-[var(--av-surface)]',
        'disabled:pointer-events-none disabled:opacity-50',
        'aria-[invalid=true]:ring-2 aria-[invalid=true]:ring-[var(--av-danger)]',
        variants[variant],
        sizes[size],
        className,
      )}
      {...props}
    />
  ),
)
Button.displayName = 'Button'
