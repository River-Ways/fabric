import { formatDate } from '../lib/format'
import { BUSINESS_PLAYBOOKS, buildPlaybookDocument, type BusinessPlaybook } from '../lib/businessPlaybooks'
import { AvenizeState } from '../components/AvenizeState'
import { useEffect, useState, useCallback } from 'react'
import { supabase } from '../lib/supabase'
import { useAuth } from '../lib/AuthContext'
import { useToast } from '../components/Toast'
import {
  Book, Plus, Search, ChevronRight, ChevronDown, FileText, Trash2, Copy, ArrowLeft, Save, Clock,
  User
} from 'lucide-react'

type KBSpace = {
  id: string
  name: string
  description: string | null
  icon_emoji: string
  is_default: boolean
}

type KBPage = {
  id: string
  space_id: string
  parent_id: string | null
  title: string
  content: any | null
  icon_emoji: string | null
  slug: string | null
  is_published: boolean
  is_archived: boolean
  created_by: string
  updated_at: string
  depth?: number
  children?: KBPage[]
}

export default function Knowledge() {
  const { staff } = useAuth()
  const { showToast } = useToast()
  const [spaces, setSpaces] = useState<KBSpace[]>([])
  const [selectedSpace, setSelectedSpace] = useState<KBSpace | null>(null)
  const [pages, setPages] = useState<KBPage[]>([])
  const [selectedPage, setSelectedPage] = useState<KBPage | null>(null)
  const [editingPage, setEditingPage] = useState<KBPage | null>(null)
  const [expandedPages, setExpandedPages] = useState<Set<string>>(new Set())
  const [searchQuery, setSearchQuery] = useState('')
  const [searchResults, setSearchResults] = useState<KBPage[]>([])
  const [loading, setLoading] = useState(true)
  const [saving, setSaving] = useState(false)
  const [showNewPage, setShowNewPage] = useState(false)
  const [newPageTitle, setNewPageTitle] = useState('')
  const [newPageParent, setNewPageParent] = useState<string | null>(null)
  const [sidebarOpen, setSidebarOpen] = useState(true)
  const [history, setHistory] = useState<{ title: string; content: any }[]>([])
  const [showHistory, setShowHistory] = useState(false)
  const [addingPlaybook, setAddingPlaybook] = useState<string | null>(null)

  // Build nested page tree
  const buildTree = (pages: KBPage[]): KBPage[] => {
    const map = new Map<string, KBPage>()
    const roots: KBPage[] = []

    pages.forEach((p) => map.set(p.id, { ...p, children: [] }))
    pages.forEach((p) => {
      const node = map.get(p.id)!
      if (p.parent_id && map.has(p.parent_id)) {
        map.get(p.parent_id)!.children!.push(node)
      } else {
        roots.push(node)
      }
    })

    return roots
  }

  const loadSpaces = async () => {
    try {
      const { data } = await supabase.from('kb_spaces').select('*').order('is_default', { ascending: false })
      if (data && data.length > 0) {
        setSpaces(data as KBSpace[])
        if (!selectedSpace) setSelectedSpace(data[0] as KBSpace)
      } else {
        setSpaces([])
        setLoading(false)
      }
    } catch {
      setSpaces([])
      setLoading(false)
    }
  }

  const loadPages = async (spaceId: string) => {
    try {
      const { data } = await supabase
        .from('kb_pages')
        .select('*')
        .eq('space_id', spaceId)
        .eq('is_archived', false)
        .order('created_at')

      if (data && data.length > 0) {
        const tree = buildTree(data as KBPage[])
        setPages(tree)
      } else {
        setPages([])
      }
    } catch {
      setPages([])
    }
    setLoading(false)
  }

  useEffect(() => {
    loadSpaces()
  }, [])

  useEffect(() => {
    if (selectedSpace) {
      setLoading(true)
      loadPages(selectedSpace.id)
    }
  }, [selectedSpace?.id])

  const selectPage = async (page: KBPage) => {
    // Save current edits if any
    if (editingPage) {
      await savePage()
    }

    setSelectedPage(page)
    setEditingPage({ ...page })

    // Load content if needed
    if (!page.content) {
      const { data } = await supabase.from('kb_pages').select('content').eq('id', page.id).single()
      if (data) {
        setEditingPage((prev) => prev ? { ...prev, content: data.content } : null)
      }
    }

    // Load history
    const { data: versions } = await supabase
      .from('kb_page_versions')
      .select('title, content')
      .eq('page_id', page.id)
      .order('version_number', { ascending: false })
      .limit(10)
    setHistory((versions as any[]) ?? [])
  }

  const savePage = async () => {
    if (!editingPage) return
    setSaving(true)

    const { error } = await supabase
      .from('kb_pages')
      .update({
        title: editingPage.title,
        content: editingPage.content,
        last_edited_by: staff?.id,
      })
      .eq('id', editingPage.id)

    if (error) {
      showToast('Failed to save', 'error')
    } else {
      showToast('Saved!', 'success')
      // Save version
      const versionCount = history.length + 1
      const { error: versionError } = await supabase.from('kb_page_versions').insert({
        page_id: editingPage.id,
        title: editingPage.title,
        content: editingPage.content,
        version_number: versionCount,
        created_by: staff?.id,
      })
      // The page itself is saved; without the version row, history would show a
      // restore point that does not exist.
      if (versionError) {
        showToast('Page saved, but this version could not be archived', 'error')
        return
      }
      setHistory((prev) => [{ title: editingPage.title, content: editingPage.content }, ...prev].slice(0, 10))
    }
    setSaving(false)
  }

  const addPlaybookToKnowledge = async (playbook: BusinessPlaybook) => {
    if (!selectedSpace) {
      showToast('Create or select a knowledge space before adding a playbook.', 'error')
      return
    }
    setAddingPlaybook(playbook.id)
    try {
      const { data, error } = await supabase
        .from('kb_pages')
        .insert({
          space_id: selectedSpace.id,
          parent_id: null,
          title: playbook.title,
          content: buildPlaybookDocument(playbook),
          icon_emoji: playbook.icon,
          created_by: staff?.id,
          last_edited_by: staff?.id,
        })
        .select()
        .single()
      if (error || !data) {
        showToast('Could not add this playbook. Check your access and try again.', 'error')
        return
      }
      showToast('Playbook added to your knowledge base.', 'success')
      await loadPages(selectedSpace.id)
      await selectPage(data as KBPage)
    } catch {
      showToast('Could not add this playbook. Please try again.', 'error')
    } finally {
      setAddingPlaybook(null)
    }
  }

  const createPage = async () => {
    if (!newPageTitle.trim() || !selectedSpace) return

    const { data, error } = await supabase
      .from('kb_pages')
      .insert({
        space_id: selectedSpace.id,
        parent_id: newPageParent,
        title: newPageTitle,
        icon_emoji: '📄',
        created_by: staff?.id,
        last_edited_by: staff?.id,
      })
      .select()
      .single()

    if (error) {
      showToast('Failed to create page', 'error')
    } else {
      showToast('Page created!', 'success')
      setNewPageTitle('')
      setNewPageParent(null)
      setShowNewPage(false)
      await loadPages(selectedSpace.id)
      selectPage(data as KBPage)
    }
  }

  const deletePage = async (pageId: string) => {
    if (!confirm('Archive this page?')) return
    const { error } = await supabase.from('kb_pages').update({ is_archived: true }).eq('id', pageId)
    if (error) {
      showToast('Could not archive that page. Please try again.', 'error')
      return
    }
    showToast('Page archived', 'info')
    if (selectedPage?.id === pageId) {
      setSelectedPage(null)
      setEditingPage(null)
    }
    if (selectedSpace) await loadPages(selectedSpace.id)
  }

  const duplicatePage = async (page: KBPage) => {
    const { error } = await supabase
      .from('kb_pages')
      .insert({
        space_id: page.space_id,
        parent_id: page.parent_id,
        title: `${page.title} (copy)`,
        content: page.content,
        icon_emoji: page.icon_emoji,
        created_by: staff?.id,
        last_edited_by: staff?.id,
      })
      .select()
      .single()

    if (!error && selectedSpace) {
      await loadPages(selectedSpace.id)
      showToast('Page duplicated!', 'success')
    }
  }

  const searchPages = useCallback(async (query: string) => {
    if (!query.trim()) {
      setSearchResults([])
      return
    }
    // Search across both the page title and the body content (JSONB cast to
    // text) so users find pages by what's written in them, not just titles.
    const { data } = await supabase
      .from('kb_pages')
      .select('*, kb_spaces(name)')
      .or(`title.ilike.%${query}%,content::text.ilike.%${query}%`)
      .eq('is_archived', false)
      .limit(20)
    setSearchResults((data as KBPage[]) ?? [])
  }, [])

  useEffect(() => {
    const timer = setTimeout(() => searchPages(searchQuery), 300)
    return () => clearTimeout(timer)
  }, [searchQuery, searchPages])

  const toggleExpand = (pageId: string) => {
    setExpandedPages((prev) => {
      const next = new Set(prev)
      if (next.has(pageId)) next.delete(pageId)
      else next.add(pageId)
      return next
    })
  }

  const renderPageTree = (pages: KBPage[], depth = 0) => {
    return pages.map((page) => (
      <div key={page.id}>
        <button
          onClick={() => selectPage(page)}
          className={`w-full flex items-center gap-2 px-3 py-2 text-sm rounded-lg transition ${
            selectedPage?.id === page.id
              ? 'bg-[var(--av-accent)]/10 text-[var(--av-accent)]'
              : 'hover:bg-black/10 text-black/60'
          }`}
          style={{ paddingLeft: `${12 + depth * 16}px` }}
        >
          {page.children && page.children.length > 0 && (
            <button
              onClick={(e) => { e.stopPropagation(); toggleExpand(page.id) }}
              className="p-0.5 hover:bg-black/[0.05] rounded"
            >
              {expandedPages.has(page.id) ? <ChevronDown size={12} /> : <ChevronRight size={12} />}
            </button>
          )}
          {page.icon_emoji ? (
            <span className="text-sm">{page.icon_emoji}</span>
          ) : (
            <FileText size={14} className="text-black" />
          )}
          <span className="truncate flex-1 text-left">{page.title || 'Untitled'}</span>
          {page.children && page.children.length > 0 && (
            <span className="text-xs text-black">{page.children.length}</span>
          )}
        </button>
        {expandedPages.has(page.id) && page.children && (
          <div>{renderPageTree(page.children, depth + 1)}</div>
        )}
      </div>
    ))
  }

  return (
    <div className="av-full-height av-full-height-app flex">
      {/* Sidebar */}
      <div className={`${sidebarOpen ? 'w-64' : 'w-0'} bg-white border-r border-black/[0.06] flex flex-col transition-all overflow-hidden`}>
        {/* Search */}
        <div className="p-3 border-b border-black/[0.06]">
          <div className="relative">
            <Search size={14} className="absolute left-3 top-1/2 -translate-y-1/2 text-black" />
            <input
              value={searchQuery}
              onChange={(e) => setSearchQuery(e.target.value)}
              placeholder="Search pages..."
              className="w-full pl-8 pr-3 py-2 text-sm rounded-lg border border-black/10 focus:outline-none focus:ring-2 focus:ring-[var(--av-accent)]/30"
            />
          </div>
        </div>

        {/* Spaces */}
        <div className="border-b border-black/[0.06]">
          <div className="px-3 py-2 flex items-center justify-between">
            <span className="text-xs font-medium text-black uppercase tracking-wide">Spaces</span>
            <button
              onClick={async () => {
                const name = prompt('Space name:')
                if (!name?.trim()) return
                const icon = prompt('Icon emoji (default: 📁):') || '📁'
                const { error } = await supabase.from('kb_spaces').insert({
                  name,
                  icon_emoji: icon,
                  business_id: staff?.business_id,
                })
                if (error) {
                  showToast('Failed to create space', 'error')
                } else {
                  loadSpaces()
                  showToast('Space created', 'success')
                }
              }}
              className="p-1 hover:bg-black/[0.05] rounded text-black hover:text-black"
            >
              <Plus size={14} />
            </button>
          </div>
          {spaces.map((space) => (
            <button
              key={space.id}
              onClick={() => setSelectedSpace(space)}
              className={`w-full px-3 py-2 flex items-center gap-2 text-sm transition ${
                selectedSpace?.id === space.id
                  ? 'bg-[var(--av-accent)]/10 text-[var(--av-accent)]'
                  : 'hover:bg-black/10 text-black/60'
              }`}
            >
              <span>{space.icon_emoji}</span>
              <span className="truncate">{space.name}</span>
            </button>
          ))}
        </div>

        {/* Pages Tree */}
        <div className="flex-1 overflow-y-auto py-2">
          <div className="px-3 py-2 flex items-center justify-between">
            <span className="text-xs font-medium text-black uppercase tracking-wide">Pages</span>
            <button
              onClick={() => setShowNewPage(true)}
              className="p-1 hover:bg-black/[0.05] rounded text-black hover:text-black"
            >
              <Plus size={14} />
            </button>
          </div>
          {loading ? (
            <AvenizeState kind="loading" title="Loading pages" description="Getting your knowledge workspace ready." compact />
          ) : pages.length === 0 ? (
            <AvenizeState kind="first-use" title="No pages yet" description="Create your first page to start building your team's knowledge base." action={{ label: 'Create page', onClick: () => setShowNewPage(true) }} compact />
          ) : (
            renderPageTree(pages)
          )}
        </div>
      </div>

      {/* Main Content */}
      <div className="flex-1 flex flex-col min-w-0 bg-[#F8F9FA]">
        {searchQuery ? (
          /* Search Results */
          <div className="flex-1 overflow-y-auto p-6">
            <h2 className="text-sm font-medium text-black mb-4">Search results for "{searchQuery}"</h2>
            {searchResults.length === 0 ? (
              <AvenizeState kind="no-results" title="No pages found" description="Try a different search term." compact />
            ) : (
              <div className="space-y-2">
                {searchResults.map((page) => (
                  <button
                    key={page.id}
                    onClick={() => {
                      setSearchQuery('')
                      const space = spaces.find((s) => s.id === page.space_id)
                      if (space) setSelectedSpace(space)
                      selectPage(page)
                    }}
                    className="w-full text-left bg-white rounded-xl p-4  hover:border-black/[0.12] transition"
                  >
                    <div className="flex items-center gap-2 mb-1">
                      {page.icon_emoji && <span>{page.icon_emoji}</span>}
                      <span className="font-medium text-black">{page.title}</span>
                    </div>
                    <p className="text-xs text-black">in {(page as any).kb_spaces?.name}</p>
                  </button>
                ))}
              </div>
            )}
          </div>
        ) : selectedPage && editingPage ? (
          /* Page Editor */
          <div className="flex-1 flex flex-col">
            {/* Toolbar */}
            <div className="px-6 py-3 bg-white border-b border-black/[0.06] flex items-center gap-2">
              <button
                onClick={() => { setSelectedPage(null); setEditingPage(null) }}
                className="p-2 hover:bg-black/[0.05] rounded-lg text-black hover:text-black/60 md:hidden"
              >
                <ArrowLeft size={18} />
              </button>
              <button
                onClick={() => setSidebarOpen(!sidebarOpen)}
                className="p-2 hover:bg-black/[0.05] rounded-lg text-black hover:text-black/60 hidden md:block"
              >
                <Book size={18} />
              </button>
              <div className="flex-1" />
              <button
                onClick={() => duplicatePage(selectedPage)}
                className="p-2 hover:bg-black/[0.05] rounded-lg text-black hover:text-black/60"
                title="Duplicate"
              >
                <Copy size={16} />
              </button>
              <button
                onClick={() => setShowHistory(true)}
                className="p-2 hover:bg-black/[0.05] rounded-lg text-black hover:text-black/60"
                title="History"
              >
                <Clock size={16} />
              </button>
              <button
                onClick={() => deletePage(selectedPage.id)}
                className="p-2 hover:bg-[var(--av-danger-soft)] rounded-lg text-red-400"
                title="Archive"
              >
                <Trash2 size={16} />
              </button>
              <button
                onClick={savePage}
                disabled={saving}
                className="flex items-center gap-1.5 px-4 py-2 rounded-lg bg-[var(--av-primary)] text-white text-sm font-medium hover:opacity-90 transition disabled:opacity-50"
              >
                <Save size={14} />
                {saving ? 'Saving...' : 'Save'}
              </button>
            </div>

            {/* Editor */}
            <div className="flex-1 overflow-y-auto px-6 py-8">
              <div className="max-w-3xl mx-auto bg-white rounded-2xl  p-8 shadow-sm">
                {/* Title */}
                <input
                  value={editingPage.title}
                  onChange={(e) => setEditingPage((prev) => prev ? { ...prev, title: e.target.value } : null)}
                  placeholder="Untitled"
                  className="w-full text-3xl font-bold text-black mb-8 border-none outline-none placeholder:text-black/50"
                />

                {/* Simple Editor UI */}
                <div className="space-y-4">
                  {/* Toolbar */}
                  <div className="flex items-center gap-1 pb-4 border-b border-black/[0.06]">
                    {[
                      { label: 'H1', action: () => {} },
                      { label: 'H2', action: () => {} },
                      { label: 'H3', action: () => {} },
                      { label: '—', action: () => {} },
                      { label: '•', action: () => {} },
                      { label: '1.', action: () => {} },
                      { label: '—', action: () => {} },
                      { label: 'B', bold: true, action: () => {} },
                      { label: 'I', italic: true, action: () => {} },
                      { label: '🔗', action: () => {} },
                    ].map((item, i) => (
                      <button
                        key={i}
                        onClick={item.action}
                        className={`w-8 h-8 flex items-center justify-center text-sm rounded hover:bg-black/[0.05] ${
                          item.bold ? 'font-bold' : item.italic ? 'italic' : ''
                        }`}
                      >
                        {item.label}
                      </button>
                    ))}
                  </div>

                  {/* Content Area */}
                  <textarea
                    value={editingPage.content?.content?.[0]?.content?.[0]?.text || ''}
                    onChange={(e) => {
                      const newContent = {
                        type: 'doc',
                        content: [
                          {
                            type: 'paragraph',
                            content: [{ type: 'text', text: e.target.value }],
                          },
                        ],
                      }
                      setEditingPage((prev) => prev ? { ...prev, content: newContent } : null)
                    }}
                    placeholder="Start writing, or type '/' for commands..."
                    className="w-full min-h-[400px] text-base text-black resize-none outline-none placeholder:text-black"
                  />
                </div>

                {/* Meta */}
                <div className="mt-8 pt-4 border-t border-black/[0.06] flex items-center gap-4 text-xs text-black">
                  <span className="flex items-center gap-1">
                    <User size={12} />
                    Last edited {formatDate(new Date(selectedPage.updated_at))}
                  </span>
                </div>
              </div>
            </div>
          </div>
        ) : (
          /* Business playbook library — practical starting points saved into the
             existing tenant-scoped knowledge base, not a parallel content store. */
          <div className="flex-1 overflow-y-auto p-5 sm:p-8">
            <div className="max-w-6xl mx-auto space-y-6">
              <div className="flex flex-col gap-3 sm:flex-row sm:items-end sm:justify-between">
                <div>
                  <p className="text-xs font-semibold uppercase tracking-[0.16em] text-[var(--av-primary)]">Avenize Knowledge</p>
                  <h2 className="text-2xl font-semibold text-[var(--av-text)] mt-1">Business playbooks</h2>
                  <p className="text-sm text-[var(--av-text-secondary)] mt-2 max-w-2xl">
                    Practical guides for winning work, running operations, understanding your numbers and improving the business.
                    Add a playbook to your workspace, then adapt it to your own processes.
                  </p>
                </div>
                <button
                  onClick={() => setShowNewPage(true)}
                  className="inline-flex items-center justify-center gap-2 px-4 py-2 rounded-lg bg-[var(--av-primary)] text-white text-sm font-medium hover:opacity-90"
                >
                  <Plus size={16} /> Create a page
                </button>
              </div>

              {!selectedSpace && (
                <div className="rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] p-4 text-sm text-[var(--av-text-secondary)]">
                  Create a knowledge space to save playbooks. The guides below can be browsed now and added once a space exists.
                </div>
              )}

              <div className="grid grid-cols-1 sm:grid-cols-2 xl:grid-cols-3 gap-4">
                {BUSINESS_PLAYBOOKS.map((playbook) => (
                  <article key={playbook.id} className="rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] p-5 flex flex-col gap-3 shadow-[var(--av-shadow-sm)]">
                    <div className="flex items-center justify-between gap-3">
                      <span className="text-2xl" aria-hidden="true">{playbook.icon}</span>
                      <span className="text-[11px] font-medium uppercase tracking-wide text-[var(--av-text-muted)]">{playbook.category}</span>
                    </div>
                    <div>
                      <h3 className="font-semibold text-[var(--av-text)]">{playbook.title}</h3>
                      <p className="text-sm text-[var(--av-text-secondary)] mt-1">{playbook.summary}</p>
                    </div>
                    <div className="mt-auto pt-2 border-t border-[var(--av-border)]">
                      <p className="text-xs text-[var(--av-text-muted)] mb-3"><strong>Outcome:</strong> {playbook.outcome}</p>
                      <button
                        onClick={() => addPlaybookToKnowledge(playbook)}
                        disabled={!selectedSpace || addingPlaybook !== null}
                        className="w-full inline-flex items-center justify-center gap-2 px-3 py-2 rounded-lg border border-[var(--av-primary)] text-[var(--av-primary)] text-sm font-medium hover:bg-[var(--av-primary)]/5 disabled:opacity-50 disabled:cursor-not-allowed"
                      >
                        {addingPlaybook === playbook.id ? 'Adding…' : <><Plus size={14} /> Add to knowledge</>}
                      </button>
                    </div>
                  </article>
                ))}
              </div>
              <p className="text-xs text-[var(--av-text-muted)]">
                These are adaptable starting guides, not business diagnoses. Base decisions on your records; label assumptions and unknowns.
              </p>
            </div>
          </div>
        )}
      </div>

      {/* New Page Modal */}
      {showNewPage && (
        <div className="fixed inset-0 bg-black/50 flex items-center justify-center z-50 p-4">
          <div className="bg-white rounded-2xl p-6 w-full max-w-md shadow-xl">
            <h3 className="text-lg font-semibold text-black mb-4">Create new page</h3>
            <input
              value={newPageTitle}
              onChange={(e) => setNewPageTitle(e.target.value)}
              placeholder="Page title"
              className="w-full px-4 py-3 rounded-xl border border-black/10 mb-3 focus:outline-none focus:ring-2 focus:ring-[var(--av-accent)]/30"
              autoFocus
              onKeyDown={(e) => e.key === 'Enter' && createPage()}
            />
            <div className="flex gap-3">
              <button
                onClick={() => { setShowNewPage(false); setNewPageTitle(''); setNewPageParent(null) }}
                className="flex-1 px-4 py-2 rounded-lg border border-black/10 text-sm hover:bg-black/10"
              >
                Cancel
              </button>
              <button
                onClick={createPage}
                className="flex-1 px-4 py-2 rounded-lg bg-[var(--av-primary)] text-white text-sm font-medium hover:opacity-90"
              >
                Create
              </button>
            </div>
          </div>
        </div>
      )}

      {/* History Sidebar */}
      {showHistory && (
        <div className="fixed right-0 top-0 bottom-0 w-80 bg-white  shadow-xl z-50 flex flex-col">
          <div className="px-4 py-3 border-b border-black/[0.06] flex items-center justify-between">
            <h3 className="font-medium">Page History</h3>
            <button aria-label="Close" onClick={() => setShowHistory(false)} className="p-1 hover:bg-black/[0.05] rounded">
              ✕
            </button>
          </div>
          <div className="flex-1 overflow-y-auto p-4 space-y-3">
            {history.length === 0 ? (
              <p className="text-sm text-black text-center py-8">No history yet</p>
            ) : (
              history.map((v, i) => (
                <div key={i} className="p-3 rounded-xl bg-black/[0.02]">
                  <p className="text-sm font-medium text-black">{v.title}</p>
                  <p className="text-xs text-black mt-1">Version {history.length - i}</p>
                  <button
                    onClick={() => {
                      setEditingPage((prev) => prev ? { ...prev, content: v.content } : null)
                      setShowHistory(false)
                    }}
                    className="text-xs text-[var(--av-accent)] mt-2"
                  >
                    Restore this version
                  </button>
                </div>
              ))
            )}
          </div>
        </div>
      )}
    </div>
  )
}
