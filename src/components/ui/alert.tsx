import { forwardRef, type HTMLAttributes } from 'react'
import { cn } from '@/lib/utils'

type AlertVariant = 'default' | 'destructive'

const variants: Record<AlertVariant, string> = {
  default: 'border-[var(--av-border)] bg-[var(--av-surface)] text-[var(--av-text)]',
  destructive: 'border-[var(--av-danger)]/25 bg-[var(--av-danger-soft)] text-[var(--av-danger)]',
}

export const Alert = forwardRef<HTMLDivElement, HTMLAttributes<HTMLDivElement> & { variant?: AlertVariant }>(
  ({ className, variant = 'default', ...props }, ref) => (
    <div ref={ref} role="alert" className={cn('relative w-full rounded-lg border px-4 py-3 text-sm', variants[variant], className)} {...props} />
  ),
)
Alert.displayName = 'Alert'

export const AlertTitle = ({ className, ...props }: HTMLAttributes<HTMLHeadingElement>) => (
  <h5 className={cn('mb-1 font-semibold leading-none tracking-tight', className)} {...props} />
)

export const AlertDescription = ({ className, ...props }: HTMLAttributes<HTMLParagraphElement>) => (
  <div className={cn('text-sm opacity-90 [&_p]:leading-relaxed', className)} {...props} />
)
