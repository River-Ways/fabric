import { X } from 'lucide-react'
import { AvenizeOverlay } from './ui'

interface ModalProps { isOpen:boolean; onClose:()=>void; title:string; children:React.ReactNode; size?:'sm'|'md'|'lg'|'xl' }

export default function Modal({ isOpen,onClose,title,children,size='md' }: ModalProps) {
  const sizeClasses={sm:'max-w-md',md:'max-w-lg',lg:'max-w-2xl',xl:'max-w-4xl'}
  return <AvenizeOverlay open={isOpen} onOpenChange={(open)=>{if(!open)onClose()}} kind="modal" side="center" ariaLabel={title}>
    {/* max-height is set in CSS, not via a Tailwind arbitrary value, so the
        declaration can carry a vh fallback ahead of the dvh value. An engine
        without dvh support otherwise drops the constraint entirely and the
        modal grows past the bottom of the screen, taking its footer with it. */}
    <div className={`av-modal-panel w-full ${sizeClasses[size]} overflow-hidden flex flex-col`}>
      <div className="flex items-center justify-between gap-4 px-6 py-4 border-b border-[var(--av-border)]">
        <h2 className="text-lg font-semibold text-[var(--av-text)]">{title}</h2>
        <button type="button" onClick={onClose} className="inline-flex items-center justify-center min-w-[44px] min-h-[44px] rounded-[var(--av-radius-sm)] text-[var(--av-text-secondary)] hover:bg-[var(--av-primary-soft)] hover:text-[var(--av-text)] transition-colors focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)]" aria-label={`Close ${title}`}><X size={18}/></button>
      </div>
      <div className="min-h-0 overflow-y-auto">{children}</div>
    </div>
  </AvenizeOverlay>
}
