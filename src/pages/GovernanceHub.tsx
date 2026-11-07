// Governance & Memory Hub — surfaces Layer 2 governance items:
// organizational memory + learning loop, authority graph, AI role
// architecture, progressive automation, convenience index, continuity.

import { formatDate } from '../lib/format'
import { useEffect, useState } from 'react'
import { supabase } from '../lib/supabase'
import { useAuth } from '../lib/AuthContext'
import { useDbState, DbStateBanner } from '../lib/useDbState'
import { businessSearch, fetchConnectedRelationships, fetchGraphOverview, type BusinessSearchHit, type GraphNeighbor, type GraphOverview } from '../lib/businessOS'
import {
  Shield, Brain, Repeat, Gauge, Database, BookOpen,
  Loader2, AlertTriangle, Network
} from 'lucide-react'

type Tab = 'memory' | 'graph' | 'authority' | 'ai' | 'automation' | 'convenience' | 'continuity'

const TABS: { key: Tab; label: string; icon: any }[] = [
  { key: 'memory', label: 'Memory & Learning', icon: BookOpen },
  { key: 'graph', label: 'Business Graph', icon: Network },
  { key: 'authority', label: 'Authority Graph', icon: Shield },
  { key: 'ai', label: 'AI Roles', icon: Brain },
  { key: 'automation', label: 'Automations', icon: Repeat },
  { key: 'convenience', label: 'Convenience Index', icon: Gauge },
  { key: 'continuity', label: 'Continuity', icon: Database },
]

export default function GovernanceHub() {
  const { staff } = useAuth()
  const dbState = useDbState()
  const [tab, setTab] = useState<Tab>('memory')
  return (
    <div className="p-6 max-w-5xl mx-auto">
      <DbStateBanner state={dbState} />
      <div className="mb-6">
        <h1 className="text-2xl font-bold text-[var(--av-text)] flex items-center gap-2">
          <Shield size={24} className="text-[var(--av-primary)]" /> Governance & Memory
        </h1>
        <p className="text-sm text-[var(--av-text-secondary)] mt-1">
          How Avenize remembers, delegates, automates and protects — within human-governed boundaries.
        </p>
      </div>

      <div className="flex flex-wrap gap-1 mb-5 bg-[var(--av-surface)] p-1 rounded-xl">
        {TABS.map(t => (
          <button key={t.key} onClick={() => setTab(t.key)}
            className={`flex items-center gap-1.5 px-3 py-2 rounded-lg text-sm font-medium transition ${tab === t.key ? 'bg-white text-[var(--av-primary)] shadow-[var(--av-elevation-1)]' : 'text-[var(--av-text-secondary)] hover:text-[var(--av-text)]'}`}>
            <t.icon size={16} /> {t.label}
          </button>
        ))}
      </div>

      {tab === 'memory' && <MemoryTab bid={staff?.business_id} />}
      {tab === 'graph' && <GraphTab bid={staff?.business_id} />}
      {tab === 'authority' && <AuthorityTab bid={staff?.business_id} staffId={staff?.id} />}
      {tab === 'ai' && <AITab bid={staff?.business_id} />}
      {tab === 'automation' && <AutomationTab bid={staff?.business_id} />}
      {tab === 'convenience' && <ConvenienceTab bid={staff?.business_id} />}
      {tab === 'continuity' && <ContinuityTab bid={staff?.business_id} />}
    </div>
  )
}

// ---------- Organizational Memory + Learning Loop ----------
function MemoryTab({ bid }: { bid?: string }) {
  const [decisions, setDecisions] = useState<any[]>([])
  const [loading, setLoading] = useState(true)
  const [loadError, setLoadError] = useState<string | null>(null)
  const [entityQuery, setEntityQuery] = useState('')
  const [entityHits, setEntityHits] = useState<BusinessSearchHit[]>([])
  const [selectedEntity, setSelectedEntity] = useState<BusinessSearchHit | null>(null)
  const [neighbors, setNeighbors] = useState<GraphNeighbor[]>([])
  const [searchBusy, setSearchBusy] = useState(false)
  const [traverseBusy, setTraverseBusy] = useState(false)
  const [graphActionError, setGraphActionError] = useState<string | null>(null)

  const searchGraphEntities = async () => {
    if (!entityQuery.trim() || searchBusy) return
    setSearchBusy(true)
    setGraphActionError(null)
    setSelectedEntity(null)
    setNeighbors([])
    try {
      const result = await businessSearch(entityQuery.trim(), ['staff', 'contact', 'lead', 'task'], 10)
      if (!result || !result.authorized) throw new Error('Business entity search is unavailable for this membership.')
      setEntityHits(result.results)
      if (!result.results.length) setGraphActionError('No matching people, contacts, leads or tasks were found.')
    } catch (error) {
      setEntityHits([])
      setGraphActionError(error instanceof Error ? error.message : 'Could not search business entities.')
    } finally {
      setSearchBusy(false)
    }
  }

  const inspectEntityRelationships = async (hit: BusinessSearchHit) => {
    if (!bid || traverseBusy) return
    setSelectedEntity(hit)
    setTraverseBusy(true)
    setGraphActionError(null)
    setNeighbors([])
    try {
      const graphType = hit.type === 'contact' ? 'customer' : hit.type
      const linked = await fetchConnectedRelationships(bid, graphType, hit.id, 3)
      setNeighbors(linked.filter((item) => item.depth > 0))
    } catch (error) {
      setGraphActionError(error instanceof Error ? error.message : 'Could not traverse this business relationship.')
    } finally {
      setTraverseBusy(false)
    }
  }

  useEffect(() => {
    if (!bid) return
    let active = true
    ;(async () => {
      try {
        const { data } = await supabase.from('decisions').select('*')
          .eq('business_id', bid).order('decided_at', { ascending: false }).limit(20)
        if (active) setDecisions(data || [])
      } catch (e) { if (active) setLoadError(e instanceof Error ? e.message : 'Could not load this section.') } finally { if (active) setLoading(false) }
    })()
    return () => { active = false }
  }, [bid])

  if (loading) return <Loading />
  if (loadError) return <LoadFailure message={loadError} />
  const reviewed = decisions.filter(d => d.status === 'reviewed')
  const pendingReview = decisions.filter(d => d.status === 'made' && d.review_date)

  return (
    <div className="space-y-5">
      <div className="rounded-xl bg-[var(--av-primary-soft)] p-4 text-sm text-[var(--av-primary)]">
        <b>Institutional Learning Loop:</b> Hypothesis → Decision → Action → Result → Comparison → Learning. Record what you expected, then what actually happened, so future decisions benefit.
      </div>
      {pendingReview.length > 0 && (
        <div className="rounded-xl border border-[var(--av-warning)]/30 bg-[var(--av-warning)]/5 p-4">
          <div className="font-medium text-[var(--av-warning)] flex items-center gap-2"><AlertTriangle size={16} /> {pendingReview.length} decision(s) due for review</div>
          {pendingReview.map(d => <div key={d.id} className="text-sm mt-1 text-[var(--av-text-secondary)]">{d.title} — review by {d.review_date}</div>)}
        </div>
      )}
      <div className="grid grid-cols-1 md:grid-cols-2 gap-3">
        {decisions.map(d => (
          <div key={d.id} className="rounded-xl bg-white p-4 shadow-[var(--av-elevation-1)]">
            <div className="flex items-center justify-between">
              <h3 className="font-medium text-[var(--av-text)]">{d.title}</h3>
              <ClaimTag type="DECISION" />
            </div>
            <p className="text-xs text-[var(--av-text-secondary)] mt-1">Hypothesis: {d.hypothesis}</p>
            {d.actual_outcome && <p className="text-xs text-[var(--av-success)] mt-1">Outcome: {d.actual_outcome}</p>}
            {d.what_learned && <p className="text-xs text-[var(--av-primary)] mt-1 italic">Learned: {d.what_learned}</p>}
            {d.learning_tags?.length > 0 && (
              <div className="flex flex-wrap gap-1 mt-2">
                {d.learning_tags.map((t: string) => <span key={t} className="text-[10px] px-2 py-0.5 rounded-full bg-[var(--av-surface-2)] text-[var(--av-text-secondary)]">{t}</span>)}
              </div>
            )}
            {!d.communicated && <p className="text-[11px] text-[var(--av-error)] mt-2">⚠ Not communicated to affected teams</p>}
          </div>
        ))}
      </div>
      {reviewed.length === 0 && decisions.length > 0 && <p className="text-sm text-[var(--av-text-tertiary)]">No decisions have been reviewed yet — close the loop by recording what actually happened.</p>}
    </div>
  )
}

// ---------- Business Context Graph ----------
export function GraphTab({ bid }: { bid?: string }) {
  const [graph, setGraph] = useState<GraphOverview | null>(null)
  const [loading, setLoading] = useState(true)
  const [loadError, setLoadError] = useState<string | null>(null)

  useEffect(() => {
    if (!bid) {
      setLoading(false)
      return
    }
    let active = true
    setLoading(true)
    fetchGraphOverview(bid)
      .then((data) => {
        if (active) setGraph(data)
      })
      .catch((error) => {
        if (active) setLoadError(error instanceof Error ? error.message : 'Could not load the business graph.')
      })
      .finally(() => {
        if (active) setLoading(false)
      })
    return () => { active = false }
  }, [bid])

  if (loading) return <Loading />
  if (loadError) return <LoadFailure message={loadError} />
  if (!graph) return <Empty text="The business graph is not available in this database environment yet." />
  if (!graph.authorized) return <LoadFailure message="You do not have access to this business graph." />

  const nodes = graph.nodes_by_type || []
  const edges = graph.edges_by_relationship || []
  const hubs = graph.hub_entities || []

  return (
    <div className="space-y-4">
      <div className="rounded-xl bg-[var(--av-surface)] p-4 text-sm text-[var(--av-text-secondary)]">
        <div className="flex items-center gap-2 font-semibold text-[var(--av-text)]">
          <Network size={17} className="text-[var(--av-primary)]" />
          One connected business
        </div>
        <p className="mt-1">
          Avenize connects customers, deals, invoices, payments, people and other business entities through tenant-scoped relationships. These are evidence-backed links, not a second copy of your business records.
        </p>
        {graph.note && <p className="mt-2 text-[var(--av-warning)]">{graph.note}</p>}
        {graph.error && <p role="alert" className="mt-2 text-[var(--av-danger)]">{graph.error}</p>}
      </div>

      <div className="grid grid-cols-1 sm:grid-cols-3 gap-3">
        <div className="rounded-xl border border-[var(--av-border)] bg-[var(--av-surface-elevated)] p-4">
          <p className="text-xs text-[var(--av-text-muted)]">Relationship edges</p>
          <p className="mt-1 text-2xl font-semibold text-[var(--av-text)]">{graph.total_edges ?? 0}</p>
        </div>
        <div className="rounded-xl border border-[var(--av-border)] bg-[var(--av-surface-elevated)] p-4">
          <p className="text-xs text-[var(--av-text-muted)]">Entity types</p>
          <p className="mt-1 text-2xl font-semibold text-[var(--av-text)]">{nodes.length}</p>
        </div>
        <div className="rounded-xl border border-[var(--av-border)] bg-[var(--av-surface-elevated)] p-4">
          <p className="text-xs text-[var(--av-text-muted)]">Relationship types</p>
          <p className="mt-1 text-2xl font-semibold text-[var(--av-text)]">{edges.length}</p>
        </div>
      </div>

      <section className="rounded-xl border border-[var(--av-border)] bg-[var(--av-surface-elevated)] p-4 space-y-3">
        <div>
          <h3 className="text-sm font-semibold text-[var(--av-text)]">Explore business relationships</h3>
          <p className="mt-1 text-xs text-[var(--av-text-muted)]">Find a person, contact, lead or task, then inspect connected records in either direction, up to three relationship steps away.</p>
        </div>
        <div className="flex gap-2">
          <input
            value={entityQuery}
            onChange={(event) => setEntityQuery(event.target.value)}
            onKeyDown={(event) => { if (event.key === 'Enter') { event.preventDefault(); void searchGraphEntities() } }}
            maxLength={160}
            placeholder="Search people, contacts, leads or tasks"
            aria-label="Search graph entities"
            className="min-w-0 flex-1 rounded-lg border border-[var(--av-border)] bg-[var(--av-surface)] px-3 py-2 text-xs text-[var(--av-text)]"
          />
          <button
            type="button"
            onClick={() => void searchGraphEntities()}
            disabled={searchBusy || entityQuery.trim().length < 2}
            className="rounded-lg border border-[var(--av-border)] px-3 py-2 text-xs font-medium text-[var(--av-text)] disabled:opacity-50"
          >
            {searchBusy ? 'Searching…' : 'Search'}
          </button>
        </div>
        {entityHits.length > 0 && (
          <div className="space-y-1">
            {entityHits.map((hit) => (
              <button
                key={`${hit.type}:${hit.id}`}
                type="button"
                onClick={() => void inspectEntityRelationships(hit)}
                className={`w-full rounded-lg px-3 py-2 text-left transition ${selectedEntity?.id === hit.id && selectedEntity?.type === hit.type ? 'bg-[var(--av-primary-soft)]' : 'bg-[var(--av-surface)] hover:bg-[var(--av-surface-2)]'}`}
              >
                <span className="block text-xs font-medium capitalize text-[var(--av-text)]">{hit.title}</span>
                <span className="block text-[10px] capitalize text-[var(--av-text-muted)]">{hit.type}{hit.subtitle ? ` · ${hit.subtitle}` : ''}</span>
              </button>
            ))}
          </div>
        )}
        {selectedEntity && (
          <div className="border-t border-[var(--av-border)] pt-3">
            <div className="flex items-center justify-between gap-2">
              <p className="text-xs font-semibold text-[var(--av-text)]">Connections for {selectedEntity.title}</p>
              <span className="text-[10px] text-[var(--av-text-muted)]">{neighbors.length} linked record(s)</span>
            </div>
            {traverseBusy ? <p className="mt-2 text-xs text-[var(--av-text-muted)]">Tracing relationships…</p> : neighbors.length ? (
              <div className="mt-2 space-y-2">
                {neighbors.map((neighbor, index) => (
                  <div key={`${neighbor.entity_type}:${neighbor.entity_id}:${neighbor.depth}:${index}`} className="rounded-lg bg-[var(--av-surface)] px-3 py-2">
                    <div className="flex items-center justify-between gap-2">
                      <span className="text-xs font-medium capitalize text-[var(--av-text)]">{neighbor.entity_type.replace(/_/g, ' ')}</span>
                      <span className="text-[10px] text-[var(--av-text-muted)]">Depth {neighbor.depth}</span>
                    </div>
                    <p className="mt-1 text-[10px] text-[var(--av-text-muted)]">
                      {neighbor.path.filter((_, index) => index % 2 === 1).map((part) => part.replace(/_/g, ' ')).join(' → ')}
                    </p>
                  </div>
                ))}
              </div>
            ) : !traverseBusy ? <p className="mt-2 text-xs text-[var(--av-text-muted)]">No downstream relationships are mapped from this record yet.</p> : null}
          </div>
        )}
        {graphActionError && <p role="status" className="text-xs text-[var(--av-text-muted)]">{graphActionError}</p>}
      </section>

      <div className="grid grid-cols-1 md:grid-cols-2 gap-3">
        <section className="rounded-xl border border-[var(--av-border)] bg-[var(--av-surface-elevated)] p-4">
          <h3 className="text-sm font-semibold text-[var(--av-text)]">Connected entity types</h3>
          {nodes.length ? (
            <div className="mt-3 space-y-2">
              {nodes.map((node) => (
                <div key={node.entity_type} className="flex items-center justify-between text-sm">
                  <span className="capitalize text-[var(--av-text-secondary)]">{node.entity_type.replace(/_/g, ' ')}</span>
                  <span className="font-semibold tabular-nums text-[var(--av-text)]">{node.node_count}</span>
                </div>
              ))}
            </div>
          ) : <p className="mt-2 text-xs text-[var(--av-text-muted)]">No connected entities have been mapped yet.</p>}
        </section>

        <section className="rounded-xl border border-[var(--av-border)] bg-[var(--av-surface-elevated)] p-4">
          <h3 className="text-sm font-semibold text-[var(--av-text)]">Relationship types</h3>
          {edges.length ? (
            <div className="mt-3 space-y-2">
              {edges.map((edge) => (
                <div key={edge.relationship} className="flex items-center justify-between text-sm">
                  <span className="capitalize text-[var(--av-text-secondary)]">{edge.relationship.replace(/_/g, ' ')}</span>
                  <span className="font-semibold tabular-nums text-[var(--av-text)]">{edge.edge_count}</span>
                </div>
              ))}
            </div>
          ) : <p className="mt-2 text-xs text-[var(--av-text-muted)]">Relationship types will appear as the graph is populated.</p>}
        </section>
      </div>

      <section className="rounded-xl border border-[var(--av-border)] bg-[var(--av-surface-elevated)] p-4">
        <h3 className="text-sm font-semibold text-[var(--av-text)]">Most connected entities</h3>
        {hubs.length ? (
          <div className="mt-3 grid grid-cols-1 sm:grid-cols-2 gap-2">
            {hubs.map((hub, index) => (
              <div key={`${hub.entity_type}:${hub.entity_id}`} className="rounded-lg bg-[var(--av-surface)] px-3 py-2">
                <p className="text-xs font-medium capitalize text-[var(--av-text)]">{hub.entity_type.replace(/_/g, ' ')}</p>
                <p className="text-[11px] text-[var(--av-text-muted)]">{hub.connections} connection{hub.connections === 1 ? '' : 's'} · graph hub {index + 1}</p>
              </div>
            ))}
          </div>
        ) : <p className="mt-2 text-xs text-[var(--av-text-muted)]">No graph hubs can be identified yet.</p>}
      </section>
      <p className="text-[11px] text-[var(--av-text-muted)]">
        Counts are computed from the current business graph. They do not imply that every business record is linked; unlinked records remain visible in their own modules.
      </p>
    </div>
  )
}

// ---------- Authority Graph ----------
function AuthorityTab({ bid }: { bid?: string; staffId?: string }) {
  const [auth, setAuth] = useState<any[]>([])
  const [loading, setLoading] = useState(true)
  const [loadError, setLoadError] = useState<string | null>(null)

  useEffect(() => {
    if (!bid) return
    let active = true
    ;(async () => {
      try {
        const { data } = await supabase.from('authority_graph').select('*')
          .eq('business_id', bid).eq('is_active', true).order('entity_type')
        if (active) setAuth(data || [])
      } catch (e) { if (active) setLoadError(e instanceof Error ? e.message : 'Could not load this section.') } finally { if (active) setLoading(false) }
    })()
    return () => { active = false }
  }, [bid])

  if (loading) return <Loading />
  if (loadError) return <LoadFailure message={loadError} />
  return (
    <div className="space-y-3">
      <div className="rounded-xl bg-[var(--av-surface)] p-4 text-sm text-[var(--av-text-secondary)] flex items-start gap-2">
        <Network size={18} className="text-[var(--av-primary)] mt-0.5" />
        An organogram shows reporting lines. This is the <b>authority graph</b> — who can approve (with limits), own, delegate, and access what, under which policy.
      </div>
      {auth.length === 0 ? (
        <Empty text="No authority entries yet. Define who can approve what, up to which limit, and who delegates for them." />
      ) : (
        <div className="rounded-xl bg-white shadow-[var(--av-elevation-1)] divide-y divide-[var(--av-border)]">
          {auth.map(a => (
            <div key={a.id} className="px-4 py-3 flex items-center justify-between">
              <div>
                <div className="font-medium text-[var(--av-text)] text-sm">{a.authority_type} — {a.entity_type}</div>
                <div className="text-xs text-[var(--av-text-secondary)]">Scope: {a.scope_type || 'business'} · Limit: {a.approval_limit ? `${a.approval_limit} ${a.currency}` : 'unlimited'}</div>
              </div>
              {a.delegate_to && <span className="text-xs px-2 py-1 rounded-lg bg-[var(--av-info)]/10 text-[var(--av-info)]">delegated{a.delegation_active ? ' · active' : ''}</span>}
            </div>
          ))}
        </div>
      )}
    </div>
  )
}

// ---------- AI Role Architecture ----------
function AITab({ bid }: { bid?: string }) {
  const [agents, setAgents] = useState<any[]>([])
  const [loading, setLoading] = useState(true)
  const [loadError, setLoadError] = useState<string | null>(null)

  useEffect(() => {
    if (!bid) return
    let active = true
    ;(async () => {
      try {
        let { data } = await supabase.from('ai_agents').select('*').eq('business_id', bid)
        if (!data || data.length === 0) {
          const { error: seedError } = await supabase.rpc('seed_ai_roles', { p_business_id: bid })
          if (seedError) throw seedError
          const r = await supabase.from('ai_agents').select('*').eq('business_id', bid)
          data = r.data || []
        }
        if (active) setAgents(data || [])
      } catch (e) { if (active) setLoadError(e instanceof Error ? e.message : 'Could not load this section.') } finally { if (active) setLoading(false) }
    })()
    return () => { active = false }
  }, [bid])

  if (loading) return <Loading />
  if (loadError) return <LoadFailure message={loadError} />
  return (
    <div className="space-y-3">
      <div className="rounded-xl bg-[var(--av-surface)] p-4 text-sm text-[var(--av-text-secondary)]">
        AI operates inside authorization, audit, privacy and human-governance boundaries. High-impact employment, financial, legal and compliance decisions always require authorized human review.
      </div>
      <div className="grid grid-cols-1 md:grid-cols-2 gap-3">
        {agents.map(a => (
          <div key={a.id} className="rounded-xl bg-white p-4 shadow-[var(--av-elevation-1)]">
            <div className="flex items-center justify-between">
              <h3 className="font-medium text-[var(--av-text)] flex items-center gap-2"><Brain size={16} className="text-[var(--av-primary)]" /> {a.name}</h3>
              <span className="text-[10px] uppercase font-bold text-[var(--av-text-tertiary)]">{a.role}</span>
            </div>
            <p className="text-xs text-[var(--av-text-secondary)] mt-1">{a.responsibility}</p>
            <div className="flex gap-2 mt-2">
              {!a.can_execute && <Badge tone="warn">recommend only</Badge>}
              {a.requires_human_review && <Badge tone="info">human review</Badge>}
              {a.is_active && <Badge tone="ok">active</Badge>}
            </div>
          </div>
        ))}
      </div>
    </div>
  )
}

// ---------- Progressive Automation ----------
function AutomationTab({ bid }: { bid?: string }) {
  const [props, setProps] = useState<any[]>([])
  const [loading, setLoading] = useState(true)
  const [loadError, setLoadError] = useState<string | null>(null)

  useEffect(() => {
    if (!bid) return
    let active = true
    ;(async () => {
      try {
        const { data } = await supabase.from('automation_proposals').select('*')
          .eq('business_id', bid).order('created_at', { ascending: false })
        if (active) setProps(data || [])
      } catch (e) { if (active) setLoadError(e instanceof Error ? e.message : 'Could not load this section.') } finally { if (active) setLoading(false) }
    })()
    return () => { active = false }
  }, [bid])

  if (loading) return <Loading />
  if (loadError) return <LoadFailure message={loadError} />
  return (
    <div className="space-y-3">
      <div className="rounded-xl bg-[var(--av-surface)] p-4 text-sm text-[var(--av-text-secondary)] flex items-start gap-2">
        <Repeat size={18} className="text-[var(--av-primary)] mt-0.5" />
        When the same validated behavior repeats, Avenize can <b>propose</b> it as an automation. Proposals require confirmation before activation — never silent.
      </div>
      {props.length === 0 ? <Empty text="No automation proposals yet. As repeated patterns are observed, Avenize will propose automations here for you to confirm." />
        : props.map(p => (
          <div key={p.id} className="rounded-xl bg-white p-4 shadow-[var(--av-elevation-1)]">
            <div className="flex items-center justify-between">
              <h3 className="font-medium text-[var(--av-text)]">{p.pattern}</h3>
              <span className="text-xs px-2 py-1 rounded-lg bg-[var(--av-warning)]/10 text-[var(--av-warning)] capitalize">{p.status}</span>
            </div>
            <p className="text-xs text-[var(--av-text-secondary)] mt-1">Observed {p.observed_count}× · Proposed: <b>{p.proposed_trigger}</b> → {p.proposed_action}</p>
            {p.requires_permission && <p className="text-xs text-[var(--av-error)] mt-1">Requires permission: {p.requires_permission}</p>}
          </div>
        ))}
    </div>
  )
}

// ---------- Convenience Index ----------
function ConvenienceTab({ bid }: { bid?: string }) {
  const [rows, setRows] = useState<any[]>([])
  const [loading, setLoading] = useState(true)
  const [loadError, setLoadError] = useState<string | null>(null)

  useEffect(() => {
    if (!bid) return
    let active = true
    ;(async () => {
      try {
        const { data } = await supabase.rpc('convenience_index', { p_business_id: bid })
        if (active) setRows(data || [])
      } catch (e) { if (active) setLoadError(e instanceof Error ? e.message : 'Could not load this section.') } finally { if (active) setLoading(false) }
    })()
    return () => { active = false }
  }, [bid])

  if (loading) return <Loading />
  if (loadError) return <LoadFailure message={loadError} />
  return (
    <div className="space-y-3">
      <div className="rounded-xl bg-[var(--av-surface)] p-4 text-sm text-[var(--av-text-secondary)] flex items-start gap-2">
        <Gauge size={18} className="text-[var(--av-primary)] mt-0.5" />
        Target: less time managing software, more time managing the business. Per-workflow friction over the last 30 days.
      </div>
      {rows.length === 0 ? <Empty text="No friction data recorded yet. As workflows run, time-to-complete, steps and abandonment appear here." />
        : (
          <div className="rounded-xl bg-white shadow-[var(--av-elevation-1)] divide-y divide-[var(--av-border)]">
            {rows.map((r, i) => (
              <div key={i} className="px-4 py-3 grid grid-cols-5 gap-2 text-sm">
                <span className="font-medium text-[var(--av-text)]">{r.workflow.replace(/_/g,' ')}</span>
                <span className="text-[var(--av-text-secondary)]">{r.runs} runs</span>
                <span className="text-[var(--av-text-secondary)]">{r.avg_ms ? (r.avg_ms/1000).toFixed(0)+'s' : '—'}</span>
                <span className={r.abandonment > 0.1 ? 'text-[var(--av-error)]' : 'text-[var(--av-text-secondary)]'}>{(r.abandonment*100).toFixed(0)}% abandoned</span>
                <span className="text-[var(--av-success)]">{(r.automation_rate*100).toFixed(0)}% automated</span>
              </div>
            ))}
          </div>
        )}
    </div>
  )
}

// ---------- Continuity ----------
function ContinuityTab({ bid }: { bid?: string }) {
  const [status, setStatus] = useState<any>(null)
  const [loading, setLoading] = useState(true)
  const [loadError, setLoadError] = useState<string | null>(null)

  useEffect(() => {
    if (!bid) return
    let active = true
    ;(async () => {
      try {
        const { data } = await supabase.rpc('continuity_status', { p_business_id: bid })
        if (active) setStatus(data)
      } catch (e) { if (active) setLoadError(e instanceof Error ? e.message : 'Could not load this section.') } finally { if (active) setLoading(false) }
    })()
    return () => { active = false }
  }, [bid])

  if (loading) return <Loading />
  if (loadError) return <LoadFailure message={loadError} />
  return (
    <div className="space-y-4">
      <div className="rounded-xl bg-[var(--av-surface)] p-4 text-sm text-[var(--av-text-secondary)] flex items-start gap-2">
        <Database size={18} className="text-[var(--av-primary)] mt-0.5" />
        How your data is protected and how you can retrieve it: backups, tested restores, and retention policy.
      </div>
      {status && (
        <div className="grid grid-cols-3 gap-3">
          <Stat label="Successful backups" value={status.successful_backups ?? 0} />
          <Stat label="Restore tests run" value={status.restore_tests_run ?? 0} tone={status.restore_tests_run === 0 ? 'warn' : 'ok'} />
          <Stat label="Last backup" value={status.last_backup_at ? formatDate(new Date(status.last_backup_at)) : 'never'} tone={!status.last_backup_at ? 'warn' : 'ok'} />
        </div>
      )}
      {status?.recommendation && (
        <div className="rounded-xl bg-[var(--av-warning)]/10 p-4 text-sm text-[var(--av-warning)] flex items-start gap-2">
          <AlertTriangle size={16} className="mt-0.5" /> {status.recommendation}
        </div>
      )}
      {status?.retention_policies?.length > 0 && (
        <div className="rounded-xl bg-white shadow-[var(--av-elevation-1)] p-4">
          <h3 className="font-medium text-[var(--av-text)] mb-2">Retention policies</h3>
          {status.retention_policies.map((p: any, i: number) => (
            <div key={i} className="flex justify-between text-sm py-1">
              <span className="text-[var(--av-text-secondary)]">{p.category.replace(/_/g,' ')}</span>
              <span className="text-[var(--av-text)]">{p.days} days{p.basis && ` · ${p.basis}`}</span>
            </div>
          ))}
        </div>
      )}
    </div>
  )
}

// A failed read must not render as "no data" — the two look identical to the
// user and only one of them is actionable.
function LoadFailure({ message }: { message: string }) {
  return (
    <div className="rounded-xl border border-[var(--av-danger)]/30 bg-[var(--av-danger-soft)] p-4 text-sm">
      <div className="font-medium text-[var(--av-danger)] flex items-center gap-2">
        <AlertTriangle size={16} /> This section could not be loaded
      </div>
      <div className="mt-1 text-[var(--av-text-secondary)]">{message}</div>
    </div>
  )
}

function Loading() { return <div className="p-10 flex justify-center"><Loader2 className="animate-spin text-[var(--av-primary)]" /></div> }
function Empty({ text }: { text: string }) { return <div className="rounded-xl bg-white p-6 text-center text-sm text-[var(--av-text-tertiary)] shadow-[var(--av-elevation-1)]">{text}</div> }
function Stat({ label, value, tone }: { label: string; value: any; tone?: 'ok' | 'warn' }) {
  const c = tone === 'warn' ? 'var(--av-warning)' : tone === 'ok' ? 'var(--av-success)' : 'var(--av-text)'
  return <div className="rounded-xl bg-white p-4 shadow-[var(--av-elevation-1)]"><div className="text-xs text-[var(--av-text-tertiary)]">{label}</div><div className="text-xl font-semibold mt-1" style={{ color: c }}>{String(value)}</div></div>
}
function ClaimTag({ type }: { type: string }) {
  const map: Record<string, string> = { DECISION: 'var(--av-accent-hr)' }
  const c = map[type] || 'var(--av-text-tertiary)'
  return <span className="text-[10px] font-bold uppercase tracking-wide px-2 py-0.5 rounded-full" style={{ backgroundColor: c + '20', color: c }}>{type}</span>
}
function Badge({ tone, children }: { tone: 'ok' | 'warn' | 'info'; children: React.ReactNode }) {
  const c = tone === 'ok' ? 'var(--av-success)' : tone === 'warn' ? 'var(--av-warning)' : 'var(--av-info)'
  return <span className="text-[10px] px-2 py-0.5 rounded-full" style={{ backgroundColor: c + '20', color: c }}>{children}</span>
}
