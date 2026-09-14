import type { ButtonHTMLAttributes } from 'react'

type Variant = 'default' | 'secondary' | 'outline' | 'ghost' | 'destructive'
type Size = 'sm' | 'default' | 'lg'

const variants: Record<Variant, string> = {
  default: 'bg-[var(--av-primary)] text-white hover:opacity-90',
  secondary: 'bg-[var(--av-surface-muted)] text-[var(--av-text)] hover:opacity-90',
  outline: 'border border-[var(--av-border)] bg-transparent text-[var(--av-text)] hover:bg-[var(--av-surface-muted)]',
  ghost: 'bg-transparent text-[var(--av-text)] hover:bg-[var(--av-surface-muted)]',
  destructive: 'bg-red-600 text-white hover:bg-red-700',
}

const sizes: Record<Size, string> = {
  sm: 'h-8 px-3 text-xs',
  default: 'h-9 px-4 text-sm',
  lg: 'h-10 px-5 text-sm',
}

export function Button({ className = '', variant = 'default', size = 'default', ...props }: ButtonHTMLAttributes<HTMLButtonElement> & { variant?: Variant; size?: Size }) {
  return (
    <button
      className={`inline-flex items-center justify-center gap-2 rounded-lg font-medium transition-colors focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)] disabled:pointer-events-none disabled:opacity-50 ${variants[variant]} ${sizes[size]} ${className}`}
      {...props}
    />
  )
}
