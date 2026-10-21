import { useEffect, useRef, useState } from 'react'
import { useSearchParams } from 'react-router-dom'
import {
  ShieldCheck, Activity, AlertTriangle, RefreshCw, Search, Radio, Users,
  Building2, Bot, CreditCard, ShieldAlert, Wrench, BarChart3, HeartPulse,
  Sliders,
} from 'lucide-react'
import { getRiverwaysAdminOverview, isRiverwaysAdmin, type RiverwaysAdminOverview } from '../lib/riverwaysAdmin'
import { globalSearch, type GlobalSearchResult } from '../lib/riverwaysActivity'
import {
  ActivityPanel, UsersPanel, OrgsPanel, AiPanel, BillingPanel,
  SecurityPanel, ErrorsPanel, HealingPanel, AnalyticsPanel,
} from '../components/riverways/ActivityPanels'
import RiverwaysAdminAccounts from './RiverwaysAdminAccounts'
import PaymentInvestigationPanel from '../components/riverways/PaymentInvestigationPanel'
import SystemGovernanceSection from '../components/riverways/SystemGovernanceSection'

type TabKey = 'activity' | 'accounts' | 'users' | 'orgs' | 'ai' | 'billing' | 'payments' | 'security' | 'errors' | 'healing' | 'analytics' | 'governance'
type Section = 'operations' | 'governance'

const TABS: Array<{ key: TabKey; label: string; icon: typeof Activity }> = [
  { key: 'activity', label: 'Live Activity', icon: Radio },
  { key: 'accounts', label: 'Accounts', icon: ShieldCheck },
  { key: 'users', label: 'Users', icon: Users },
  { key: 'orgs', label: 'Organizations', icon: Building2 },
  { key: 'ai', label: 'AI Activity', icon: Bot },
  { key: 'billing', label: 'Billing', icon: CreditCard },
  { key: 'payments', label: 'Payments', icon: CreditCard },
  { key: 'security', label: 'Security', icon: ShieldAlert },
  { key: 'errors', label: 'Errors', icon: AlertTriangle },
  { key: 'healing', label: 'Self-Healing', icon: Wrench },
  { key: 'analytics', label: 'Analytics', icon: BarChart3 },
  { key: 'governance', label: 'System Governance', icon: Sliders },
]

function GlobalSearchBox() {
  const [q, setQ] = useState('')
  const [res, setRes] = useState<GlobalSearchResult | null>(null)
  const [busy, setBusy] = useState(false)
  const [searchError, setSearchError] = useState('')
  const requestId = useRef(0)

  const run = async () => {
    const id = ++requestId.current
    const query = q.trim()
    if (!query) { setRes(null); setSearchError(''); setBusy(false); return }
    setBusy(true)
    setSearchError('')
    setRes(null)
    try {
      const result = await globalSearch(query)
      if (id === requestId.current) setRes(result)
    } catch {
      if (id === requestId.current) {
        setRes(null)
        setSearchError('Search is temporarily unavailable. Please try again.')
      }
    } finally {
      if (id === requestId.current) setBusy(false)
    }
  }

  const hasResults = res && (res.users.length + res.organizations.length + res.events.length + res.incidents.length + res.rpcs.length) > 0

  return (
    <div className="relative">
      <div className="flex gap-2">
        <div className="relative flex-1">
          <Search className="absolute left-3 top-1/2 -translate-y-1/2 text-slate-500" size={16} />
          <input aria-label="Search platform users, organizations, functions, incidents and events" value={q} onChange={e => setQ(e.target.value)} onKeyDown={e => e.key === 'Enter' && void run()}
            placeholder="Search users, organizations, RPCs, incidents, events…"
            className="w-full rounded-xl border border-white/10 bg-slate-900 py-2.5 pl-10 pr-4 text-sm text-slate-200 placeholder:text-slate-600" />
        </div>
        <button onClick={() => void run()} className="rounded-xl bg-white px-5 py-2.5 text-sm font-medium text-slate-950">
          {busy ? 'Searching…' : 'Search'}
        </button>
      </div>
      {searchError && <p role="alert" className="mt-2 text-sm text-amber-300">{searchError}</p>}
      {res && (
        <div className="absolute left-0 right-0 top-full z-20 mt-2 max-h-96 overflow-y-auto rounded-xl border border-white/10 bg-slate-900 p-4 shadow-2xl" role="status" aria-live="polite">
          {!hasResults && <p className="text-sm text-slate-500">No matches across users, organizations, RPCs, incidents or events.</p>}
          {res.users.length > 0 && (
            <div className="mb-3"><div className="mb-1 text-xs uppercase tracking-wider text-slate-500">Users</div>
              {res.users.map((u, i) => <div key={i} className="py-1 text-sm text-slate-300">{u.email}</div>)}</div>)}
          {res.organizations.length > 0 && (
            <div className="mb-3"><div className="mb-1 text-xs uppercase tracking-wider text-slate-500">Organizations</div>
              {res.organizations.map(o => <div key={o.id} className="py-1 text-sm text-slate-300">{o.name}{o.industry ? ` · ${o.industry}` : ''}</div>)}</div>)}
          {res.rpcs.length > 0 && (
            <div className="mb-3"><div className="mb-1 text-xs uppercase tracking-wider text-slate-500">RPCs / functions</div>
              {res.rpcs.map((r, i) => <div key={i} className="py-1 font-mono text-xs text-slate-300">{r.proname}</div>)}</div>)}
          {res.incidents.length > 0 && (
            <div className="mb-3"><div className="mb-1 text-xs uppercase tracking-wider text-slate-500">Incidents</div>
              {res.incidents.map((inc, i) => <div key={i} className="py-1 text-sm text-slate-300">{inc.title} · <span className="text-slate-500">{inc.status}</span></div>)}</div>)}
          {res.events.length > 0 && (
            <div><div className="mb-1 text-xs uppercase tracking-wider text-slate-500">Activity events</div>
              {res.events.map((e, i) => <div key={i} className="py-1 font-mono text-xs text-slate-300">{e.event_type}{e.feature ? ` · ${e.feature}` : ''}</div>)}</div>)}
        </div>
      )}
    </div>
  )
}

export default function RiverwaysAdmin() {
  const [params, setParams] = useSearchParams()
  const section = (params.get('section') as Section) || 'operations'
  const setSection = (s: Section) => setParams(prev => { prev.set('section', s); return prev }, { replace: true })
  const [authorized, setAuthorized] = useState<boolean | null>(null)
  const [overview, setOverview] = useState<RiverwaysAdminOverview | null>(null)
  const [error, setError] = useState('')
  const [loading, setLoading] = useState(true)
  const [tab, setTab] = useState<TabKey>('activity')
  const loadSequence = useRef(0)

  const load = async () => {
    const sequence = ++loadSequence.current
    setLoading(true)
    setError('')
    try {
      const ok = await isRiverwaysAdmin()
      if (sequence !== loadSequence.current) return
      setAuthorized(ok)
      if (!ok) {
        setOverview(null)
        return
      }
      const nextOverview = await getRiverwaysAdminOverview()
      if (sequence === loadSequence.current) setOverview(nextOverview)
    } catch (e) {
      if (sequence === loadSequence.current) {
        setError(e instanceof Error ? e.message : 'Unable to load Riverways Admin')
        setOverview(null)
      }
    } finally {
      if (sequence === loadSequence.current) setLoading(false)
    }
  }

  useEffect(() => {
    void load()
    return () => { loadSequence.current += 1 }
  }, [])

  if (loading) return <div className="min-h-screen grid place-items-center bg-slate-950 text-white">Loading Riverways Admin…</div>
  if (error) return <div className="min-h-screen grid place-items-center bg-slate-950 px-6"><div className="max-w-md rounded-2xl bg-white p-8 text-center"><AlertTriangle className="mx-auto mb-4 text-amber-600" size={40}/><h1 className="text-xl font-semibold">Command center unavailable</h1><p className="mt-2 text-sm text-slate-500">{error}</p><button onClick={() => void load()} className="mt-5 inline-flex items-center gap-2 rounded-lg bg-slate-950 px-4 py-2 text-sm font-medium text-white"><RefreshCw size={16}/> Retry</button></div></div>
if (authorized !== true) return <div className="min-h-screen grid place-items-center bg-slate-950 px-6"><div className="max-w-md rounded-2xl bg-white p-8 text-center"><ShieldCheck className="mx-auto mb-4 text-red-600" size={40}/><h1 className="text-xl font-semibold">Access denied</h1><p className="mt-2 text-sm text-slate-500">This console is restricted to authorized Riverways platform administrators.</p></div></div>

  const d = overview
  // Unknown is not healthy: never show a green health state before the overview resolves.
  // Reads the canonical RPC fields (integrations_ok/integrations_total/open_incidents).
  const healthState = !d || d.integrations_total === 0
    ? 'unknown'
    : d.integrations_ok === d.integrations_total && d.open_incidents === 0
      ? 'healthy'
      : 'degraded'
  const healthLabel = healthState === 'healthy'
    ? 'Platform healthy'
    : healthState === 'degraded'
      ? `Platform degraded · ${d!.integrations_ok}/${d!.integrations_total} integrations healthy${d!.open_incidents > 0 ? ` · ${d!.open_incidents} open incidents` : ''}`
      : 'Platform health unverified'

  return (
    <div className="min-h-screen bg-slate-950 text-white">
      <header className="border-b border-white/10 px-6 py-5">
        <div className="mx-auto flex max-w-7xl flex-wrap items-center justify-between gap-3">
          <div>
            <p className="text-xs uppercase tracking-[0.2em] text-slate-400">Riverways Platform</p>
            <h1 className="mt-1 text-2xl font-semibold">Admin Control Plane</h1>
          </div>
          <div className="flex items-center gap-3">
            {/* Section selector */}
            <div className="flex rounded-full border border-white/10 p-0.5 text-sm">
              {(['operations','governance'] as Section[]).map(s => (
                <button
                  key={s}
                  type="button"
                  aria-pressed={section === s}
                  onClick={() => { setSection(s); if (s === 'governance') setTab('governance'); if (s === 'operations') setTab('activity') }}
                  className={`px-3 py-1 rounded-full capitalize focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-sky-300 ${section === s ? 'bg-white text-slate-950 font-medium' : 'text-slate-400'}`}
                >
                  {s}
                </button>
              ))}
            </div>
            <div role="status" aria-live="polite" className={`flex items-center gap-2 rounded-full border px-3 py-1.5 text-sm ${healthState === 'healthy' ? 'border-emerald-400/20 bg-emerald-400/10 text-emerald-300' : healthState === 'degraded' ? 'border-amber-400/20 bg-amber-400/10 text-amber-300' : 'border-slate-400/20 bg-slate-400/10 text-slate-300'}`}>
              <HeartPulse size={15} />
              {healthLabel}
            </div>
          </div>
        </div>
        <div className="mx-auto mt-4 max-w-7xl"><GlobalSearchBox /></div>
      </header>

      {section === 'operations' && (
        <nav className="border-b border-white/10 px-6">
          <div className="mx-auto flex max-w-7xl gap-1 overflow-x-auto py-2">
            {TABS.map(({ key, label, icon: Icon }) => (
              <button key={key} type="button" aria-pressed={tab === key} onClick={() => setTab(key)}
                className={`flex shrink-0 items-center gap-2 rounded-lg px-3.5 py-2 text-sm focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-sky-300 ${tab === key ? 'bg-white text-slate-950 font-medium' : 'text-slate-400 hover:bg-white/5 hover:text-slate-200'}`}>
                <Icon size={15} /> {label}
              </button>
            ))}
          </div>
        </nav>
      )}

      <main className={`mx-auto ${section === 'governance' ? 'max-w-none px-6 py-8' : 'max-w-7xl px-6 py-8'}`}>
        {section === 'governance' && <SystemGovernanceSection />}
        {section === 'operations' && (
          <div>
            {tab === 'activity' && <ActivityPanel />}
            {tab === 'accounts' && <RiverwaysAdminAccounts />}
            {tab === 'users' && <UsersPanel />}
            {tab === 'orgs' && <OrgsPanel />}
            {tab === 'ai' && <AiPanel />}
            {tab === 'billing' && <BillingPanel />}
            {tab === 'payments' && <PaymentInvestigationPanel />}
            {tab === 'security' && <SecurityPanel />}
            {tab === 'errors' && <ErrorsPanel />}
            {tab === 'healing' && <HealingPanel />}
            {tab === 'analytics' && <AnalyticsPanel />}

            <section className="mt-10 rounded-2xl border border-white/10 bg-white/[0.03] p-6">
              <h2 className="text-lg font-medium">Privacy boundary</h2>
              <p className="mt-2 max-w-3xl text-sm leading-6 text-slate-400">
                This console shows <em className="text-slate-300">who did what, when, where, which feature, and whether the system is healthy</em>.
                Passwords, auth tokens, API keys, payment credentials, private secrets, and private conversation contents are never stored in the
                activity stream — the server strips credential-like keys before any event is recorded.
              </p>
            </section>
          </div>
        )}
      </main>
    </div>
  )
}
