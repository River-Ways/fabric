import { createContext, forwardRef, useContext, useEffect, useState, type HTMLAttributes, type ReactNode } from 'react'
import { X } from 'lucide-react'
import { cn } from '@/lib/utils'
import { AvenizeOverlay } from './avenize-primitives'

/**
 * Structured dialog API (§5) — a thin adapter over AvenizeOverlay, the single
 * canonical overlay engine. Focus trapping, scroll locking, Escape handling and
 * focus restoration live in AvenizeOverlay; this module only supplies the
 * header/footer/title composition so callers get a declarative dialog without a
 * second overlay implementation.
 */
type DialogContextValue = {
  onOpenChange: (open: boolean) => void
  setTitle: (title: string | undefined) => void
}
const DialogContext = createContext<DialogContextValue | null>(null)

/** The overlay announces one accessible name; use the rendered title as it. */
function titleText(children: ReactNode): string | undefined {
  if (typeof children === 'string' || typeof children === 'number') return String(children)
  return undefined
}

export function Dialog({ open, onOpenChange, children }: { open: boolean; onOpenChange: (open: boolean) => void; children: ReactNode }) {
  return (
    // DialogContent publishes the real title; this level only carries onOpenChange.
    <DialogContext.Provider value={{ onOpenChange, setTitle: () => {} }}>
      {open ? children : null}
    </DialogContext.Provider>
  )
}

export const DialogContent = forwardRef<HTMLDivElement, HTMLAttributes<HTMLDivElement> & { ariaLabel?: string }>(({ className, children, ariaLabel, ...props }, forwardedRef) => {
  const ctx = useContext(DialogContext)
  const [title, setTitle] = useState<string | undefined>(undefined)
  // DialogTitle publishes its text here so the dialog is announced by its real
  // title rather than a generic fallback.
  return (
    <DialogContext.Provider value={{ onOpenChange: ctx?.onOpenChange ?? (() => {}), setTitle }}>
      <AvenizeOverlay
        open
        onOpenChange={(open) => { if (!open) ctx?.onOpenChange(false) }}
        kind="modal"
        side="center"
        ariaLabel={ariaLabel ?? title ?? 'Dialog'}
        className={cn('w-full max-w-lg overflow-auto rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] p-6 text-[var(--av-text)] shadow-2xl outline-none', className)}
      >
        <div ref={forwardedRef} {...props}>
          {children}
          <button type="button" aria-label="Close dialog" onClick={() => ctx?.onOpenChange(false)} className="absolute right-4 top-4 rounded-md p-1 text-[var(--av-text-secondary)] hover:bg-[var(--av-surface-muted)] hover:text-[var(--av-text)] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)]"><X className="h-4 w-4" /></button>
        </div>
      </AvenizeOverlay>
    </DialogContext.Provider>
  )
})
DialogContent.displayName = 'DialogContent'
export function DialogHeader({ className, ...props }: HTMLAttributes<HTMLDivElement>) { return <div className={cn('flex flex-col gap-1.5 text-left', className)} {...props} /> }
export function DialogFooter({ className, ...props }: HTMLAttributes<HTMLDivElement>) { return <div className={cn('mt-6 flex flex-col-reverse gap-2 sm:flex-row sm:justify-end', className)} {...props} /> }
export function DialogTitle({ className, id, children, ...props }: HTMLAttributes<HTMLHeadingElement>) {
  const ctx = useContext(DialogContext)
  const text = titleText(children)
  useEffect(() => {
    ctx?.setTitle(text)
    return () => ctx?.setTitle(undefined)
  }, [ctx, text])
  return <h2 id={id ?? 'avenize-dialog-title'} className={cn('text-lg font-semibold leading-none tracking-tight', className)} {...props}>{children}</h2>
}
export function DialogDescription({ className, id, ...props }: HTMLAttributes<HTMLParagraphElement>) { return <p id={id ?? 'avenize-dialog-description'} className={cn('text-sm text-[var(--av-text-secondary)]', className)} {...props} /> }
