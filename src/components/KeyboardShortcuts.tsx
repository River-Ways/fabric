import { Keyboard } from 'lucide-react'
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from '@/components/ui/dialog'

interface Shortcut { keys: string[]; label: string; description?: string; category: string }
const SHORTCUTS: Shortcut[] = [
  { keys: ['⌘', 'K'], label: 'Command Palette', description: 'Quickly search and navigate', category: 'Global' },
  { keys: ['⌘', '/'], label: 'Show Shortcuts', description: 'View all keyboard shortcuts', category: 'Global' },
  { keys: ['⌘', 'N'], label: 'New Item', description: 'Create a new item', category: 'Global' },
  { keys: ['⌘', 'S'], label: 'Save', description: 'Save current changes', category: 'Global' },
  { keys: ['Esc'], label: 'Close Dialog', description: 'Close any open dialog or panel', category: 'Global' },
  { keys: ['G', 'D'], label: 'Go to Dashboard', description: 'Navigate to dashboard', category: 'Navigation' },
  { keys: ['G', 'C'], label: 'Go to Chat', description: 'Navigate to chat', category: 'Navigation' },
  { keys: ['G', 'S'], label: 'Go to Settings', description: 'Navigate to settings', category: 'Navigation' },
  { keys: ['G', 'H'], label: 'Go to Home', description: 'Navigate to home', category: 'Navigation' },
  { keys: ['⌘', 'B'], label: 'Bold', description: 'Make text bold', category: 'Editor' },
  { keys: ['⌘', 'I'], label: 'Italic', description: 'Make text italic', category: 'Editor' },
  { keys: ['⌘', 'Z'], label: 'Undo', description: 'Undo last action', category: 'Editor' },
  { keys: ['⌘', 'Enter'], label: 'Submit', description: 'Submit form or message', category: 'Editor' },
]

export function KeyboardShortcutsModal({ isOpen, onClose }: { isOpen: boolean; onClose: () => void }) {
  const categories = [...new Set(SHORTCUTS.map((s) => s.category))]
  return (
    <Dialog open={isOpen} onOpenChange={(open) => !open && onClose()}>
      <DialogContent className="max-w-2xl p-0 overflow-hidden">
        <DialogHeader className="border-b border-[var(--av-border)] px-6 py-4">
          <div className="flex items-center gap-3"><div className="flex h-9 w-9 items-center justify-center rounded-lg bg-[var(--av-primary-soft)]"><Keyboard className="h-5 w-5 text-[var(--av-primary)]" /></div><div><DialogTitle>Keyboard Shortcuts</DialogTitle><DialogDescription>Navigate Avenize faster with keyboard commands.</DialogDescription></div></div>
        </DialogHeader>
        <div className="max-h-[60vh] overflow-y-auto p-6">
          {categories.map((category) => <section key={category} className="mb-6 last:mb-0"><h3 className="mb-3 text-xs font-semibold uppercase tracking-wider text-[var(--av-text-secondary)]">{category}</h3><div className="space-y-1">{SHORTCUTS.filter((s) => s.category === category).map((shortcut, index) => <div key={`${category}-${index}`} className="flex items-center justify-between gap-4 rounded-lg px-3 py-2.5 hover:bg-[var(--av-surface-muted)]"><div className="min-w-0"><p className="text-sm font-medium text-[var(--av-text)]">{shortcut.label}</p>{shortcut.description && <p className="text-xs text-[var(--av-text-secondary)]">{shortcut.description}</p>}</div><div className="flex shrink-0 items-center gap-1">{shortcut.keys.map((key, keyIndex) => <kbd key={keyIndex} className="rounded border border-[var(--av-border)] bg-[var(--av-surface-muted)] px-2 py-1 text-xs font-medium text-[var(--av-text-secondary)]">{key}</kbd>)}</div></div>)}</div></section>)}
        </div>
        <div className="border-t border-[var(--av-border)] px-6 py-3 text-center text-xs text-[var(--av-text-secondary)]">Press <kbd className="rounded border border-[var(--av-border)] px-1.5 py-0.5">⌘</kbd> + <kbd className="rounded border border-[var(--av-border)] px-1.5 py-0.5">K</kbd> anywhere to open the command palette.</div>
      </DialogContent>
    </Dialog>
  )
}

export function ShortcutHint({ shortcut, label }: { shortcut: string[]; label: string }) { return <div className="flex items-center gap-2 text-sm text-[var(--av-text-secondary)]"><span>{label}</span><div className="flex items-center gap-0.5">{shortcut.map((key, index) => <kbd key={index} className="rounded border border-[var(--av-border)] bg-[var(--av-surface-muted)] px-1.5 py-0.5 text-xs">{key}</kbd>)}</div></div> }
export function ShortcutBadge({ shortcut }: { shortcut: string[] }) { if (!shortcut.length) return null; return <div className="flex items-center gap-0.5">{shortcut.map((key, index) => <kbd key={index} className="rounded border border-[var(--av-border)] bg-[var(--av-surface-muted)] px-1.5 py-0.5 text-[10px] text-[var(--av-text-secondary)]">{key}</kbd>)}</div> }
