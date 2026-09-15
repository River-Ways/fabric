import { forwardRef, type HTMLAttributes, type ReactNode } from 'react'
import { X } from 'lucide-react'
import { cn } from '@/lib/utils'

export function Sheet({ open, onOpenChange, children }: { open: boolean; onOpenChange: (open: boolean) => void; children: ReactNode }) {
  if (!open) return null
  return <div className="fixed inset-0 z-50 bg-black/40" role="presentation" onMouseDown={(event) => { if (event.target === event.currentTarget) onOpenChange(false) }}>{children}</div>
}
export const SheetContent = forwardRef<HTMLDivElement, HTMLAttributes<HTMLDivElement> & { side?: 'top' | 'right' | 'bottom' | 'left'; onClose?: () => void }>(({ className, side = 'right', onClose, children, ...props }, ref) => {
  const position = { right: 'right-0 top-0 h-full w-[min(90vw,24rem)]', left: 'left-0 top-0 h-full w-[min(90vw,24rem)]', top: 'left-0 top-0 w-full', bottom: 'bottom-0 left-0 w-full' }[side]
  return <div ref={ref} role="dialog" aria-modal="true" className={cn('fixed z-50 border-[var(--av-border)] bg-[var(--av-surface)] p-6 text-[var(--av-text)] shadow-2xl', position, side === 'right' || side === 'left' ? 'border-y-0' : 'max-h-[90vh] border-x-0', className)} {...props}>{children}<button type="button" aria-label="Close" onClick={onClose} className="absolute right-4 top-4 rounded-md p-1 text-[var(--av-text-secondary)] hover:bg-[var(--av-surface-muted)] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)]"><X className="h-4 w-4" /></button></div>
})
SheetContent.displayName = 'SheetContent'
export const SheetHeader = ({ className, ...props }: HTMLAttributes<HTMLDivElement>) => <div className={cn('flex flex-col gap-1.5', className)} {...props} />
export const SheetFooter = ({ className, ...props }: HTMLAttributes<HTMLDivElement>) => <div className={cn('mt-auto flex flex-col gap-2', className)} {...props} />
export const SheetTitle = ({ className, ...props }: HTMLAttributes<HTMLHeadingElement>) => <h2 className={cn('text-lg font-semibold', className)} {...props} />
export const SheetDescription = ({ className, ...props }: HTMLAttributes<HTMLParagraphElement>) => <p className={cn('text-sm text-[var(--av-text-secondary)]', className)} {...props} />
