import { useEffect, useRef, useState } from 'react'
import { BookOpen, Search, Save, Loader2, Trash2, ChevronDown, ChevronUp } from 'lucide-react'
import {
  deleteBusinessMemoryNote,
  indexBusinessMemoryNote,
  searchBusinessMemory,
  type BusinessMemoryItem,
} from '../lib/businessMemory'

/**
 * Sarah's explicit business-memory controls.
 * Only content deliberately submitted by the signed-in user is indexed.
 */
export function BusinessMemoryPanel({ businessId }: { businessId: string | null }) {
  const [expanded, setExpanded] = useState(false)
  const [title, setTitle] = useState('')
  const [content, setContent] = useState('')
  const [query, setQuery] = useState('')
  const [results, setResults] = useState<BusinessMemoryItem[]>([])
  const [searchMode, setSearchMode] = useState<'semantic' | 'text' | 'mixed' | null>(null)
  const [busy, setBusy] = useState<'save' | 'search' | string | null>(null)
  const [notice, setNotice] = useState('')
  const businessIdRef = useRef(businessId)
  businessIdRef.current = businessId

  useEffect(() => {
    setResults([])
    setTitle('')
    setContent('')
    setQuery('')
    setSearchMode(null)
    setNotice('')
    setBusy(null)
  }, [businessId])

  const saveNote = async () => {
    if (busy || !businessId || !title.trim() || content.trim().length < 20) return
    const requestedBusinessId = businessId
    setBusy('save')
    setNotice('')
    try {
      await indexBusinessMemoryNote({
        businessId,
        sourceId: crypto.randomUUID(),
        title: title.trim(),
        content: content.trim(),
      })
      if (businessIdRef.current !== requestedBusinessId) return
      setTitle('')
      setContent('')
      setNotice('Saved to your business memory. Sarah can now retrieve it when relevant.')
    } catch (error) {
      if (businessIdRef.current === requestedBusinessId) setNotice(error instanceof Error ? error.message : 'The note could not be saved.')
    } finally {
      if (businessIdRef.current === requestedBusinessId) setBusy(null)
    }
  }

  const runSearch = async () => {
    if (busy || !businessId || query.trim().length < 3) return
    const requestedBusinessId = businessId
    setBusy('search')
    setNotice('')
    try {
      const response = await searchBusinessMemory(query.trim(), businessId, 8)
      if (businessIdRef.current !== requestedBusinessId) return
      setResults(response.results)
      setSearchMode(response.search_mode ?? 'semantic')
      setNotice(response.results.length ? `${response.results.length} relevant memory item(s) found.` : 'No matching business memory found yet.')
    } catch (error) {
      if (businessIdRef.current === requestedBusinessId) setNotice(error instanceof Error ? error.message : 'Business memory search failed.')
    } finally {
      if (businessIdRef.current === requestedBusinessId) setBusy(null)
    }
  }

  const removeNote = async (sourceId: string) => {
    if (busy) return
    const requestedBusinessId = businessId
    setBusy(sourceId)
    setNotice('')
    try {
      if (!businessId) throw new Error('Select a business before deleting a memory note.')
      await deleteBusinessMemoryNote(sourceId, businessId)
      if (businessIdRef.current !== requestedBusinessId) return
      setResults((items) => items.filter((item) => item.source_id !== sourceId))
      setNotice('Your note was removed from business memory.')
    } catch (error) {
      if (businessIdRef.current === requestedBusinessId) setNotice(error instanceof Error ? error.message : 'The note could not be removed.')
    } finally {
      if (businessIdRef.current === requestedBusinessId) setBusy(null)
    }
  }

  return (
    <section className="mt-3 rounded-xl border border-[var(--av-border)] bg-[var(--av-surface-elevated)]">
      <button
        type="button"
        onClick={() => setExpanded((value) => !value)}
        className="w-full flex items-center justify-between gap-3 p-3 text-left"
        aria-expanded={expanded}
      >
        <span className="flex items-center gap-2 text-xs font-semibold text-[var(--av-text)]">
          <BookOpen size={15} className="text-[var(--av-primary)]" aria-hidden="true" />
          Business memory
          <span className="font-normal text-[var(--av-text-muted)]">· save knowledge Sarah can recall</span>
        </span>
        {expanded ? <ChevronUp size={15} aria-hidden="true" /> : <ChevronDown size={15} aria-hidden="true" />}
      </button>

      {expanded ? (
        <div className="border-t border-[var(--av-border)] p-3 space-y-3">
          <div className="space-y-2">
            <p className="text-[11px] font-semibold text-[var(--av-text)]">Save a business note</p>
            <input
              value={title}
              onChange={(event) => setTitle(event.target.value)}
              maxLength={180}
              placeholder="Note title"
              aria-label="Business memory note title"
              className="w-full rounded-lg border border-[var(--av-border)] bg-[var(--av-surface)] px-3 py-2 text-xs text-[var(--av-text)]"
            />
            <textarea
              value={content}
              onChange={(event) => setContent(event.target.value)}
              maxLength={12000}
              rows={3}
              placeholder="Add a decision, process, customer context, or business insight (20–12,000 characters)…"
              aria-label="Business memory note content"
              className="w-full resize-y rounded-lg border border-[var(--av-border)] bg-[var(--av-surface)] px-3 py-2 text-xs text-[var(--av-text)]"
            />
            <div className="flex items-center justify-between gap-2">
              <span className="text-[10px] text-[var(--av-text-muted)]">{content.length}/12,000 characters</span>
              <button
                type="button"
                onClick={saveNote}
                disabled={busy !== null || !businessId || !title.trim() || content.trim().length < 20}
                className="inline-flex items-center gap-1.5 rounded-lg px-3 py-2 text-xs font-medium text-white disabled:opacity-50"
                style={{ background: 'var(--av-gradient)' }}
              >
                {busy === 'save' ? <Loader2 size={12} className="animate-spin" /> : <Save size={12} />}
                Save note
              </button>
            </div>
          </div>

          <div className="border-t border-[var(--av-border)] pt-3 space-y-2">
            <p className="text-[11px] font-semibold text-[var(--av-text)]">Search business memory</p>
            <div className="flex gap-2">
              <input
                value={query}
                onChange={(event) => setQuery(event.target.value)}
                onKeyDown={(event) => { if (event.key === 'Enter') { event.preventDefault(); void runSearch() } }}
                maxLength={2000}
                placeholder="What did we decide about…?"
                aria-label="Search business memory"
                className="min-w-0 flex-1 rounded-lg border border-[var(--av-border)] bg-[var(--av-surface)] px-3 py-2 text-xs text-[var(--av-text)]"
              />
              <button
                type="button"
                onClick={() => void runSearch()}
                disabled={busy !== null || !businessId || query.trim().length < 3}
                className="inline-flex items-center gap-1 rounded-lg border border-[var(--av-border)] px-3 py-2 text-xs text-[var(--av-text)] disabled:opacity-50"
              >
                {busy === 'search' ? <Loader2 size={12} className="animate-spin" /> : <Search size={12} />}
                Search
              </button>
            </div>
            {results.map((item) => (
              <article key={item.chunk_id} className="rounded-lg border border-[var(--av-border)] p-3">
                <div className="flex items-start justify-between gap-2">
                  <div className="min-w-0">
                    <p className="text-xs font-medium text-[var(--av-text)]">{item.title || 'Business note'}</p>
                    <p className="mt-1 whitespace-pre-wrap text-[11px] text-[var(--av-text-muted)]">{item.content}</p>
                    <p className="mt-2 text-[10px] text-[var(--av-text-muted)]">
                      {Math.round(item.similarity * 100)}% {item.match_mode === 'text' || searchMode === 'text' ? 'text relevance' : 'semantic match'}
                    </p>
                  </div>
                  {item.source_type === 'manual_note' ? (
                    <button
                      type="button"
                      onClick={() => void removeNote(item.source_id)}
                      disabled={busy !== null}
                      aria-label={`Remove ${item.title || 'business note'}`}
                      title="Remove note"
                      className="shrink-0 rounded-md p-1.5 text-[var(--av-text-muted)] hover:text-[var(--av-danger)] disabled:opacity-50"
                    >
                      {busy === item.source_id ? <Loader2 size={13} className="animate-spin" /> : <Trash2 size={13} />}
                    </button>
                  ) : null}
                </div>
              </article>
            ))}
          </div>

          {!businessId ? <p role="status" className="text-[11px] text-[var(--av-text-muted)]">Select an active business to use business memory.</p> : null}
          {notice ? <p role="status" className="text-[11px] text-[var(--av-text-muted)]">{notice}</p> : null}
          <p className="text-[10px] text-[var(--av-text-muted)]">
            Only notes you explicitly submit are indexed in this first release. Do not enter passwords, payment credentials, payroll details, or sensitive personal information.
          </p>
        </div>
      ) : null}
    </section>
  )
}
