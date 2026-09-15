import { useState, type ReactNode } from 'react'
import { cn } from '@/lib/utils'

export function Tooltip({ content, children, side = 'top', className }: { content: ReactNode; children: ReactNode; side?: 'top' | 'right' | 'bottom' | 'left'; className?: string }) {
  const [open, setOpen] = useState(false)
  const position = { top: 'bottom-full left-1/2 mb-2 -translate-x-1/2', right: 'left-full top-1/2 ml-2 -translate-y-1/2', bottom: 'top-full left-1/2 mt-2 -translate-x-1/2', left: 'right-full top-1/2 mr-2 -translate-y-1/2' }[side]
  return <span className="relative inline-flex" onMouseEnter={() => setOpen(true)} onMouseLeave={() => setOpen(false)} onFocus={() => setOpen(true)} onBlur={() => setOpen(false)}>
    {children}
    {open && <span role="tooltip" className={cn('pointer-events-none absolute z-[60] whitespace-nowrap rounded-md border border-[var(--av-border)] bg-[var(--av-surface-elevated)] px-2.5 py-1.5 text-xs font-medium text-[var(--av-text)] shadow-lg', position, className)}>{content}</span>}
  </span>
}
