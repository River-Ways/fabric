import React, { forwardRef, useEffect, useRef } from 'react'

export type AvenizeCardVariant = 'flat' | 'elevated' | 'featured' | 'interactive'
export interface AvenizeCardProps extends React.HTMLAttributes<HTMLDivElement> { variant?: AvenizeCardVariant; selected?: boolean; disabled?: boolean; interactive?: boolean }

export const AvenizeCard = forwardRef<HTMLDivElement, AvenizeCardProps>(({ variant = 'flat', selected = false, disabled = false, interactive = false, className = '', onClick, onKeyDown, role, tabIndex, ...props }, ref) => {
  const isInteractive = interactive || Boolean(onClick)
  return <div {...props} ref={ref} className={['av-card-base', className].filter(Boolean).join(' ')} data-variant={isInteractive ? 'interactive' : variant} data-selected={selected} data-disabled={disabled} role={isInteractive ? role ?? 'button' : role} tabIndex={isInteractive && !disabled ? tabIndex ?? 0 : tabIndex} onClick={disabled ? undefined : onClick} onKeyDown={(event) => { onKeyDown?.(event); if (disabled || !onClick || event.defaultPrevented) return; if (event.key === 'Enter' || event.key === ' ') { event.preventDefault(); event.currentTarget.click() } }} />
})
AvenizeCard.displayName = 'AvenizeCard'

export const AvenizeCardHeader = ({ className = '', ...props }: React.HTMLAttributes<HTMLDivElement>) => <div {...props} className={['av-card-header', className].filter(Boolean).join(' ')} />
export const AvenizeCardContent = ({ className = '', ...props }: React.HTMLAttributes<HTMLDivElement>) => <div {...props} className={['av-card-content', className].filter(Boolean).join(' ')} />
export const AvenizeCardFooter = ({ className = '', ...props }: React.HTMLAttributes<HTMLDivElement>) => <div {...props} className={['av-card-footer', className].filter(Boolean).join(' ')} />

export type AvenizeOverlayKind = 'popover' | 'menu' | 'panel' | 'sheet' | 'modal'
export type AvenizeOverlaySide = 'center' | 'right' | 'left' | 'bottom' | 'top'
export interface AvenizeOverlayProps extends Omit<React.HTMLAttributes<HTMLDivElement>, 'children' | 'role' | 'tabIndex' | 'onMouseDown'> { open: boolean; onOpenChange: (open: boolean) => void; children: React.ReactNode; kind?: AvenizeOverlayKind; side?: AvenizeOverlaySide; ariaLabel?: string; ariaLabelledBy?: string; ariaDescribedBy?: string; closeOnEscape?: boolean; closeOnScrim?: boolean; closeOnOutside?: boolean; className?: string; anchored?: boolean; anchorAlign?: 'start' | 'center' | 'end' }

const FOCUSABLE_SELECTOR = ['a[href]', 'area[href]', 'button:not([disabled])', 'input:not([disabled]):not([type="hidden"])', 'select:not([disabled])', 'textarea:not([disabled])', 'iframe', 'object', 'embed', '[contenteditable="true"]', '[tabindex]:not([tabindex="-1"])'].join(',')

export const AvenizeOverlay = ({ open, onOpenChange, children, kind = 'modal', side = kind === 'modal' ? 'center' : 'right', ariaLabel, ariaLabelledBy, ariaDescribedBy, closeOnEscape = true, closeOnScrim = true, closeOnOutside = false, className = '', anchored = false, anchorAlign = 'end', ...panelProps }: AvenizeOverlayProps) => {
  const panelRef = useRef<HTMLDivElement>(null)
  const previousActiveElementRef = useRef<HTMLElement | null>(null)
  const onOpenChangeRef = useRef(onOpenChange)
  onOpenChangeRef.current = onOpenChange

  useEffect(() => {
    if (!open) return
    previousActiveElementRef.current = document.activeElement instanceof HTMLElement ? document.activeElement : null
    const previousOverflow = document.body.style.overflow
    const panel = panelRef.current
    const modalLike = !anchored && (kind === 'sheet' || kind === 'modal')
    if (modalLike) document.body.style.overflow = 'hidden'
    const focusPanel = () => { const firstFocusable = panel?.querySelector<HTMLElement>(FOCUSABLE_SELECTOR); (firstFocusable ?? panel)?.focus() }
    const handler = (event: KeyboardEvent) => {
      if (event.key === 'Escape' && closeOnEscape) { event.preventDefault(); onOpenChangeRef.current(false); return }
      if (event.key !== 'Tab' || !panel || kind === 'popover' || kind === 'menu') return
      const focusable = Array.from(panel.querySelectorAll<HTMLElement>(FOCUSABLE_SELECTOR))
      if (focusable.length === 0) { event.preventDefault(); panel.focus(); return }
      const first = focusable[0], last = focusable[focusable.length - 1]
      if (event.shiftKey && document.activeElement === first) { event.preventDefault(); last.focus() }
      else if (!event.shiftKey && document.activeElement === last) { event.preventDefault(); first.focus() }
    }
    const outsideHandler = (event: PointerEvent) => {
      const target = event.target
      if (target instanceof Node && panel && !panel.contains(target)) onOpenChangeRef.current(false)
    }
    document.addEventListener('keydown', handler)
    if (closeOnOutside) document.addEventListener('pointerdown', outsideHandler)
    const timer = anchored ? null : window.setTimeout(focusPanel, 0)
    return () => { if (timer !== null) window.clearTimeout(timer); document.removeEventListener('keydown', handler); if (closeOnOutside) document.removeEventListener('pointerdown', outsideHandler); if (modalLike) document.body.style.overflow = previousOverflow; const previous = previousActiveElementRef.current; if (previous?.isConnected) previous.focus() }
  }, [open, closeOnEscape, closeOnOutside, anchored, kind])

  if (!open) return null
  const modalLike = !anchored && (kind === 'sheet' || kind === 'modal')
  return <>
    {modalLike && <div className="av-overlay-scrim" aria-hidden="true" onMouseDown={() => closeOnScrim && onOpenChangeRef.current(false)} />}
    <div {...panelProps} ref={panelRef} className={['av-overlay-panel', className].filter(Boolean).join(' ')} data-kind={kind} data-side={side} data-anchored={anchored || undefined} data-anchor-align={anchored ? anchorAlign : undefined} role={kind === 'menu' ? 'menu' : kind === 'popover' ? 'dialog' : 'dialog'} aria-modal={modalLike || undefined} aria-label={ariaLabel} aria-labelledby={ariaLabelledBy} aria-describedby={ariaDescribedBy} tabIndex={-1} onMouseDown={(event) => event.stopPropagation()}>{children}</div>
  </>
}

export interface AvenizeTaskbarItem { id: string; label: string; icon?: React.ReactNode; shortcut?: string; active?: boolean; disabled?: boolean; onClick?: () => void }
export interface AvenizeTaskbarProps extends React.HTMLAttributes<HTMLElement> { items: AvenizeTaskbarItem[]; position?: 'bottom' | 'top' | 'inline'; state?: 'resting' | 'contextual' | 'focus' | 'command' }
export const AvenizeTaskbar = forwardRef<HTMLElement, AvenizeTaskbarProps>(({ items, position = 'bottom', state = 'resting', className = '', ...props }, ref) => <nav {...props} ref={ref} className={['av-taskbar', className].filter(Boolean).join(' ')} data-position={position} data-state={state} aria-label="Avenize actions">{items.map(item => <button key={item.id} type="button" className="av-taskbar-item" data-active={item.active ?? false} disabled={item.disabled} aria-current={item.active ? 'page' : undefined} title={item.shortcut ? `${item.label} (${item.shortcut})` : item.label} onClick={item.onClick}>{item.icon}<span>{item.label}</span>{item.shortcut && <kbd aria-hidden="true">{item.shortcut}</kbd>}</button>)}</nav>)
AvenizeTaskbar.displayName = 'AvenizeTaskbar'

export const AvenizeMotion = { durations: { instant: 'var(--av-motion-instant)', fast: 'var(--av-motion-fast)', normal: 'var(--av-motion-normal)', structural: 'var(--av-motion-structural)', emphasis: 'var(--av-motion-emphasis)' }, easing: { standard: 'var(--av-ease-standard)', enter: 'var(--av-ease-enter)', exit: 'var(--av-ease-exit)' } } as const
