import { useEffect, useMemo, useState } from 'react'
import { Network, Users, Briefcase, Wallet, Target, ArrowRight, Loader2, ShieldCheck, HelpCircle } from 'lucide-react'
import { useAuth } from '../lib/AuthContext'
import { fetchGraphOverview, type GraphOverview } from '../lib/businessOS'
import { ClaimNote } from '../components/Evidence'

const LENSES = [
  { key: 'people', label: 'People', icon: Users, entityTypes: ['staff', 'person', 'people'] },
  { key: 'customers', label: 'Customers', icon: Users, entityTypes: ['customer', 'contact', 'lead'] },
  { key: 'work', label: 'Work', icon: Briefcase, entityTypes: ['task', 'project', 'work', 'activity'] },
  { key: 'money', label: 'Money', icon: Wallet, entityTypes: ['invoice', 'payment', 'transaction', 'expense', 'money'] },
  { key: 'decisions', label: 'Decisions', icon: Target, entityTypes: ['decision', 'objective', 'recommendation'] },
] as const

export default function BusinessMap() {
  const { staff } = useAuth()
  const [graph, setGraph] = useState<GraphOverview | null>(null)
  const [loading, setLoading] = useState(true)
  const [unavailable, setUnavailable] = useState(false)

  useEffect(() => {
    if (!staff?.business_id) return
    let active = true
    setLoading(true)
    fetchGraphOverview(staff.business_id)
      .then(value => {
        if (!active) return
        setGraph(value)
        setUnavailable(!value)
      })
      .catch(() => {
        if (active) setUnavailable(true)
      })
      .finally(() => {
        if (active) setLoading(false)
      })
    return () => { active = false }
  }, [staff?.business_id])

  const nodeCount = useMemo(
    () => (graph?.nodes_by_type ?? []).reduce((sum, row) => sum + Number(row.node_count || 0), 0),
    [graph]
  )

  return (
    <div className="p-4 md:p-6 max-w-7xl mx-auto">
      <div className="mb-6 flex flex-col gap-3 md:flex-row md:items-end md:justify-between">
        <div>
          <div className="flex items-center gap-2 text-[var(--av-primary)]">
            <Network size={20} />
            <span className="text-xs font-semibold uppercase tracking-[0.12em]">Business intelligence</span>
          </div>
          <h1 className="mt-1 text-2xl md:text-3xl font-bold text-[var(--av-text)]">See how the business is connected.</h1>
          <p className="mt-2 max-w-2xl text-sm text-[var(--av-text-secondary)]">
            Avenize maps relationships already present in your business data. The map explains the business; your operational records remain the authority.
          </p>
        </div>
        <div className="flex items-center gap-2 text-xs text-[var(--av-text-muted)]">
          <ShieldCheck size={15} />
          Tenant-scoped evidence
        </div>
      </div>

      {loading && (
        <div className="av-card p-10 flex justify-center"><Loader2 className="animate-spin text-[var(--av-primary)]" /></div>
      )}

      {!loading && unavailable && (
        <ClaimNote tone="warn">Relationship intelligence is temporarily unavailable. Your business records are still available.</ClaimNote>
      )}

      {!loading && !unavailable && graph && (
        <>
          <div className="grid grid-cols-2 lg:grid-cols-4 gap-3 mb-6">
            <div className="av-card p-4"><p className="text-xs text-[var(--av-text-muted)]">Connected records</p><p className="mt-1 text-2xl font-semibold text-[var(--av-text)]">{nodeCount.toLocaleString()}</p></div>
            <div className="av-card p-4"><p className="text-xs text-[var(--av-text-muted)]">Relationships</p><p className="mt-1 text-2xl font-semibold text-[var(--av-text)]">{Number(graph.total_edges || 0).toLocaleString()}</p></div>
            <div className="av-card p-4"><p className="text-xs text-[var(--av-text-muted)]">Evidence state</p><p className="mt-1 text-lg font-semibold text-[var(--av-text)]">{graph.authorized ? 'Verified scope' : 'Unavailable'}</p></div>
            <div className="av-card p-4"><p className="text-xs text-[var(--av-text-muted)]">Map principle</p><p className="mt-1 text-lg font-semibold text-[var(--av-text)]">Explain, don't invent</p></div>
          </div>

          <div className="av-card p-5 md:p-7 mb-6">
            <div className="flex items-center justify-between gap-3 mb-6">
              <div>
                <h2 className="text-lg font-semibold text-[var(--av-text)]">Business connection map</h2>
                <p className="text-xs text-[var(--av-text-muted)] mt-1">Person → Customer → Work → Money → Decision → Outcome</p>
              </div>
              <HelpCircle size={17} className="text-[var(--av-text-muted)]" aria-label="The map is derived from existing relationship evidence." />
            </div>

            <div className="flex flex-col md:flex-row md:items-center gap-2 md:gap-0">
              {LENSES.map((lens, index) => {
                const Icon = lens.icon
                const row = (graph.nodes_by_type ?? []).find(n => {
                  const type = n.entity_type.toLowerCase()
                  return lens.entityTypes.some(candidate => type === candidate || type.includes(candidate))
                })
                return (
                  <div key={lens.key} className="flex items-center flex-1">
                    <div tabIndex={0} className="w-full rounded-2xl border border-[var(--av-border)] bg-[var(--av-surface)] p-4 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)]">
                      <Icon size={18} className="text-[var(--av-primary)]" />
                      <p className="mt-2 font-semibold text-sm text-[var(--av-text)]">{lens.label}</p>
                      <p className="mt-1 text-xs text-[var(--av-text-muted)]">{row ? Number(row.node_count).toLocaleString() + ' mapped' : 'No mapped evidence yet'}</p>
                    </div>
                    {index < LENSES.length - 1 && <ArrowRight className="hidden md:block mx-2 shrink-0 text-[var(--av-text-muted)]" size={17} aria-hidden="true" />}
                  </div>
                )
              })}
            </div>
          </div>

          <div className="grid grid-cols-1 lg:grid-cols-2 gap-4">
            <div className="av-card p-5">
              <h2 className="font-semibold text-[var(--av-text)] mb-3">Where the connections are</h2>
              <div className="space-y-2">
                {(graph.nodes_by_type ?? []).slice(0, 8).map(row => (
                  <div key={row.entity_type} className="flex items-center justify-between rounded-xl bg-[var(--av-surface-2)] px-3 py-2 text-sm">
                    <span className="text-[var(--av-text)]">{row.entity_type}</span>
                    <span className="text-xs text-[var(--av-text-muted)]">{Number(row.node_count).toLocaleString()}</span>
                  </div>
                ))}
              </div>
            </div>
            <div className="av-card p-5">
              <h2 className="font-semibold text-[var(--av-text)] mb-3">Strongest connections</h2>
              <div className="space-y-2">
                {(graph.edges_by_relationship ?? []).slice(0, 8).map(row => (
                  <div key={row.relationship} className="flex items-center justify-between rounded-xl bg-[var(--av-surface-2)] px-3 py-2 text-sm">
                    <span className="text-[var(--av-text)]">{row.relationship}</span>
                    <span className="text-xs text-[var(--av-text-muted)]">{Number(row.edge_count).toLocaleString()}</span>
                  </div>
                ))}
              </div>
            </div>
          </div>

          {graph.note && <p className="mt-4 text-xs text-[var(--av-text-muted)]">{graph.note}</p>}
        </>
      )}
    </div>
  )
}
