import { useEffect, useMemo, useState } from 'react'
import { ArrowUpRight, CheckCircle2, Layers3, Loader2 } from 'lucide-react'
import { fetchBusinessOSCapabilities, type BusinessOSCapability } from '../lib/businessOSCapabilities'

const DOMAIN_LABELS: Record<string, string> = {
  finance: 'Finance', people: 'People', sales: 'Sales', operations: 'Operations', procurement: 'Procurement',
  inventory: 'Inventory & Assets', marketing: 'Marketing', contracts: 'Contracts', knowledge: 'Knowledge',
  governance: 'Governance', strategy: 'Strategy', intelligence: 'Intelligence', automation: 'Automation',
  ai: 'AI Execution', communications: 'Communications', platform: 'Platform',
}

export default function BusinessOSCoverage() {
  const [items, setItems] = useState<BusinessOSCapability[]>([])
  const [loading, setLoading] = useState(true)
  const [failed, setFailed] = useState(false)

  useEffect(() => {
    let active = true
    fetchBusinessOSCapabilities()
      .then(data => { if (active) setItems(data) })
      .catch(() => { if (active) setFailed(true) })
      .finally(() => { if (active) setLoading(false) })
    return () => { active = false }
  }, [])

  const grouped = useMemo(() => items.reduce<Record<string, BusinessOSCapability[]>>((acc, item) => {
    ;(acc[item.domain_key] ??= []).push(item)
    return acc
  }, {}), [items])

  if (loading) return <div className="mt-6 rounded-2xl border border-[var(--av-border)] bg-[var(--av-surface)] p-5"><Loader2 className="h-5 w-5 animate-spin" aria-label="Loading Business OS coverage" /></div>
  if (failed || !items.length) return null

  return (
    <section aria-label="Global Business OS coverage" className="mt-6 rounded-2xl border border-[var(--av-border)] bg-[var(--av-surface)] p-5 sm:p-6">
      <div className="flex items-start justify-between gap-4 mb-5">
        <div>
          <div className="flex items-center gap-2 text-sm font-semibold"><Layers3 className="h-4 w-4" /> Business OS</div>
          <h2 className="mt-1 text-lg font-semibold">One operating system across the business</h2>
          <p className="mt-1 text-sm text-[var(--av-text-muted)]">Every operating domain is connected to a canonical journey, dependencies and business outcome.</p>
        </div>
        <div className="shrink-0 rounded-full px-3 py-1 text-xs font-semibold bg-[var(--av-success-soft)] text-[var(--av-success)]">
          {items.length} required components
        </div>
      </div>
      <div className="grid gap-3 sm:grid-cols-2 lg:grid-cols-3">
        {Object.entries(grouped).map(([domain, components]) => (
          <div key={domain} className="rounded-xl border border-[var(--av-border)] p-4">
            <div className="text-xs font-semibold uppercase tracking-wide text-[var(--av-text-muted)]">{DOMAIN_LABELS[domain] ?? domain}</div>
            <div className="mt-3 space-y-2">
              {components.map(item => (
                <a key={item.id} href={item.canonical_route ?? '#'} className="group flex items-center gap-2 rounded-lg p-2 -mx-2 hover:bg-[var(--av-surface-muted)]">
                  <CheckCircle2 className="h-4 w-4 shrink-0 text-[var(--av-success)]" />
                  <span className="text-sm flex-1">{item.name}</span>
                  {item.canonical_route && <ArrowUpRight className="h-3.5 w-3.5 opacity-0 group-hover:opacity-100" />}
                </a>
              ))}
            </div>
          </div>
        ))}
      </div>
    </section>
  )
}
