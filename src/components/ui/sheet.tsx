import { createContext, forwardRef, useContext, type HTMLAttributes, type ReactNode } from 'react'
import { AvenizeIcon } from './avenize-icon'
import { AvenizeOverlay } from './avenize-primitives'
import { cn } from '@/lib/utils'

type SheetContextValue = {
  open: boolean
  onOpenChange: (open: boolean) => void
}
const SheetContext = createContext<SheetContextValue | null>(null)

export function Sheet({ open, onOpenChange, children }: { open: boolean; onOpenChange: (open: boolean) => void; children: ReactNode }) {
  return <SheetContext.Provider value={{ open, onOpenChange }}>{children}</SheetContext.Provider>
}

export const SheetContent = forwardRef<
  HTMLDivElement,
  HTMLAttributes<HTMLDivElement> & {
    side?: 'top' | 'right' | 'bottom' | 'left'
    onClose?: () => void
  }
>(({ className, side = 'right', onClose, children, ...props }, forwardedRef) => {
  const context = useContext(SheetContext)
  if (!context) throw new Error('SheetContent must be used within Sheet')
  const {
    'aria-label': ariaLabel,
    'aria-labelledby': ariaLabelledBy,
    'aria-describedby': ariaDescribedBy,
    ...panelProps
  } = props
  const close = () => {
    onClose?.()
    context.onOpenChange(false)
  }

  return (
    <AvenizeOverlay
      open={context.open}
      onOpenChange={context.onOpenChange}
      kind="sheet"
      side={side}
      ariaLabel={ariaLabel}
      ariaLabelledBy={ariaLabelledBy ?? 'avenize-sheet-title'}
      ariaDescribedBy={ariaDescribedBy}
      className={cn('overflow-y-auto p-6', className)}
    >
      <div ref={forwardedRef} {...panelProps}>
        {children}
        <button
          type="button"
          aria-label="Close panel"
          onClick={close}
          className="absolute right-4 top-4 inline-flex min-h-11 min-w-11 items-center justify-center rounded-[var(--av-radius-control)] text-[var(--av-text-secondary)] hover:bg-[var(--av-surface-muted)] hover:text-[var(--av-text)] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)]"
        >
          <AvenizeIcon name="close" size="sm" />
        </button>
      </div>
    </AvenizeOverlay>
  )
})
SheetContent.displayName = 'SheetContent'

export const SheetHeader = ({ className, ...props }: HTMLAttributes<HTMLDivElement>) => (
  <div className={cn('flex flex-col gap-1.5', className)} {...props} />
)
export const SheetFooter = ({ className, ...props }: HTMLAttributes<HTMLDivElement>) => (
  <div className={cn('mt-auto flex flex-col gap-2', className)} {...props} />
)
export const SheetTitle = ({ className, id = 'avenize-sheet-title', ...props }: HTMLAttributes<HTMLHeadingElement>) => (
  <h2 id={id} className={cn('text-lg font-semibold', className)} {...props} />
)
export const SheetDescription = ({ className, ...props }: HTMLAttributes<HTMLParagraphElement>) => (
  <p className={cn('text-sm text-[var(--av-text-secondary)]', className)} {...props} />
)
