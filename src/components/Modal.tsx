import { AvenizeIcon } from './ui'
import { AvenizeOverlay } from './ui'

interface ModalProps {
  isOpen: boolean
  onClose: () => void
  title: string
  children: React.ReactNode
  size?: 'sm' | 'md' | 'lg' | 'xl'
  /**
   * The scrolling part of the dialog.
   *
   * When `footer` is supplied, `children` becomes the scroll region and
   * `footer` is pinned outside it, so the actions can never be pushed below the
   * fold by a long form. Without `footer` the previous behaviour is preserved
   * exactly: `children` scrolls as one block.
   */
  footer?: React.ReactNode
}

const sizeClasses = { sm: 'max-w-md', md: 'max-w-lg', lg: 'max-w-2xl', xl: 'max-w-4xl' }

export default function Modal({ isOpen, onClose, title, children, size = 'md', footer }: ModalProps) {
  return (
    <AvenizeOverlay open={isOpen} onOpenChange={open => { if (!open) onClose() }} kind="modal" side="center" ariaLabel={title}>
      <div className={`av-modal-panel w-full ${sizeClasses[size]} overflow-hidden flex flex-col`}>
        <div className="flex items-center justify-between gap-4 px-6 py-4 border-b border-[var(--av-border)]">
          <h2 className="text-lg font-semibold text-[var(--av-text)]">{title}</h2>
          <button
            type="button"
            onClick={onClose}
            className="inline-flex items-center justify-center min-w-[44px] min-h-[44px] rounded-[var(--av-radius-sm)] text-[var(--av-text-secondary)] hover:bg-[var(--av-primary-soft)] hover:text-[var(--av-text)] transition-colors focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)]"
            aria-label={`Close ${title}`}
          >
            <AvenizeIcon name="close" size="sm" />
          </button>
        </div>
        <div className="min-h-0 overflow-y-auto">{children}</div>
        {footer && <div className="border-t border-[var(--av-border)]">{footer}</div>}
      </div>
    </AvenizeOverlay>
  )
}
