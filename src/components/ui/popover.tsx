import { cloneElement, createContext, isValidElement, useContext, type HTMLAttributes, type ReactElement, type ReactNode } from 'react'
import { cn } from '@/lib/utils'
import { AvenizeOverlay } from './avenize-primitives'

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
  const ctx = useContext(PopoverContext)
  if (!ctx) return null
  return (
    <AvenizeOverlay
      {...props}
      open={ctx.open}
      onOpenChange={ctx.onOpenChange}
      kind="popover"
      anchored
      closeOnOutside
      anchorAlign={align}
      className={cn('z-50 mt-2 min-w-48 rounded-lg border border-[var(--av-border)] bg-[var(--av-surface-elevated)] p-3 text-[var(--av-text)] shadow-xl outline-none', className)}
    >
      {children}
    </AvenizeOverlay>
  )
}
