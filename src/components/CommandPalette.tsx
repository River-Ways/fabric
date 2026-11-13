import { useState, useEffect, useRef, useCallback, useMemo } from 'react'
import { Search } from 'lucide-react'
import { useNavigate } from 'react-router-dom'
import { useKeyboardShortcuts, formatShortcut, type KeyboardShortcut } from '../hooks/useKeyboardShortcuts'
import { useAuth } from '../lib/AuthContext'
import { useBusiness } from '../lib/BusinessContext'
import { businessSearch, type BusinessSearchHit, type SearchEntityType } from '../lib/businessOS'
import { Dialog, DialogContent } from '@/components/ui/dialog'
import { Input } from '@/components/ui/input'
import { Button } from '@/components/ui/button'
import { cn } from '@/lib/utils'

export interface CommandItem {
  id: string
  label: string
  description?: string
  icon?: React.ReactNode
  shortcut?: Partial<KeyboardShortcut>
  category?: string
  action: () => void
  disabled?: boolean
}

interface CommandPaletteProps { isOpen: boolean; onClose: () => void; items: CommandItem[] }

const TYPE_ICON: Record<SearchEntityType, string> = { staff: '👤', contact: '👥', lead: '✨', meeting: '📹', objective: '🎯', quote: '💬', order: '📦', task: '✅', activity: '⚡' }
const TYPE_CATEGORY: Record<SearchEntityType, string> = { staff: 'People', contact: 'Contacts', lead: 'Leads', meeting: 'Meetings', objective: 'Objectives', quote: 'Quotes', order: 'Orders', task: 'Tasks', activity: 'Activity' }

export default function CommandPalette({ isOpen, onClose, items }: CommandPaletteProps) {
  const [query, setQuery] = useState('')
  const [selectedIndex, setSelectedIndex] = useState(0)
  const [searchHits, setSearchHits] = useState<BusinessSearchHit[]>([])
  const [searching, setSearching] = useState(false)
  const [searchScopeBlocked, setSearchScopeBlocked] = useState(false)
  const inputRef = useRef<HTMLInputElement>(null)
  const listRef = useRef<HTMLDivElement>(null)
  const navigate = useNavigate()
  const { activeBusinessId, accessibleBusinesses, loading: businessContextLoading } = useBusiness()
  const searchSeq = useRef(0)

  useEffect(() => {
    const q = query.trim()
    const seq = ++searchSeq.current
    if (q.length < 2) { setSearchHits([]); setSearching(false); setSearchScopeBlocked(false); return }
    if (businessContextLoading || !activeBusinessId || accessibleBusinesses.length > 1) {
      // The legacy business_search RPC still infers a tenant from the first
      // staff row. Do not call it when the user can access multiple businesses.
      setSearchHits([])
      setSearching(false)
      setSearchScopeBlocked(!businessContextLoading && accessibleBusinesses.length > 1)
      return
    }
    setSearchScopeBlocked(false)
    setSearching(true)
    const t = setTimeout(async () => {
      const res = await businessSearch(q)
      if (seq !== searchSeq.current) return
      setSearching(false)
      setSearchHits(res?.authorized ? res.results : [])
    }, 200)
    return () => clearTimeout(t)
  }, [query, activeBusinessId, accessibleBusinesses.length, businessContextLoading])

  const searchItems = useMemo<CommandItem[]>(() => searchHits.map((hit) => ({
    id: `search-${hit.type}-${hit.id}`, label: hit.title,
    description: [hit.subtitle, hit.detail].filter(Boolean).join(' · ') || undefined,
    category: TYPE_CATEGORY[hit.type] ?? 'Results',
    icon: <span aria-hidden>{TYPE_ICON[hit.type] ?? '🔎'}</span>, action: () => navigate(hit.route),
  })), [searchHits, navigate])

  const filteredItems = useMemo(() => {
    const q = query.toLowerCase()
    const navMatches = !q ? items : items.filter((item) => item.label.toLowerCase().includes(q) || item.description?.toLowerCase().includes(q) || item.category?.toLowerCase().includes(q))
    return [...searchItems, ...navMatches]
  }, [items, query, searchItems])

  useEffect(() => { if (isOpen) { setQuery(''); setSelectedIndex(0); requestAnimationFrame(() => inputRef.current?.focus()) } }, [isOpen])
  useEffect(() => { setSelectedIndex(0) }, [query])
  useEffect(() => { const el = listRef.current?.children[selectedIndex] as HTMLElement | undefined; el?.scrollIntoView({ block: 'nearest' }) }, [selectedIndex])

  const executeCommand = useCallback((item: CommandItem) => { if (!item.disabled) { item.action(); onClose() } }, [onClose])
  useKeyboardShortcuts([
    { key: 'ArrowDown', action: () => setSelectedIndex((i) => Math.min(i + 1, Math.max(filteredItems.length - 1, 0))) },
    { key: 'ArrowUp', action: () => setSelectedIndex((i) => Math.max(i - 1, 0)) },
    { key: 'Enter', action: () => filteredItems[selectedIndex] && executeCommand(filteredItems[selectedIndex]) },
    { key: 'Escape', action: onClose },
  ], { enabled: isOpen })

  const grouped = filteredItems.reduce((acc, item) => { const category = item.category || 'Actions'; (acc[category] ??= []).push(item); return acc }, {} as Record<string, CommandItem[]>)
  let globalIndex = -1

  return (
    <Dialog open={isOpen} onOpenChange={(open) => !open && onClose()}>
      <DialogContent className="max-w-2xl overflow-hidden p-0" aria-label="Avenize Command Palette">
        <div className="flex items-center gap-3 border-b border-[var(--av-border)] px-4">
          <Search className="h-5 w-5 shrink-0 text-[var(--av-text-secondary)]" aria-hidden="true" />
          <Input ref={inputRef} value={query} onChange={(e) => setQuery(e.target.value)} placeholder="Search your business or type a command..." aria-label="Search commands and business records" className="border-0 px-0 shadow-none focus-visible:ring-0" />
          <kbd className="hidden rounded-md bg-[var(--av-surface-muted)] px-2 py-1 text-xs text-[var(--av-text-secondary)] sm:inline-flex">ESC</kbd>
        </div>
        <div ref={listRef} role="listbox" aria-label="Command results" className="max-h-[60vh] overflow-y-auto p-2">
          {filteredItems.length === 0 ? <div className="px-4 py-10 text-center text-sm text-[var(--av-text-secondary)]">{searching ? `Searching your business for “${query}”…` : searchScopeBlocked ? 'Record search is temporarily disabled for multi-business accounts while the database search is being scoped to the selected subsidiary.' : `No results found for “${query}”`}</div> : Object.entries(grouped).map(([category, categoryItems]) => (
            <div key={category}>
              <div className="px-3 pb-1 pt-3 text-xs font-semibold uppercase tracking-wider text-[var(--av-text-secondary)]">{category}</div>
              {categoryItems.map((item) => { globalIndex++; const index = globalIndex; return (
                <Button key={item.id} type="button" variant="ghost" disabled={item.disabled} role="option" aria-selected={index === selectedIndex} onClick={() => executeCommand(item)} onMouseEnter={() => setSelectedIndex(index)} className={cn('h-auto w-full justify-start gap-3 rounded-lg px-3 py-2.5 text-left', index === selectedIndex && 'bg-[var(--av-primary-soft)]')}>
                  {item.icon && <span className="shrink-0">{item.icon}</span>}
                  <span className="min-w-0 flex-1"><span className="block truncate font-medium">{item.label}</span>{item.description && <span className="block truncate text-sm font-normal text-[var(--av-text-secondary)]">{item.description}</span>}</span>
                  {item.shortcut && <kbd className="hidden shrink-0 rounded bg-[var(--av-surface-muted)] px-2 py-1 text-xs text-[var(--av-text-secondary)] sm:inline-flex">{formatShortcut(item.shortcut)}</kbd>}
                </Button>
              )})}
            </div>
          ))}
        </div>
        <div className="flex items-center justify-between border-t border-[var(--av-border)] px-4 py-2 text-xs text-[var(--av-text-secondary)]"><span>↑↓ Navigate · ↵ Select · ESC Close</span><span className="hidden sm:inline">Avenize Command Palette</span></div>
      </DialogContent>
    </Dialog>
  )
}

export function useCommandPalette(items: CommandItem[]) {
  const [isOpen, setIsOpen] = useState(false)
  const openPalette = useCallback(() => setIsOpen(true), [])
  const closePalette = useCallback(() => setIsOpen(false), [])
  useKeyboardShortcuts([{ key: 'k', mod: true, description: 'Open command palette', action: () => setIsOpen((prev) => !prev) }, { key: '/', description: 'Open command palette', action: () => setIsOpen((prev) => !prev), preventDefault: false }])
  return { isOpen, openPalette, closePalette, CommandPaletteComponent: () => <CommandPalette isOpen={isOpen} onClose={closePalette} items={items} /> }
}

export function useGlobalCommands(): CommandItem[] {
  const navigate = useNavigate(); const { signOut } = useAuth()
  return useMemo(() => [
    { id: 'nav-dashboard', label: 'Go to Dashboard', category: 'Navigation', shortcut: { key: 'd', meta: true }, action: () => navigate('/app/dashboard') },
    { id: 'nav-crm', label: 'Go to CRM', category: 'Navigation', action: () => navigate('/app/crm') },
    { id: 'nav-hr', label: 'Go to Human Resources', category: 'Navigation', action: () => navigate('/app/hr') },
    { id: 'nav-finance', label: 'Go to Finance', category: 'Navigation', action: () => navigate('/app/finance') },
    { id: 'nav-projects', label: 'Go to Projects', category: 'Navigation', action: () => navigate('/app/projects') },
    { id: 'nav-chat', label: 'Open Chat', category: 'Navigation', shortcut: { key: 'j', meta: true }, action: () => navigate('/app/chat') },
    { id: 'nav-calendar', label: 'Open Calendar', category: 'Navigation', action: () => navigate('/app/calendar') },
    { id: 'nav-profile', label: 'View Profile', category: 'Account', action: () => navigate('/app/profile') },
    { id: 'nav-settings', label: 'Open Settings', category: 'Account', shortcut: { key: ',', meta: true }, action: () => navigate('/app/settings') },
    { id: 'action-signout', label: 'Sign Out', category: 'Account', action: () => signOut() },
  ], [navigate, signOut])
}
