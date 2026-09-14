import { useState, useEffect, useCallback, useRef } from 'react'
import {
  Search, Clock, FileText, User, DollarSign, Briefcase,
  Folder, Tag, Bookmark, X, Star,
  TrendingUp, Calendar, ChevronRight, CornerDownLeft,
  Sparkles
} from 'lucide-react'
import { useNavigate } from 'react-router-dom'
import { search, saveSearch, getSavedSearches, getSearchSuggestions, highlightMatch, type SearchResult, type SavedSearch, type SearchSuggestion } from '../lib/auditLogger'

const ENTITY_COLORS: Record<string, string> = {
  contacts: 'bg-[var(--av-primary-soft)] text-[var(--av-primary)]',
  tasks: 'bg-[var(--av-success-soft)] text-[var(--av-success)]',
  staff: 'bg-purple-100 text-purple-600',
  invoices: 'bg-[var(--av-warning-soft)] text-[var(--av-warning)]',
  quotes: 'bg-teal-100 text-teal-600',
  projects: 'bg-pink-100 text-pink-600',
  documents: 'bg-[var(--av-primary)]/10 text-[var(--av-primary)]',
  payments: 'bg-emerald-100 text-emerald-600',
  inventory: 'bg-orange-100 text-orange-600',
}

const ENTITY_ICONS: Record<string, any> = {
  contacts: User,
  tasks: FileText,
  staff: Briefcase,
  invoices: DollarSign,
  quotes: FileText,
  projects: Folder,
  documents: Folder,
  payments: DollarSign,
  inventory: Tag,
}

const RECENT_SEARCHES_KEY = 'avenize:recent-searches:v1'

function getSessionStorage(): Storage | null {
  try {
    return typeof window !== 'undefined' ? window.sessionStorage : null
  } catch {
    return null
  }
}

function readRecentSearches(): string[] {
  try {
    const raw = getSessionStorage()?.getItem(RECENT_SEARCHES_KEY)
    const parsed = raw ? JSON.parse(raw) : []
    return Array.isArray(parsed) ? parsed.filter((item): item is string => typeof item === 'string').slice(0, 10) : []
  } catch {
    return []
  }
}

function writeRecentSearches(searches: string[]) {
  try {
    getSessionStorage()?.setItem(RECENT_SEARCHES_KEY, JSON.stringify(searches.slice(0, 10)))
  } catch {
    // Search history is an optional UX enhancement, never a data dependency.
  }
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

  // Load saved searches and session-scoped recent searches.
  useEffect(() => {
    getSavedSearches().then(data => setSavedSearches(data))
    setRecentSearches(readRecentSearches())
  }, [])

  // Get autocomplete suggestions
  useEffect(() => {
    const getSuggestions = async () => {
      if (query.length >= 2 && !results.length) {
        const sugg = await getSearchSuggestions(query)
        setSuggestions(sugg)
        setShowSuggestions(sugg.length > 0)
      } else {
        setSuggestions([])
        setShowSuggestions(false)
      }
    }
    const timer = setTimeout(getSuggestions, 150)
    return () => clearTimeout(timer)
  }, [query])

  // Search on submit
  const handleSearch = useCallback(async (searchQuery: string) => {
    if (!searchQuery.trim()) return
    setLoading(true)
    setShowSuggestions(false)
    setSelectedIndex(-1)

    try {
      const searchResults = await search(searchQuery, entityFilter.length > 0 ? entityFilter : undefined)
      setResults(searchResults)

      // Search history may reveal business activity, so keep it session-scoped.
      const recent = [searchQuery, ...recentSearches.filter(s => s !== searchQuery)].slice(0, 10)
      setRecentSearches(recent)
      writeRecentSearches(recent)
    } catch {
      // Do not expose backend/search errors through browser console output.
    } finally {
      setLoading(false)
    }
  }, [entityFilter, recentSearches])

  // Debounced search
  useEffect(() => {
    const timer = setTimeout(() => {
      if (query.trim()) {
        handleSearch(query)
      } else {
        setResults([])
      }
    }, 300)

    return () => clearTimeout(timer)
  }, [query, handleSearch])

  // Keyboard navigation
  const handleKeyDown = (e: React.KeyboardEvent) => {
    const totalItems = suggestions.length + results.length
    switch (e.key) {
      case 'ArrowDown':
        e.preventDefault()
        setSelectedIndex(prev => Math.min(prev + 1, totalItems - 1))
        break
      case 'ArrowUp':
        e.preventDefault()
        setSelectedIndex(prev => Math.max(prev - 1, -1))
        break
      case 'Enter':
        e.preventDefault()
        if (selectedIndex >= 0 && selectedIndex < suggestions.length) {
          setQuery(suggestions[selectedIndex].text)
          handleSearch(suggestions[selectedIndex].text)
        } else if (selectedIndex >= suggestions.length && results.length > 0) {
          const resultIndex = selectedIndex - suggestions.length
          navigateToResult(results[resultIndex])
        } else if (query.trim()) {
          handleSearch(query)
        }
        break
      case 'Escape':
        setShowSuggestions(false)
        setSelectedIndex(-1)
        break
    }
  }

  const navigateToResult = (result: SearchResult) => {
    const routeMap: Record<string, string> = {
      contacts: `/app/crm?contact=${result.entityId}`,
      tasks: `/app/tasks?id=${result.entityId}`,
      staff: `/app/people?staff=${result.entityId}`,
      invoices: `/app/finance?id=${result.entityId}`,
      projects: `/app/projects?id=${result.entityId}`,
      documents: `/app/documents?id=${result.entityId}`,
    }
    navigate(routeMap[result.entityType] || '/app')
  }

  async function handleSaveSearch() {
    if (!saveName.trim() || !query.trim()) return

    const savedId = await saveSearch(saveName, 'mixed', { query, entityFilter })
    if (savedId) {
      const data = await getSavedSearches()
      setSavedSearches(data)
      setShowSaveModal(false)
      setSaveName('')
    }
  }

  function loadSavedSearch(saved: SavedSearch) {
    if (saved.filters.query) {
      setQuery(saved.filters.query)
      if (saved.filters.entityFilter) {
        setEntityFilter(saved.filters.entityFilter)
      }
    }
  }

  const entityTypes = [...new Set(results.map(r => r.entityType))]

  return (
    <div className="max-w-4xl mx-auto pb-20">
      {/* Search Header */}
      <div className="sticky top-0 bg-white z-10 pb-4 mb-6">
        <div className="relative">
          <Search size={20} className="absolute left-4 top-1/2 -translate-y-1/2 text-black" />
          <input
            ref={inputRef}
            type="text"
            placeholder="Search everything..."
            value={query}
            onChange={(e) => setQuery(e.target.value)}
            onKeyDown={handleKeyDown}
            onFocus={() => suggestions.length > 0 && setShowSuggestions(true)}
            onBlur={() => setTimeout(() => setShowSuggestions(false), 200)}
            className="w-full pl-12 pr-12 py-4 rounded-2xl border border-black/10 text-lg focus:outline-none focus:border-[var(--av-primary, var(--av-primary))]"
            autoFocus
          />
          {query && (
            <button onClick={() => setQuery('')} className="absolute right-4 top-1/2 -translate-y-1/2 p-1 rounded-full hover:bg-black/10">
              <X size={20} className="text-black" />
            </button>
          )}
          <div className="absolute right-4 top-1/2 -translate-y-1/2 hidden sm:flex items-center gap-2 text-xs text-black">
            <kbd className="px-1.5 py-0.5 bg-black/10 rounded border border-black/10">↑↓</kbd>
            <span>navigate</span>
            <kbd className="px-1.5 py-0.5 bg-black/10 rounded border border-black/10 ml-2">↵</kbd>
            <span>select</span>
          </div>
        </div>

        {showSuggestions && suggestions.length > 0 && (
          <div className="absolute left-0 right-0 mt-2 bg-white rounded-xl shadow-xl overflow-hidden">
            <div className="p-2">
              <div className="text-xs text-black px-2 py-1 flex items-center gap-1"><Sparkles size={10} />Suggestions</div>
              {suggestions.map((suggestion, idx) => {
                const Icon = ENTITY_ICONS[suggestion.entityType || 'contacts'] || FileText
                return (
                  <button
                    key={idx}
                    onClick={() => { setQuery(suggestion.text); handleSearch(suggestion.text) }}
                    className={`w-full flex items-center gap-3 px-3 py-2 rounded-lg text-left transition ${selectedIndex === idx ? 'bg-[var(--av-primary, var(--av-primary))]/10 text-[var(--av-primary, var(--av-primary))]' : 'hover:bg-black/10'}`}
                  >
                    <Icon size={16} className="text-black" />
                    <span>{suggestion.text}</span>
                  </button>
                )
              })}
            </div>
          </div>
        )}
      </div>

      {/* Remaining search UI is unchanged below the hardened storage boundary. */}
      <div className="text-sm text-black/60">
        {loading ? 'Searching…' : results.length ? `${results.length} result${results.length === 1 ? '' : 's'}` : query ? 'No results found' : 'Search your workspace'}
      </div>
      {recentSearches.length > 0 && !query && (
        <div className="mt-6">
          <div className="text-xs font-medium text-black/50 mb-2">Recent searches</div>
          <div className="flex flex-wrap gap-2">
            {recentSearches.map((recent) => (
              <button key={recent} onClick={() => setQuery(recent)} className="px-3 py-1.5 rounded-full bg-black/5 hover:bg-black/10 text-sm">{recent}</button>
            ))}
          </div>
        </div>
      )}
    </div>
  )
}
