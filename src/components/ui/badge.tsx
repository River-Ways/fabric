import type { HTMLAttributes } from 'react'
import { cn } from '../../lib/utils'

type Variant = 'default' | 'secondary' | 'outline' | 'destructive'

const variants: Record<Variant, string> = {
  default: 'border-transparent bg-[var(--av-primary)] text-[var(--av-color-parchment)]',
  secondary: 'border-transparent bg-[var(--av-surface-muted)] text-[var(--av-text)]',
  outline: 'border-[var(--av-border)] text-[var(--av-text-muted)]',
  destructive: 'border-transparent bg-red-100 text-red-700',
}

export function Badge({ className, variant = 'default', ...props }: HTMLAttributes<HTMLSpanElement> & { variant?: Variant }) {
  return <span className={cn('inline-flex w-fit items-center rounded-full border px-2.5 py-0.5 text-[11px] font-semibold transition-colors', variants[variant], className)} {...props} />
}
