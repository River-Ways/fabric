import { useState, useEffect, useCallback, useRef } from 'react'
import { Search, Clock, FileText, User, DollarSign, Briefcase, Folder, Tag, Bookmark, X, Star, TrendingUp, Calendar, ChevronRight, CornerDownLeft, Sparkles } from 'lucide-react'
import { useNavigate } from 'react-router-dom'
import { search, saveSearch, getSavedSearches, getSearchSuggestions, highlightMatch, type SearchResult, type SavedSearch, type SearchSuggestion } from '../lib/auditLogger'

const ENTITY_COLORS: Record<string, string> = {
  contacts: 'bg-[var(--av-primary-soft)] text-[var(--av-primary)]', tasks: 'bg-[var(--av-success-soft)] text-[var(--av-success)]', staff: 'bg-purple-100 text-purple-600',
  invoices: 'bg-[var(--av-warning-soft)] text-[var(--av-warning)]', quotes: 'bg-teal-100 text-teal-600', projects: 'bg-pink-100 text-pink-600',
  documents: 'bg-[var(--av-primary)]/10 text-[var(--av-primary)]', payments: 'bg-emerald-100 text-emerald-600', inventory: 'bg-orange-100 text-orange-600',
}
const ENTITY_ICONS: Record<string, any> = { contacts: User, tasks: FileText, staff: Briefcase, invoices: DollarSign, quotes: FileText, projects: Folder, documents: Folder, payments: DollarSign, inventory: Tag }
const RECENT_SEARCHES_KEY = 'avenize:recent-searches:v1'

function getSessionStorage(): Storage | null {
  try { return typeof window !== 'undefined' ? window.sessionStorage : null } catch { return null }
}
function readRecentSearches(): string[] {
  try {
    const raw = getSessionStorage()?.getItem(RECENT_SEARCHES_KEY)
    const parsed = raw ? JSON.parse(raw) : []
    return Array.isArray(parsed) ? parsed.filter((item): item is string => typeof item === 'string').slice(0, 10) : []
  } catch { return [] }
}
function writeRecentSearches(searches: string[]) {
  try { getSessionStorage()?.setItem(RECENT_SEARCHES_KEY, JSON.stringify(searches.slice(0, 10))) } catch { /* optional UX state */ }
}

export default function SearchPage() {
  const navigate = useNavigate()
  const inputRef = useRef<HTMLInputElement>(null)
  const [query, setQuery] = useState('')
  const [results, setResults] = useState<SearchResult[]>([])
  const [suggestions, setSuggestions] = useState<SearchSuggestion[]>([])
  const [loading, setLoading] = useState(false)
  const [savedSearches, setSavedSearches] = useState<SavedSearch[]>([])
  const [recentSearches, setRecentSearches] = useState<string[]>([])
  const [entityFilter, setEntityFilter] = useState<string[]>([])
  const [showSaveModal, setShowSaveModal] = useState(false)
  const [saveName, setSaveName] = useState('')
  const [selectedIndex, setSelectedIndex] = useState(-1)
  const [showSuggestions, setShowSuggestions] = useState(false)

  useEffect(() => { getSavedSearches().then(setSavedSearches); setRecentSearches(readRecentSearches()) }, [])

  useEffect(() => {
    const timer = setTimeout(async () => {
      if (query.length < 2 || results.length) { setSuggestions([]); setShowSuggestions(false); return }
      const sugg = await getSearchSuggestions(query)
      setSuggestions(sugg); setShowSuggestions(sugg.length > 0)
    }, 150)
    return () => clearTimeout(timer)
  }, [query, results.length])

  const handleSearch = useCallback(async (searchQuery: string) => {
    if (!searchQuery.trim()) return
    setLoading(true); setShowSuggestions(false); setSelectedIndex(-1)
    try {
      const searchResults = await search(searchQuery, entityFilter.length ? entityFilter : undefined)
      setResults(searchResults)
      const recent = [searchQuery, ...recentSearches.filter(s => s !== searchQuery)].slice(0, 10)
      setRecentSearches(recent); writeRecentSearches(recent)
    } catch { /* do not disclose backend/search details in browser logs */ }
    finally { setLoading(false) }
  }, [entityFilter, recentSearches])

  useEffect(() => {
    const timer = setTimeout(() => query.trim() ? handleSearch(query) : setResults([]), 300)
    return () => clearTimeout(timer)
  }, [query, handleSearch])

  const navigateToResult = (result: SearchResult) => {
    const routes: Record<string, string> = {
      contacts: `/app/crm?contact=${result.entityId}`, tasks: `/app/tasks?id=${result.entityId}`, staff: `/app/people?staff=${result.entityId}`,
      invoices: `/app/finance?id=${result.entityId}`, projects: `/app/projects?id=${result.entityId}`, documents: `/app/documents?id=${result.entityId}`,
    }
    navigate(routes[result.entityType] || '/app')
  }

  const handleKeyDown = (e: React.KeyboardEvent) => {
    const total = suggestions.length + results.length
    if (e.key === 'ArrowDown') { e.preventDefault(); setSelectedIndex(p => Math.min(p + 1, total - 1)) }
    else if (e.key === 'ArrowUp') { e.preventDefault(); setSelectedIndex(p => Math.max(p - 1, -1)) }
    else if (e.key === 'Escape') { setShowSuggestions(false); setSelectedIndex(-1) }
    else if (e.key === 'Enter') {
      e.preventDefault()
      if (selectedIndex >= 0 && selectedIndex < suggestions.length) { const text = suggestions[selectedIndex].text; setQuery(text); handleSearch(text) }
      else if (selectedIndex >= suggestions.length && results.length) navigateToResult(results[selectedIndex - suggestions.length])
      else if (query.trim()) handleSearch(query)
    }
  }

  async function handleSaveSearch() {
    if (!saveName.trim() || !query.trim()) return
    const savedId = await saveSearch(saveName, 'mixed', { query, entityFilter })
    if (savedId) { setSavedSearches(await getSavedSearches()); setShowSaveModal(false); setSaveName('') }
  }
  function loadSavedSearch(saved: SavedSearch) { if (saved.filters.query) { setQuery(saved.filters.query); if (saved.filters.entityFilter) setEntityFilter(saved.filters.entityFilter) } }
  const entityTypes = [...new Set(results.map(r => r.entityType))]

  return <div className="max-w-4xl mx-auto pb-20">
    <div className="sticky top-0 bg-white z-10 pb-4 mb-6">
      <div className="relative">
        <Search size={20} className="absolute left-4 top-1/2 -translate-y-1/2 text-black" />
        <input ref={inputRef} type="text" placeholder="Search everything..." value={query} onChange={e => setQuery(e.target.value)} onKeyDown={handleKeyDown} onFocus={() => suggestions.length > 0 && setShowSuggestions(true)} onBlur={() => setTimeout(() => setShowSuggestions(false), 200)} className="w-full pl-12 pr-12 py-4 rounded-2xl border border-black/10 text-lg focus:outline-none focus:border-[var(--av-primary)]" autoFocus />
        {query && <button onClick={() => setQuery('')} className="absolute right-4 top-1/2 -translate-y-1/2 p-1 rounded-full hover:bg-black/10"><X size={20} /></button>}
        <div className="absolute right-4 top-1/2 -translate-y-1/2 hidden sm:flex items-center gap-2 text-xs text-black"><kbd className="px-1.5 py-0.5 bg-black/10 rounded border border-black/10">↑↓</kbd><span>navigate</span><kbd className="px-1.5 py-0.5 bg-black/10 rounded border border-black/10 ml-2">↵</kbd><span>select</span></div>
      </div>
      {showSuggestions && suggestions.length > 0 && <div className="absolute left-0 right-0 mt-2 bg-white rounded-xl shadow-xl overflow-hidden"><div className="p-2"><div className="text-xs text-black px-2 py-1 flex items-center gap-1"><Sparkles size={10} />Suggestions</div>{suggestions.map((s, i) => { const Icon = ENTITY_ICONS[s.entityType || 'contacts'] || FileText; return <button key={i} onClick={() => { setQuery(s.text); handleSearch(s.text) }} className={`w-full flex items-center gap-3 px-3 py-2 rounded-lg text-left ${selectedIndex === i ? 'bg-[var(--av-primary)]/10' : 'hover:bg-black/10'}`}><Icon size={16} /><span className="flex-1 truncate">{s.text}</span><CornerDownLeft size={14} /></button> })}</div></div>}
      {results.length > 0 && <div className="flex flex-wrap gap-2 mt-3"><span className="text-sm py-1">Filter:</span>{entityTypes.map(type => { const active = entityFilter.includes(type); const Icon = ENTITY_ICONS[type] || FileText; return <button key={type} onClick={() => setEntityFilter(active ? entityFilter.filter(t => t !== type) : [...entityFilter, type])} className={`flex items-center gap-1.5 px-3 py-1 rounded-full text-sm ${active ? 'bg-[var(--av-primary)] text-white' : 'bg-black/10'}`}><Icon size={12} />{type}</button> })}</div>}
    </div>

    {loading ? <div className="text-center py-20"><div className="w-12 h-12 mx-auto rounded-full border-4 border-black/10 border-t-[var(--av-primary)] animate-spin mb-4" /><p>Searching...</p></div> : results.length > 0 ? <div className="space-y-3"><div className="flex items-center justify-between"><span className="text-sm">{results.length} results{entityFilter.length > 0 && ` in ${entityFilter.join(', ')}`}</span><button onClick={() => setShowSaveModal(true)} className="flex items-center gap-1.5 px-3 py-1.5 rounded-lg bg-black/10 text-sm"><Bookmark size={14} />Save Search</button></div>{results.map((result, idx) => { const Icon = ENTITY_ICONS[result.entityType] || FileText; const highlighted = highlightMatch(result.title, query); return <button key={result.id} onClick={() => navigateToResult(result)} onMouseEnter={() => setSelectedIndex(suggestions.length + idx)} className={`w-full p-4 rounded-xl border text-left transition ${selectedIndex === suggestions.length + idx ? 'border-[var(--av-primary)] bg-[var(--av-primary)]/5 shadow-md' : 'border-black/[0.06] hover:border-[var(--av-primary)]'}`}><div className="flex items-start gap-3"><div className={`w-10 h-10 rounded-lg ${ENTITY_COLORS[result.entityType] || 'bg-black/5'} flex items-center justify-center shrink-0`}><Icon size={18} /></div><div className="flex-1 min-w-0"><div className="flex items-center gap-2 mb-1"><span className="text-xs px-2 py-0.5 rounded bg-black/10 uppercase">{result.entityType}</span>{result.rank > 0.8 && <span className="flex items-center gap-1 text-xs"><Star size={10} />Relevant</span>}</div><div className="font-medium">{highlighted ? <>{highlighted.before}<mark>{highlighted.match}</mark>{highlighted.after}</> : result.title}</div><div className="text-sm line-clamp-2 mt-1">{result.content?.slice(0, 150)}...</div></div><ChevronRight size={16} className="shrink-0 mt-3" /></div></button> })}</div> : query.trim() ? <div className="text-center py-20"><Search size={48} className="mx-auto text-black/50 mb-4" /><h3 className="text-lg font-medium mb-2">No results found</h3><p>Try different keywords or check your filters</p></div> : <div className="space-y-8">{savedSearches.length > 0 && <div><h3 className="text-sm font-medium mb-3 flex items-center gap-2"><Bookmark size={14} />Saved Searches</h3><div className="space-y-2">{savedSearches.map(saved => <button key={saved.id} onClick={() => loadSavedSearch(saved)} className="w-full p-3 rounded-xl bg-black/[0.02] hover:bg-black/[0.05] text-left flex items-center justify-between"><div><div className="font-medium">{saved.name}</div><div className="text-xs">Used {saved.use_count} times</div></div><Tag size={14} /></button>)}</div></div>}{recentSearches.length > 0 && <div><h3 className="text-sm font-medium mb-3 flex items-center gap-2"><Clock size={14} />Recent Searches</h3><div className="flex flex-wrap gap-2">{recentSearches.map((term, i) => <button key={i} onClick={() => setQuery(term)} className="px-3 py-1.5 rounded-full bg-black/[0.02] hover:bg-black/[0.05] text-sm">{term}</button>)}</div></div>}<div><h3 className="text-sm font-medium mb-3">Quick Access</h3><div className="grid grid-cols-2 md:grid-cols-4 gap-3">{[{icon:User,label:'Contacts',route:'/app/crm'},{icon:FileText,label:'Tasks',route:'/app/tasks'},{icon:DollarSign,label:'Invoices',route:'/app/finance'},{icon:Folder,label:'Projects',route:'/app/projects'},{icon:Briefcase,label:'Staff',route:'/app/people'},{icon:Tag,label:'Inventory',route:'/app/inventory'},{icon:Calendar,label:'Calendar',route:'/app/calendar'},{icon:TrendingUp,label:'Reports',route:'/app/reports'}].map(({icon:Icon,label,route}) => <button key={label} onClick={() => navigate(route)} className="p-4 rounded-xl bg-black/[0.02] flex flex-col items-center gap-2"><Icon size={24} /><span className="text-sm font-medium">{label}</span></button>)}</div></div></div>}

    {showSaveModal && <div className="fixed inset-0 z-50 bg-black/50 flex items-center justify-center p-4"><div className="bg-white rounded-2xl shadow-2xl w-full max-w-sm p-6"><h2 className="text-lg font-bold mb-4">Save Search</h2><input type="text" placeholder="Search name..." value={saveName} onChange={e => setSaveName(e.target.value)} className="w-full px-4 py-3 rounded-xl border border-black/10 mb-4" autoFocus /><div className="flex gap-3"><button onClick={() => setShowSaveModal(false)} className="flex-1 px-4 py-3 rounded-xl border border-black/10 font-medium">Cancel</button><button onClick={handleSaveSearch} className="flex-1 px-4 py-3 rounded-xl bg-[var(--av-primary)] text-white font-medium">Save</button></div></div></div>}
  </div>
}
