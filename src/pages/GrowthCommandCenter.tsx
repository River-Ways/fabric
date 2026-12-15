import { useEffect, useState } from 'react'
import { Link } from 'react-router-dom'
import { Activity, ArrowRight, BarChart3, Globe2, MousePointerClick, Users, WalletCards } from 'lucide-react'
import { useExperienceContext } from '../lib/useExperienceContext'
import { supabase } from '../lib/supabase'
import { fetchAttributionRevenue, fetchDiscoveryOverview, type AttributionRevenue, type DiscoveryOverview } from '../lib/businessOS'
import { formatCurrency, formatNumber } from '../lib/format'

const FUNNEL = [
  ['Onboarding started', 'onboarding_started'],
  ['Signup completed', 'sign_up'],
  ['Business created', 'business_created'],
  ['Workspace activated', 'workspace_activated'],
  ['Checkout started', 'begin_checkout'],
  ['Purchase', 'purchase'],
] as const

export default function GrowthCommandCenter() {
  const { businessId, isPrivileged: allowed, loading: contextLoading } = useExperienceContext()
  const [loading, setLoading] = useState(true)
  const [counts, setCounts] = useState<Record<string, number>>({})
  const [activeUsers, setActiveUsers] = useState(0)
  const [pageViews, setPageViews] = useState(0)
  const [overview, setOverview] = useState<DiscoveryOverview | null>(null)
  const [revenue, setRevenue] = useState<AttributionRevenue | null>(null)
  const [unitEconomics, setUnitEconomics] = useState<any>(null)

  useEffect(() => {
    if (contextLoading) { setLoading(true); return }
    if (!businessId || !allowed) { setCounts({}); setActiveUsers(0); setPageViews(0); setOverview(null); setRevenue(null); setUnitEconomics(null); setLoading(false); return }
    let alive = true
    ;(async () => {
      const since = new Date(Date.now() - 30 * 86400000).toISOString()
      const [{ data: events }, ov, rev, unit] = await Promise.all([
        supabase.from('analytics_events').select('event_name,user_id,category').eq('business_id', businessId).gte('created_at', since).limit(10000),
        fetchDiscoveryOverview(businessId),
        fetchAttributionRevenue(businessId),
        supabase.rpc('growth_unit_economics', { p_business_id: businessId, p_days: 90 }),
      ])
      if (!alive) return
      const rows = (events ?? []) as Array<{ event_name: string; user_id: string | null; category: string | null }>
      const next: Record<string, number> = {}
      for (const [, event] of FUNNEL) next[event] = rows.filter((r) => r.event_name === event).length
      setCounts(next)
      setActiveUsers(new Set(rows.map((r) => r.user_id).filter(Boolean)).size)
      setPageViews(rows.filter((r) => r.category === 'page_view' || r.event_name === 'page_view').length)
      setOverview(ov)
      setRevenue(rev)
      setUnitEconomics(unit?.data ?? null)
      setLoading(false)
    })()
    return () => { alive = false }
  }, [businessId, allowed, contextLoading])

  if (contextLoading) return <div className="flex items-center justify-center py-24 text-sm text-[var(--av-text-muted)]">Verifying selected business…</div>
  if (!allowed) return <div className="max-w-xl mx-auto mt-16 av-card p-8 text-center text-sm text-[var(--av-text-muted)]">Growth Command Center is available to business owners and admins.</div>
  if (loading) return <div className="flex items-center justify-center py-24 text-sm text-[var(--av-text-muted)]">Loading growth picture…</div>

  const attributed = revenue?.totals?.revenue
  const activation = unitEconomics?.activation
  const cac = unitEconomics?.cac
  const ltv = unitEconomics?.ltv_proxy
  return (
    <div className="space-y-6 max-w-6xl mx-auto">
      <header className="flex flex-wrap items-start justify-between gap-4">
        <div>
          <div className="text-xs font-medium uppercase tracking-wide text-[var(--av-primary)]">Growth</div>
          <h1 className="text-2xl font-semibold text-[var(--av-text)]">Growth Command Center</h1>
          <p className="mt-1 text-sm text-[var(--av-text-muted)]">Acquisition, activation, discovery and revenue signals from the last 30 days.</p>
        </div>
        <Link to="/app/discovery" className="inline-flex min-h-10 items-center gap-2 px-4 rounded-xl bg-[var(--av-primary)] text-white text-sm font-medium">Open Discovery Intelligence <ArrowRight size={15} /></Link>
      </header>

      <div className="grid grid-cols-2 md:grid-cols-4 gap-3">
        <Metric icon={Users} label="Active users" value={activeUsers} />
        <Metric icon={MousePointerClick} label="Page views" value={pageViews} />
        <Metric icon={Globe2} label="Discovery checks" value={overview?.observations_30d ?? 0} />
        <Metric icon={WalletCards} label="Attributed revenue" value={attributed == null ? '—' : formatCurrency(Math.round(Number(attributed)))} />
      </div>

      <section className="av-card p-5">
        <div className="flex items-center gap-2 mb-4"><Activity size={18} className="text-[var(--av-primary)]" /><h2 className="font-semibold text-[var(--av-text)]">Unit economics</h2></div>
        <div className="grid grid-cols-1 sm:grid-cols-3 gap-3">
          <UnitMetric label="Activation rate" value={activation?.rate == null ? '—' : `${Math.round(Number(activation.rate) * 100)}%`} detail={activation?.status === 'measurable' ? `${activation.activated_users} of ${activation.signups} unique users` : 'No recorded signups yet'} />
          <UnitMetric label="CAC" value={cac?.value == null ? '—' : formatCurrency(Math.round(Number(cac.value)))} detail={cac?.status === 'measurable' ? 'Recorded marketing expense / new customer' : cac?.status === 'no_recorded_marketing_spend' ? 'No marketing spend recorded' : 'Insufficient customer data'} />
          <UnitMetric label="Customer value (LTV proxy)" value={ltv?.value == null ? '—' : formatCurrency(Math.round(Number(ltv.value)))} detail={ltv?.status === 'measurable_proxy' ? 'Collected revenue per paid customer, all time' : 'No paid-customer revenue yet'} />
        </div>
        <p className="mt-4 text-xs text-[var(--av-text-faint)]">These metrics use recorded product events, marketing expenses and paid invoices. Customer value is explicitly a realized-revenue proxy, not a forecast of future lifetime value.</p>
      </section>

      <section className="av-card p-5">
        <div className="flex items-center gap-2 mb-4"><BarChart3 size={18} className="text-[var(--av-primary)]" /><h2 className="font-semibold text-[var(--av-text)]">Acquisition → revenue funnel</h2></div>
        <div className="space-y-4">
          {FUNNEL.map(([label, event], i) => {
            const count = counts[event] ?? 0
            const prior = i === 0 ? Math.max(count, 1) : Math.max(counts[FUNNEL[i - 1][1]] ?? 0, 1)
            const rate = i === 0 ? 100 : Math.round((count / prior) * 100)
            return <div key={event}>
              <div className="flex justify-between text-sm mb-1"><span className="text-[var(--av-text)]">{label}</span><span className="text-[var(--av-text-muted)]">{count} · {rate}% of prior</span></div>
              <div className="h-2 rounded-full bg-[var(--av-surface-2)] overflow-hidden"><div className="h-full rounded-full bg-[var(--av-primary)]" style={{ width: `${Math.min(100, rate)}%` }} /></div>
            </div>
          })}
        </div>
        <p className="mt-4 text-xs text-[var(--av-text-faint)]">Only recorded events are shown. This surface does not infer missing conversions; live payment certification remains a separate production gate.</p>
      </section>

      <div className="grid md:grid-cols-2 lg:grid-cols-4 gap-3">
        <Next title="Discovery Intelligence" body="Search/AI visibility, competitor gaps and discovery revenue." href="/app/discovery" />
        <Next title="Organic Growth Engine" body="Turn recorded market gaps into evidence-backed content work." href="/app/growth-engine" />
        <Next title="Campaigns" body="Review campaign execution and downstream demand." href="/app/campaigns" />
        <Next title="Business Intelligence" body="Connect growth signals to the wider business state." href="/app/intelligence" />
      </div>

      <div className="av-card p-5 flex items-center gap-3 text-sm text-[var(--av-text-muted)]"><Activity size={18} className="text-[var(--av-primary)]" /> The command center is a measurement surface, not a source of fabricated performance claims.</div>
    </div>
  )
}

function Metric({ icon: Icon, label, value }: { icon: typeof Users; label: string; value: number | string }) {
  return <div className="av-card p-4"><Icon size={17} className="text-[var(--av-primary)]" /><div className="mt-3 text-2xl font-semibold text-[var(--av-text)]">{value}</div><div className="text-xs text-[var(--av-text-muted)]">{label}</div></div>
}

function UnitMetric({ label, value, detail }: { label: string; value: string; detail: string }) {
  return <div className="rounded-xl bg-[var(--av-surface)] p-4"><div className="text-xs text-[var(--av-text-muted)]">{label}</div><div className="mt-2 text-xl font-semibold text-[var(--av-text)]">{value}</div><div className="mt-1 text-xs leading-5 text-[var(--av-text-secondary)]">{detail}</div></div>
}

function Next({ title, body, href }: { title: string; body: string; href: string }) {
  return <Link to={href} className="av-card p-4 block hover:translate-y-[-1px] transition-transform"><strong className="text-sm text-[var(--av-text)]">{title}</strong><span className="block mt-1 text-xs leading-5 text-[var(--av-text-muted)]">{body}</span></Link>
}
