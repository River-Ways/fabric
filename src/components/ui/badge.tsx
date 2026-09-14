import type { HTMLAttributes } from 'react'

type Variant = 'default' | 'secondary' | 'outline' | 'destructive'

const variants: Record<Variant, string> = {
  default: 'bg-[var(--av-primary)] text-white',
  secondary: 'bg-[var(--av-surface-muted)] text-[var(--av-text)]',
  outline: 'border border-[var(--av-border)] text-[var(--av-text-muted)]',
  destructive: 'bg-red-100 text-red-700',
}

export function Badge({ className = '', variant = 'default', ...props }: HTMLAttributes<HTMLSpanElement> & { variant?: Variant }) {
  return <span className={`inline-flex items-center rounded-full px-2.5 py-1 text-[11px] font-semibold ${variants[variant]} ${className}`} {...props} />
}
