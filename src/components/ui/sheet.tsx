import { forwardRef, useEffect, useRef, type HTMLAttributes, type ReactNode } from 'react'
import { X } from 'lucide-react'
import { cn } from '@/lib/utils'

export function Sheet({ open, onOpenChange, children }: { open: boolean; onOpenChange: (open: boolean) => void; children: ReactNode }) {
  if (!open) return null
  return <div className="fixed inset-0 z-50 bg-black/40 backdrop-blur-[2px]" role="presentation" onMouseDown={(event) => { if (event.target === event.currentTarget) onOpenChange(false) }}>{children}</div>
}

export const SheetContent = forwardRef<HTMLDivElement, HTMLAttributes<HTMLDivElement> & { side?: 'top' | 'right' | 'bottom' | 'left'; onClose?: () => void }>(({ className, side = 'right', onClose, children, ...props }, forwardedRef) => {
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
    ;(localRef.current?.querySelector<HTMLElement>('button:not([disabled]),a[href],input:not([disabled]),select:not([disabled]),textarea:not([disabled]),[tabindex]:not([tabindex="-1"])') ?? localRef.current)?.focus()
    const onKeyDown = (event: KeyboardEvent) => {
      if (event.key === 'Escape') { event.preventDefault(); onClose?.(); return }
      if (event.key !== 'Tab' || !localRef.current) return
      const nodes = Array.from(localRef.current.querySelectorAll<HTMLElement>('button:not([disabled]),a[href],input:not([disabled]),select:not([disabled]),textarea:not([disabled]),[tabindex]:not([tabindex="-1"])'))
      if (!nodes.length) return
      const first = nodes[0], last = nodes[nodes.length - 1]
      if (event.shiftKey && document.activeElement === first) { event.preventDefault(); last.focus() }
      else if (!event.shiftKey && document.activeElement === last) { event.preventDefault(); first.focus() }
    }
    document.addEventListener('keydown', onKeyDown)
    return () => { document.removeEventListener('keydown', onKeyDown); document.body.style.overflow = bodyOverflow; previous?.focus?.() }
  }, [onClose])
  const position = { right: 'right-0 top-0 h-full w-[min(90vw,28rem)]', left: 'left-0 top-0 h-full w-[min(90vw,28rem)]', top: 'left-0 top-0 w-full', bottom: 'bottom-0 left-0 w-full' }[side]
  return <div ref={setRef} role="dialog" aria-modal="true" tabIndex={-1} className={cn('fixed z-50 overflow-y-auto border-[var(--av-border)] bg-[var(--av-surface)] p-6 text-[var(--av-text)] shadow-2xl outline-none', position, side === 'right' ? 'border-l' : side === 'left' ? 'border-r' : side === 'top' ? 'border-b' : 'border-t', side === 'top' || side === 'bottom' ? 'max-h-[90vh]' : '', className)} {...props}>{children}<button type="button" aria-label="Close panel" onClick={onClose} className="absolute right-4 top-4 rounded-md p-1 text-[var(--av-text-secondary)] hover:bg-[var(--av-surface-muted)] hover:text-[var(--av-text)] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)]"><X className="h-4 w-4" /></button></div>
})
SheetContent.displayName = 'SheetContent'
export const SheetHeader = ({ className, ...props }: HTMLAttributes<HTMLDivElement>) => <div className={cn('flex flex-col gap-1.5', className)} {...props} />
export const SheetFooter = ({ className, ...props }: HTMLAttributes<HTMLDivElement>) => <div className={cn('mt-auto flex flex-col gap-2', className)} {...props} />
export const SheetTitle = ({ className, ...props }: HTMLAttributes<HTMLHeadingElement>) => <h2 className={cn('text-lg font-semibold', className)} {...props} />
export const SheetDescription = ({ className, ...props }: HTMLAttributes<HTMLParagraphElement>) => <p className={cn('text-sm text-[var(--av-text-secondary)]', className)} {...props} />
