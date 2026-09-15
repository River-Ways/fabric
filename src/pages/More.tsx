import { Link, useSearchParams } from 'react-router-dom'
import { useMemo, useState } from 'react'
import { Search, ArrowRight, Lock, Sparkles, Command, Crown, Plus, LayoutGrid } from 'lucide-react'
import { useSubscription } from '../lib/useSubscription'
import CustomerSuccess from './CustomerSuccess'
import CapacityPlanning from './CapacityPlanning'

import { SECTIONS } from './moreCatalog'

export default function More() {
  const { plan, hasFeature } = useSubscription()
  const [params] = useSearchParams()
  const surface = params.get('surface')
  const [query, setQuery] = useState('')
  if (surface === 'customer-success') return <CustomerSuccess />
  if (surface === 'capacity-planning') return <CapacityPlanning />

  const groups = useMemo(() => {
    const titleMap: Record<string, string> = {
      Communication: 'Connect',
      'Sell & Market': 'Customers & revenue',
      'Money & Finance': 'Money',
      'People & HR': 'People',
      Operations: 'Operate',
      'Tools & Productivity': 'Work',
      'Intelligence & Reports': 'Understand',
      'Controls & Admin': 'Control',
    }
    const normalized = query.trim().toLowerCase()
    return SECTIONS.map(section => ({
      title: titleMap[section.title] || section.title,
      items: section.items.filter(item => !normalized || `${item.label} ${item.desc}`.toLowerCase().includes(normalized)),
    })).filter(section => section.items.length)
  }, [query])

  return <div className="av-discovery av-global-redesign">
    <section className="av-discovery-hero">
      <div>
        <p className="av-home-kicker">Workspace</p>
        <h1 className="av-home-title">What do you need to do?</h1>
        <p className="av-home-subtitle">Find a capability by outcome, then go straight to the work.</p>
      </div>
      <div className="av-discovery-search"><Search size={18}/><input value={query} onChange={e => setQuery(e.target.value)} placeholder="Search customers, work, money, people…" aria-label="Search workspace capabilities"/><kbd><Command size={11}/>K</kbd></div>
    </section>

    <section className="av-discovery-actions">
      <Link to="/app/capture" className="av-discovery-action dark"><Sparkles size={18}/><span><strong>Capture something</strong><small>Turn a note, voice or event into business work.</small></span><ArrowRight size={16}/></Link>
      <Link to="/app/tasks" className="av-discovery-action"><Plus size={18}/><span><strong>Start work</strong><small>See what is due and move the next item.</small></span><ArrowRight size={16}/></Link>
      <Link to="/app/ask" className="av-discovery-action"><Sparkles size={18}/><span><strong>Ask Sarah</strong><small>Describe what you need in your own words.</small></span><ArrowRight size={16}/></Link>
    </section>

    <div className="av-discovery-layout">
      <main className="av-discovery-groups">
        {groups.map(section => <section key={section.title} className="av-discovery-group"><div className="av-discovery-group-head"><h2>{section.title}</h2><span>{section.items.length}</span></div><div className="av-discovery-list">{section.items.map(item => { const Icon = item.icon; const locked = Boolean(item.feature && !hasFeature(item.feature as any)); return locked ? <div key={item.to} className="av-discovery-item locked"><span className="av-discovery-icon"><Icon size={17}/></span><span className="grow"><strong>{item.label}</strong><small>{item.desc}</small></span><Lock size={15}/></div> : <Link key={item.to} to={item.to} className="av-discovery-item"><span className="av-discovery-icon"><Icon size={17}/></span><span className="grow"><strong>{item.label}</strong><small>{item.desc}</small></span><ArrowRight size={15}/></Link>})}</div></section>)}
        {!groups.length && <div className="av-discovery-empty"><LayoutGrid size={22}/><h2>No matching capability</h2><p>Try a business outcome such as “sales”, “people”, “money” or “work”.</p></div>}
      </main>
      <aside className="av-discovery-aside"><p className="av-home-kicker">Your plan</p><h2 className="mt-2 text-xl font-semibold capitalize">{plan}</h2><p className="mt-2 text-sm text-[var(--av-ink-3)]">Capabilities stay organized by what you are trying to accomplish. Advanced tools unlock as your workspace grows.</p><Link to="/upgrade" className="av-home-secondary mt-5 w-full">View plan <ArrowRight size={15} className="ml-2"/></Link><div className="mt-8 pt-5 border-t border-[var(--av-line)]"><p className="av-home-kicker">Shortcut</p><p className="mt-2 text-sm">Press <kbd className="rounded bg-black/5 px-1.5 py-0.5 text-xs">⌘K</kbd> or <kbd className="rounded bg-black/5 px-1.5 py-0.5 text-xs">Ctrl K</kbd> to search and act without navigating.</p></div></aside>
    </div>
  </div>
}
