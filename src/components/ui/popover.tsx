import { cloneElement, createContext, isValidElement, useContext, useEffect, useRef, type HTMLAttributes, type ReactElement, type ReactNode } from 'react'
import { cn } from '@/lib/utils'

type PopoverContextValue = { open: boolean; onOpenChange: (open: boolean) => void }
const PopoverContext = createContext<PopoverContextValue | null>(null)

export function Popover({ open, onOpenChange, children }: { open: boolean; onOpenChange: (open: boolean) => void; children: ReactNode }) {
  return <PopoverContext.Provider value={{ open, onOpenChange }}>{children}</PopoverContext.Provider>
}

export function PopoverTrigger({ children, className, asChild = false, ...props }: HTMLAttributes<HTMLButtonElement> & { asChild?: boolean }) {
  const ctx = useContext(PopoverContext)
  const triggerProps = {
    type: 'button' as const,
    'aria-expanded': ctx?.open,
    'aria-haspopup': 'dialog' as const,
    className,
    onClick: () => ctx?.onOpenChange(!ctx.open),
    ...props,
  }
  if (asChild && isValidElement(children)) return cloneElement(children as ReactElement<Record<string, unknown>>, triggerProps)
  return <button {...triggerProps}>{children}</button>
}

export function PopoverContent({ className, children, align = 'start', ...props }: HTMLAttributes<HTMLDivElement> & { align?: 'start' | 'center' | 'end' }) {
  const ctx = useContext(PopoverContext), ref = useRef<HTMLDivElement>(null)
  useEffect(() => {
    if (!ctx?.open) return
    const onKey = (event: KeyboardEvent) => { if (event.key === 'Escape') ctx.onOpenChange(false) }
    const onPointer = (event: PointerEvent) => { if (ref.current && !ref.current.contains(event.target as Node)) ctx.onOpenChange(false) }
    document.addEventListener('keydown', onKey)
    document.addEventListener('pointerdown', onPointer)
    return () => { document.removeEventListener('keydown', onKey); document.removeEventListener('pointerdown', onPointer) }
  }, [ctx])
  if (!ctx?.open) return null
  const alignment = { start: 'left-0', center: 'left-1/2 -translate-x-1/2', end: 'right-0' }[align]
  return <div ref={ref} role="dialog" className={cn('absolute z-50 mt-2 min-w-48 rounded-lg border border-[var(--av-border)] bg-[var(--av-surface-elevated)] p-3 text-[var(--av-text)] shadow-xl outline-none', alignment, className)} {...props}>{children}</div>
}
