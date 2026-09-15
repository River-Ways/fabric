import { createContext, forwardRef, useContext, useEffect, useRef, type HTMLAttributes, type ReactNode } from 'react'
import { X } from 'lucide-react'
import { cn } from '@/lib/utils'

type DialogContextValue = { onOpenChange: (open: boolean) => void }
const DialogContext = createContext<DialogContextValue | null>(null)

export function Dialog({ open, onOpenChange, children }: { open: boolean; onOpenChange: (open: boolean) => void; children: ReactNode }) {
  return <DialogContext.Provider value={{ onOpenChange }}>{open ? children : null}</DialogContext.Provider>
}

export const DialogContent = forwardRef<HTMLDivElement, HTMLAttributes<HTMLDivElement>>(({ className, children, id = 'avenize-dialog', ...props }, forwardedRef) => {
  const ctx = useContext(DialogContext)
  const localRef = useRef<HTMLDivElement | null>(null)
  const setRef = (node: HTMLDivElement | null) => {
    localRef.current = node
    if (typeof forwardedRef === 'function') forwardedRef(node)
    else if (forwardedRef) forwardedRef.current = node
  }
  useEffect(() => {
    const previous = document.activeElement as HTMLElement | null
    const bodyOverflow = document.body.style.overflow
    document.body.style.overflow = 'hidden'
    const focusable = localRef.current?.querySelector<HTMLElement>('button:not([disabled]),a[href],input:not([disabled]),select:not([disabled]),textarea:not([disabled]),[tabindex]:not([tabindex="-1"])')
    ;(focusable ?? localRef.current)?.focus()
    const onKeyDown = (event: KeyboardEvent) => {
      if (event.key === 'Escape') { event.preventDefault(); ctx?.onOpenChange(false); return }
      if (event.key !== 'Tab' || !localRef.current) return
      const nodes = Array.from(localRef.current.querySelectorAll<HTMLElement>('button:not([disabled]),a[href],input:not([disabled]),select:not([disabled]),textarea:not([disabled]),[tabindex]:not([tabindex="-1"])'))
      if (!nodes.length) return
      const first = nodes[0], last = nodes[nodes.length - 1]
      if (event.shiftKey && document.activeElement === first) { event.preventDefault(); last.focus() }
      else if (!event.shiftKey && document.activeElement === last) { event.preventDefault(); first.focus() }
    }
    document.addEventListener('keydown', onKeyDown)
    return () => { document.removeEventListener('keydown', onKeyDown); document.body.style.overflow = bodyOverflow; previous?.focus?.() }
  }, [ctx?.onOpenChange])
  return <div className="fixed inset-0 z-50 flex items-start justify-center overflow-y-auto bg-black/40 p-4 backdrop-blur-[2px]" role="presentation" onMouseDown={(event) => { if (event.target === event.currentTarget) ctx?.onOpenChange(false) }}>
    <div ref={setRef} id={id} role="dialog" aria-modal="true" aria-labelledby="avenize-dialog-title" aria-describedby="avenize-dialog-description" tabIndex={-1} className={cn('relative my-[5vh] w-full max-w-lg overflow-auto rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] p-6 text-[var(--av-text)] shadow-2xl outline-none', className)} onMouseDown={(event) => event.stopPropagation()} {...props}>
      {children}
      <button type="button" aria-label="Close dialog" onClick={() => ctx?.onOpenChange(false)} className="absolute right-4 top-4 rounded-md p-1 text-[var(--av-text-secondary)] hover:bg-[var(--av-surface-muted)] hover:text-[var(--av-text)] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)]"><X className="h-4 w-4" /></button>
    </div>
  </div>
})
DialogContent.displayName = 'DialogContent'
export function DialogHeader({ className, ...props }: HTMLAttributes<HTMLDivElement>) { return <div className={cn('flex flex-col gap-1.5 text-left', className)} {...props} /> }
export function DialogFooter({ className, ...props }: HTMLAttributes<HTMLDivElement>) { return <div className={cn('mt-6 flex flex-col-reverse gap-2 sm:flex-row sm:justify-end', className)} {...props} /> }
export function DialogTitle({ className, id, ...props }: HTMLAttributes<HTMLHeadingElement>) { return <h2 id={id ?? 'avenize-dialog-title'} className={cn('text-lg font-semibold leading-none tracking-tight', className)} {...props} /> }
export function DialogDescription({ className, id, ...props }: HTMLAttributes<HTMLParagraphElement>) { return <p id={id ?? 'avenize-dialog-description'} className={cn('text-sm text-[var(--av-text-secondary)]', className)} {...props} /> }
