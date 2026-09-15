import { useEffect, useRef, type HTMLAttributes, type ReactNode } from 'react'
import { X } from 'lucide-react'
import { cn } from '@/lib/utils'

export function Dialog({ open, onOpenChange, children }: { open: boolean; onOpenChange: (open: boolean) => void; children: ReactNode }) {
  return <>{children && <div data-dialog-open={open || undefined}>{open ? children : null}</div>}</>
}
export function DialogContent({ className, children, onClose, ...props }: HTMLAttributes<HTMLDivElement> & { onClose?: () => void }) {
  const ref = useRef<HTMLDialogElement>(null)
  useEffect(() => { ref.current?.showModal() ; return () => { if (ref.current?.open) ref.current.close() } }, [])
  return <dialog ref={ref} className="fixed inset-0 z-50 m-0 max-h-none h-full w-full max-w-none bg-transparent p-0 backdrop:bg-black/50" onCancel={(e) => { e.preventDefault(); onClose?.() }} {...props}>
    <div className={cn('mx-auto mt-[10vh] w-[calc(100%-2rem)] max-w-lg rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] p-6 text-[var(--av-text)] shadow-2xl', className)}>{children}<button type="button" aria-label="Close" onClick={onClose} className="absolute right-4 top-4 rounded-md p-1 opacity-70 hover:opacity-100 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)]"><X className="h-4 w-4" /></button></div>
  </dialog>
}
export function DialogHeader({ className, ...props }: HTMLAttributes<HTMLDivElement>) { return <div className={cn('flex flex-col gap-1.5 text-left', className)} {...props} /> }
export function DialogFooter({ className, ...props }: HTMLAttributes<HTMLDivElement>) { return <div className={cn('mt-6 flex flex-col-reverse gap-2 sm:flex-row sm:justify-end', className)} {...props} /> }
export function DialogTitle({ className, ...props }: HTMLAttributes<HTMLHeadingElement>) { return <h2 className={cn('text-lg font-semibold leading-none', className)} {...props} /> }
export function DialogDescription({ className, ...props }: HTMLAttributes<HTMLParagraphElement>) { return <p className={cn('text-sm text-[var(--av-text-secondary)]', className)} {...props} /> }
