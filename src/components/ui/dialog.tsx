import { createContext, forwardRef, useContext, type HTMLAttributes, type ReactNode } from 'react'
import { cn } from '@/lib/utils'
import { AvenizeIcon } from './avenize-icon'
import { AvenizeOverlay } from './avenize-primitives'

/*
 * Sanctioned adapter over the canonical overlay engine. AvenizeOverlay owns
 * positioning, focus trap, Escape and scrim behaviour; this module only adds
 * the compound API used by callers.
 */
type DialogContextValue = { open: boolean; onOpenChange: (open: boolean) => void }
const DialogContext = createContext<DialogContextValue | null>(null)

export function Dialog({ open, onOpenChange, children }: { open: boolean; onOpenChange: (open: boolean) => void; children: ReactNode }) {
  return <DialogContext.Provider value={{ open, onOpenChange }}>{children}</DialogContext.Provider>
}

export const DialogContent = forwardRef<HTMLDivElement, HTMLAttributes<HTMLDivElement>>(
  ({ className, children, id = 'avenize-dialog', ...props }, forwardedRef) => {
    const ctx = useContext(DialogContext)
    const {
      'aria-label': ariaLabel,
      'aria-labelledby': ariaLabelledBy,
      'aria-describedby': ariaDescribedBy,
      ...panelProps
    } = props

    return (
      <AvenizeOverlay
        open={ctx?.open ?? false}
        onOpenChange={ctx?.onOpenChange ?? (() => {})}
        kind="modal"
        side="center"
        ariaLabel={ariaLabel}
        ariaLabelledBy={ariaLabelledBy ?? 'avenize-dialog-title'}
        ariaDescribedBy={ariaDescribedBy}
        className={cn('av-modal-panel w-full max-w-lg overflow-auto p-6', className)}
      >
        <div
          ref={forwardedRef}
          id={id}
          className="outline-none"
          {...panelProps}
        >
          {children}
          <button
            type="button"
            aria-label="Close dialog"
            onClick={() => ctx?.onOpenChange(false)}
            className="absolute right-4 top-4 rounded-[var(--av-radius-sm)] p-1 text-[var(--av-text-secondary)] hover:bg-[var(--av-surface-muted)] hover:text-[var(--av-text)] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)]"
          >
            <AvenizeIcon name="close" size="sm" />
          </button>
        </div>
      </AvenizeOverlay>
    )
  },
)
DialogContent.displayName = 'DialogContent'

export function DialogHeader({ className, ...props }: HTMLAttributes<HTMLDivElement>) {
  return <div className={cn('flex flex-col gap-1.5 text-left', className)} {...props} />
}

export function DialogFooter({ className, ...props }: HTMLAttributes<HTMLDivElement>) {
  return <div className={cn('mt-6 flex flex-col-reverse gap-2 sm:flex-row sm:justify-end', className)} {...props} />
}

export function DialogTitle({ className, id, ...props }: HTMLAttributes<HTMLHeadingElement>) {
  return <h2 id={id ?? 'avenize-dialog-title'} className={cn('text-lg font-semibold leading-none tracking-tight', className)} {...props} />
}

export function DialogDescription({ className, id, ...props }: HTMLAttributes<HTMLParagraphElement>) {
  return <p id={id ?? 'avenize-dialog-description'} className={cn('text-sm text-[var(--av-text-secondary)]', className)} {...props} />
}
