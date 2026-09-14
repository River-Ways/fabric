import { useEffect, useRef } from 'react'
import { X, Keyboard } from 'lucide-react'
import { AvenizeOverlay } from './ui'

interface Shortcut {
  keys: string[]
  label: string
  description?: string
  category: string
}

const SHORTCUTS: Shortcut[] = [
  { keys: ['⌘', 'K'], label: 'Command Palette', description: 'Quickly search and navigate', category: 'Global' },
  { keys: ['⌘', '/'], label: 'Show Shortcuts', description: 'View all keyboard shortcuts', category: 'Global' },
  { keys: ['⌘', 'N'], label: 'New Item', description: 'Create a new item', category: 'Global' },
  { keys: ['⌘', 'S'], label: 'Save', description: 'Save current changes', category: 'Global' },
  { keys: ['⌘', 'Shift', 'S'], label: 'Save As', description: 'Save with new name', category: 'Global' },
  { keys: ['Esc'], label: 'Close Dialog', description: 'Close any open dialog or panel', category: 'Global' },
  { keys: ['G', 'D'], label: 'Go to Dashboard', description: 'Navigate to dashboard', category: 'Navigation' },
  { keys: ['G', 'C'], label: 'Go to Chat', description: 'Navigate to chat', category: 'Navigation' },
  { keys: ['G', 'S'], label: 'Go to Settings', description: 'Navigate to settings', category: 'Navigation' },
  { keys: ['G', 'H'], label: 'Go to Home', description: 'Navigate to home', category: 'Navigation' },
  { keys: ['⌘', 'B'], label: 'Bold', description: 'Make text bold', category: 'Editor' },
  { keys: ['⌘', 'I'], label: 'Italic', description: 'Make text italic', category: 'Editor' },
  { keys: ['⌘', 'Z'], label: 'Undo', description: 'Undo last action', category: 'Editor' },
  { keys: ['⌘', 'Shift', 'Z'], label: 'Redo', description: 'Redo last action', category: 'Editor' },
  { keys: ['⌘', 'Enter'], label: 'Submit', description: 'Submit form or message', category: 'Editor' },
]

interface KeyboardShortcutsProps {
  isOpen: boolean
  onClose: () => void
}

export function KeyboardShortcutsModal({ isOpen, onClose }: KeyboardShortcutsProps) {
  const modalRef = useRef<HTMLDivElement>(null)

  useEffect(() => {
    if (isOpen) modalRef.current?.focus()
  }, [isOpen])

  if (!isOpen) return null

  const categories = [...new Set(SHORTCUTS.map((s) => s.category))]

  return (
    <AvenizeOverlay
      open={isOpen}
      onOpenChange={(open) => { if (!open) onClose() }}
      kind="modal"
      side="center"
      ariaLabel="Keyboard Shortcuts"
    >
      <div ref={modalRef} className="w-full max-w-2xl max-h-[80dvh] overflow-hidden flex flex-col">
        <div className="flex items-center justify-between gap-3 px-6 py-4 border-b border-[var(--av-border)]">
          <div className="flex items-center gap-3">
            <div className="p-2 rounded-[var(--av-radius-sm)] bg-[var(--av-primary-soft)]">
              <Keyboard size={20} className="text-[var(--av-primary)]" />
            </div>
            <div>
              <h2 className="text-lg font-semibold text-[var(--av-text)]">Keyboard Shortcuts</h2>
              <p className="text-sm text-[var(--av-text-muted)]">Press Esc to close</p>
            </div>
          </div>
          <button
            type="button"
            onClick={onClose}
            className="inline-flex items-center justify-center min-w-[44px] min-h-[44px] rounded-[var(--av-radius-sm)] text-[var(--av-text-secondary)] hover:bg-[var(--av-surface-3)] transition-colors"
            aria-label="Close keyboard shortcuts"
          >
            <X size={20} />
          </button>
        </div>

        <div className="min-h-0 overflow-y-auto p-6">
          {categories.map((category) => (
            <div key={category} className="mb-6 last:mb-0">
              <h3 className="text-xs font-semibold text-[var(--av-text-muted)] uppercase tracking-wider mb-3">
                {category}
              </h3>
              <div className="space-y-1">
                {SHORTCUTS.filter((s) => s.category === category).map((shortcut, index) => (
                  <div key={`${shortcut.category}-${index}`} className="flex items-center justify-between gap-4 py-2 px-3 rounded-[var(--av-radius-sm)] hover:bg-[var(--av-surface-2)]">
                    <div className="min-w-0">
                      <p className="text-sm font-medium text-[var(--av-text)]">{shortcut.label}</p>
                      {shortcut.description && <p className="text-xs text-[var(--av-text-muted)]">{shortcut.description}</p>}
                    </div>
                    <div className="flex items-center gap-1 shrink-0">
                      {shortcut.keys.map((key, keyIndex) => (
                        <kbd key={keyIndex} className="px-2 py-1 text-xs font-medium bg-[var(--av-surface-3)] rounded text-[var(--av-text-secondary)]">{key}</kbd>
                      ))}
                    </div>
                  </div>
                ))}
              </div>
            </div>
          ))}
        </div>

        <div className="px-6 py-4 border-t border-[var(--av-border)] bg-[var(--av-surface-2)]">
          <p className="text-xs text-[var(--av-text-muted)] text-center">
            Pro tip: Press <kbd className="px-1.5 py-0.5 bg-[var(--av-surface-3)] rounded text-[var(--av-text-secondary)]">⌘</kbd> + <kbd className="px-1.5 py-0.5 bg-[var(--av-surface-3)] rounded text-[var(--av-text-secondary)]">K</kbd> anywhere to open the command palette
          </p>
        </div>
      </div>
    </AvenizeOverlay>
  )
}

export function ShortcutHint({ shortcut, label }: { shortcut: string[]; label: string }) {
  return (
    <div className="flex items-center gap-2 text-sm text-[var(--av-text-muted)]">
      <span>{label}</span>
      <div className="flex items-center gap-0.5">
        {shortcut.map((key, index) => <kbd key={index} className="px-1.5 py-0.5 text-xs font-medium bg-[var(--av-surface-3)] rounded text-[var(--av-text-secondary)]">{key}</kbd>)}
      </div>
    </div>
  )
}

export function ShortcutBadge({ shortcut }: { shortcut: string[] }) {
  if (shortcut.length === 0) return null
  return <div className="flex items-center gap-0.5">{shortcut.map((key, index) => <kbd key={index} className="px-1.5 py-0.5 text-[10px] font-medium bg-[var(--av-surface-3)] rounded text-[var(--av-text-muted)]">{key}</kbd>)}</div>
}
