import { useEffect, useState } from 'react'
import { ArrowRight, CheckCircle2, FileText, Globe2, Link2, Megaphone, Target } from 'lucide-react'
import { Link } from 'react-router-dom'
import { useExperienceContext } from '../lib/useExperienceContext'
import { supabase } from '../lib/supabase'
import { fetchDiscoveryOverview, type DiscoveryOverview } from '../lib/businessOS'

type Opportunity = {
  id: string
  title: string
  status: string
  priority_score: number | null
  search_intent: string | null
  conversion_goal: string | null
}

export default function OrganicGrowthEngine() {
  const { businessId, staff, isPrivileged, loading: contextLoading } = useExperienceContext()
  const allowed = !!staff && (isPrivileged || staff.role === 'manager' || staff.job_title?.toLowerCase().includes('marketing'))
  const [loading, setLoading] = useState(true)
  const [overview, setOverview] = useState<DiscoveryOverview | null>(null)
  const [opportunities, setOpportunities] = useState<Opportunity[]>([])

  useEffect(() => {
    if (contextLoading) { setLoading(true); return }
    if (!businessId || !allowed) { setOverview(null); setOpportunities([]); setLoading(false); return }
    let alive = true
    ;(async () => {
      const [{ data }, ov] = await Promise.all([
        supabase.from('content_opportunities')
          .select('id,title,status,priority_score,search_intent,conversion_goal')
          .eq('business_id', businessId)
          .in('status', ['suggested', 'approved', 'in_progress'])
          .order('priority_score', { ascending: false })
          .limit(12),
        fetchDiscoveryOverview(businessId),
      ])
      if (!alive) return
      setOpportunities((data ?? []) as Opportunity[])
      setOverview(ov)
      setLoading(false)
    })()
    return () => { alive = false }
  }, [businessId, allowed, contextLoading])

  if (contextLoading) return <div className="flex items-center justify-center py-24 text-sm text-[var(--av-text-muted)]">Verifying selected business…</div>
  if (!allowed) return <div className="max-w-xl mx-auto mt-16 av-card p-8 text-center text-sm text-[var(--av-text-muted)]">Organic Growth Engine is available to business owners, admins and managers.</div>
  if (loading) return <div className="flex items-center justify-center py-24 text-sm text-[var(--av-text-muted)]">Loading growth system…</div>

  const first = opportunities[0]
  const nextAction = first
    ? `Work on “${first.title}” — ${first.search_intent ?? 'define the search intent'}`
    : 'Record discovery observations to create evidence-backed content opportunities.'

  return (
    <div className="space-y-6 max-w-6xl mx-auto">
      <header>
        <div className="text-xs font-medium uppercase tracking-wide text-[var(--av-primary)]">Growth · Organic</div>
        <h1 className="text-2xl font-semibold text-[var(--av-text)]">Organic Growth Engine</h1>
        <p className="mt-1 text-sm text-[var(--av-text-muted)]">A closed operating loop from market questions to useful content, discovery and measurable demand.</p>
      </header>

      <section className="av-card p-5 border-l-4 border-[var(--av-primary)]">
        <div className="flex items-start gap-3">
          <Target size={19} className="mt-0.5 text-[var(--av-primary)]" />
          <div>
            <div className="text-xs uppercase tracking-wide text-[var(--av-text-faint)]">Next evidence-backed action</div>
            <div className="mt-1 font-semibold text-[var(--av-text)]">{nextAction}</div>
            <p className="mt-1 text-sm text-[var(--av-text-muted)]">The engine does not invent demand. It prioritizes recorded discovery gaps and keeps publication behind the originality, evidence and human-review gate.</p>
          </div>
        </div>
      </section>

      <div className="grid grid-cols-2 md:grid-cols-4 gap-3">
        <Metric icon={Globe2} label="Discovery observations" value={overview?.observations_30d ?? 0} />
        <Metric icon={Link2} label="Discovery referrals" value={overview?.referrals_30d ?? 0} />
        <Metric icon={FileText} label="Open opportunities" value={opportunities.length} />
        <Metric icon={Megaphone} label="Tracked queries" value={overview?.targets ?? 0} />
      </div>

      <div className="grid lg:grid-cols-3 gap-4">
        <Stage icon={Globe2} title="1. Listen" body="Record what buyers ask search engines and AI assistants, including competitor citations and brand-description gaps." href="/app/discovery" action="Open Discovery" />
        <Stage icon={FileText} title="2. Build" body="Turn validated gaps into useful pages, guides, tools or industry resources. Keep evidence and human review explicit." href="/app/discovery" action="Open opportunities" />
        <Stage icon={CheckCircle2} title="3. Measure" body="Use attribution and revenue links to distinguish observed demand from assumptions about performance." href="/app/growth-center" action="Open measurement" />
      </div>

      <section className="av-card p-5">
        <div className="flex items-center justify-between gap-3 mb-4">
          <div>
            <h2 className="font-semibold text-[var(--av-text)]">Priority content queue</h2>
            <p className="text-sm text-[var(--av-text-muted)] mt-1">Only opportunities already recorded in the workspace are shown.</p>
          </div>
          <Link to="/app/discovery" className="text-sm font-medium text-[var(--av-primary)] inline-flex items-center gap-1">Manage <ArrowRight size={14} /></Link>
        </div>
        {opportunities.length === 0 ? (
          <div className="rounded-xl border border-dashed border-[var(--av-border)] p-6 text-center text-sm text-[var(--av-text-muted)]">No open opportunities yet. Start with a few real discovery observations.</div>
        ) : (
          <div className="space-y-2">
            {opportunities.map((o, i) => (
              <div key={o.id} className="flex items-center gap-3 rounded-xl border border-[var(--av-border)] p-3">
                <span className="w-7 h-7 rounded-full bg-[var(--av-primary-soft)] text-[var(--av-primary)] grid place-items-center text-xs font-semibold">{i + 1}</span>
                <div className="min-w-0 flex-1">
                  <div className="font-medium text-sm truncate text-[var(--av-text)]">{o.title}</div>
                  <div className="text-xs text-[var(--av-text-faint)]">{o.status.replace('_', ' ')} · {o.search_intent ?? 'intent not set'}{o.conversion_goal ? ` · ${o.conversion_goal}` : ''}</div>
                </div>
                {o.priority_score != null && <span className="text-xs text-[var(--av-text-muted)]">Priority {Math.round(o.priority_score)}</span>}
              </div>
            ))}
          </div>
        )}
      </section>

      <div className="av-card p-5 flex items-center gap-3 text-sm text-[var(--av-text-muted)]"><CheckCircle2 size={18} className="text-[var(--av-success)]" /> Organic growth is treated as an operating loop, not a promise of rankings or traffic.</div>
    </div>
  )
}

function Metric({ icon: Icon, label, value }: { icon: typeof Globe2; label: string; value: number }) {
  return <div className="av-card p-4"><Icon size={17} className="text-[var(--av-primary)]" /><div className="mt-3 text-2xl font-semibold text-[var(--av-text)]">{value}</div><div className="text-xs text-[var(--av-text-muted)]">{label}</div></div>
}

function Stage({ icon: Icon, title, body, href, action }: { icon: typeof Globe2; title: string; body: string; href: string; action: string }) {
  return <div className="av-card p-5"><Icon size={19} className="text-[var(--av-primary)]" /><h2 className="font-semibold mt-4 text-[var(--av-text)]">{title}</h2><p className="text-sm leading-6 mt-2 text-[var(--av-text-muted)]">{body}</p><Link to={href} className="mt-4 inline-flex items-center gap-1 text-sm font-medium text-[var(--av-primary)]">{action} <ArrowRight size={14} /></Link></div>
}
