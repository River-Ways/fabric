import { forwardRef, type HTMLAttributes, type ReactNode } from 'react'
import { X } from 'lucide-react'
import { cn } from '@/lib/utils'

type DialogContextValue = { onOpenChange: (open: boolean) => void }
import { createContext, useContext } from 'react'
const DialogContext = createContext<DialogContextValue | null>(null)

export function Dialog({ open, onOpenChange, children }: { open: boolean; onOpenChange: (open: boolean) => void; children: ReactNode }) {
  return <DialogContext.Provider value={{ onOpenChange }}>{open ? children : null}</DialogContext.Provider>
}

export const DialogContent = forwardRef<HTMLDialogElement, HTMLAttributes<HTMLDialogElement>>(({ className, children, ...props }, ref) => {
  const ctx = useContext(DialogContext)
  return <dialog ref={ref} open aria-modal="true" className="fixed inset-0 z-50 m-0 h-full w-full max-h-none max-w-none bg-black/40 p-4 backdrop:bg-transparent" onClick={(event) => { if (event.target === event.currentTarget) ctx?.onOpenChange(false) }} {...props}>
    <div className={cn('relative mx-auto mt-[5vh] max-h-[90vh] w-full max-w-lg overflow-auto rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] p-6 text-[var(--av-text)] shadow-2xl', className)}>{children}<button type="button" aria-label="Close" onClick={() => ctx?.onOpenChange(false)} className="absolute right-4 top-4 rounded-md p-1 text-[var(--av-text-secondary)] hover:bg-[var(--av-surface-muted)] hover:text-[var(--av-text)] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)]"><X className="h-4 w-4" /></button></div>
  </dialog>
})
DialogContent.displayName = 'DialogContent'
export function DialogHeader({ className, ...props }: HTMLAttributes<HTMLDivElement>) { return <div className={cn('flex flex-col gap-1.5 text-left', className)} {...props} /> }
export function DialogFooter({ className, ...props }: HTMLAttributes<HTMLDivElement>) { return <div className={cn('mt-6 flex flex-col-reverse gap-2 sm:flex-row sm:justify-end', className)} {...props} /> }
export function DialogTitle({ className, ...props }: HTMLAttributes<HTMLHeadingElement>) { return <h2 className={cn('text-lg font-semibold leading-none tracking-tight', className)} {...props} /> }
export function DialogDescription({ className, ...props }: HTMLAttributes<HTMLParagraphElement>) { return <p className={cn('text-sm text-[var(--av-text-secondary)]', className)} {...props} /> }
