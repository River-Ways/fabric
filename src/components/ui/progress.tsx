import { forwardRef, type HTMLAttributes } from 'react'
import { cn } from '@/lib/utils'

export const Progress = forwardRef<HTMLDivElement, HTMLAttributes<HTMLDivElement> & { value?: number }>(
  ({ className, value = 0, ...props }, ref) => {
    const clamped = Math.min(100, Math.max(0, value))
    return (
      <div ref={ref} role="progressbar" aria-valuemin={0} aria-valuemax={100} aria-valuenow={clamped} className={cn('relative h-2 w-full overflow-hidden rounded-full bg-[var(--av-surface-muted)]', className)} {...props}>
        <div className="h-full rounded-full bg-[var(--av-primary)] transition-[width] duration-300" style={{ width: `${clamped}%` }} />
      </div>
    )
  },
)
Progress.displayName = 'Progress'
