import { useEffect, useState } from 'react'
import { formatNumber } from '../lib/format'
import { ArrowRight, BarChart3, Globe2, Loader2, RefreshCw, ShieldAlert, Sparkles } from 'lucide-react'
import { supabase } from '../lib/supabase'
import { useAuth } from '../lib/AuthContext'
import { ClaimNote, ClaimTag } from './Evidence'

type Analysis = {
  source_country: string
  target_country: string
  industry: string | null
  currency: string
  period_days: number
  internal_business_snapshot: Record<string, number>
  target_market_context: {
    profile: Record<string, any> | null
    signals: Array<Record<string, any>>
    recorded_business_exposure: Record<string, number>
  }
  gaps: Array<Record<string, any>>
  opportunities: Array<Record<string, any>>
  disclaimer: string
}

const POPULAR_COUNTRIES = [
  ['NG', 'Nigeria'], ['GH', 'Ghana'], ['KE', 'Kenya'], ['ZA', 'South Africa'],
  ['GB', 'United Kingdom'], ['US', 'United States'], ['AE', 'United Arab Emirates'],
  ['SA', 'Saudi Arabia'], ['DE', 'Germany'], ['FR', 'France'], ['IN', 'India'],
  ['CA', 'Canada'], ['AU', 'Australia'],
]

function labelFor(code: string) {
  return POPULAR_COUNTRIES.find(([value]) => value === code)?.[1] ?? code
}

function Metric({ label, value }: { label: string; value: number }) {
  return <div className="rounded-xl bg-[var(--av-surface)] p-3">
    <div className="text-[11px] uppercase tracking-wide text-[var(--av-text-muted)]">{label}</div>
    <div className="text-lg font-semibold text-[var(--av-text)] mt-1">{formatNumber(Number(value || 0))}</div>
  </div>
}

export default function CountryMarketAnalysis() {
  const { staff } = useAuth()
  const businessId = staff?.business_id
  const [source, setSource] = useState('NG')
  const [target, setTarget] = useState('US')
  const [days, setDays] = useState('365')
  const [analysis, setAnalysis] = useState<Analysis | null>(null)
  const [loading, setLoading] = useState(false)
  const [error, setError] = useState<string | null>(null)

  useEffect(() => {
    if (!businessId) return
    supabase.from('businesses').select('operating_country_code,legal_country_code').eq('id', businessId).maybeSingle()
      .then(({ data }) => {
        const country = String(data?.operating_country_code || data?.legal_country_code || 'NG').toUpperCase()
        setSource(country)
      })
  }, [businessId])

  async function run() {
    if (!businessId || source.trim().length !== 2 || target.trim().length !== 2) {
      setError('Use two-letter country codes, for example NG and US.')
      return
    }
    setLoading(true); setError(null)
    const { data, error: rpcError } = await supabase.rpc('country_market_analysis', {
      p_business_id: businessId,
      p_source_country: source.trim().toUpperCase(),
      p_target_country: target.trim().toUpperCase(),
      p_days: Number(days),
    })
    if (rpcError) {
      setError(rpcError.message)
      setAnalysis(null)
    } else {
      setAnalysis(data as Analysis)
    }
    setLoading(false)
  }

  const snapshot = analysis?.internal_business_snapshot
  const exposure = analysis?.target_market_context?.recorded_business_exposure

  return <section className="rounded-2xl bg-white p-5 shadow-[var(--av-elevation-1)]">
    <div className="flex flex-wrap items-start justify-between gap-4">
      <div>
        <div className="flex items-center gap-2">
          <Globe2 size={20} className="text-[var(--av-primary)]" />
          <h2 className="font-semibold text-[var(--av-text)]">Country-to-country analysis</h2>
          <ClaimTag type="INFERENCE" />
        </div>
        <p className="text-xs text-[var(--av-text-secondary)] mt-1 max-w-2xl">
          Avenize combines the business it knows — sales, revenue, pipeline, customers, cash pressure, inventory and workforce — with verified target-country evidence.
        </p>
      </div>
      <Sparkles size={18} className="text-[var(--av-primary)]" />
    </div>

    <div className="grid grid-cols-1 md:grid-cols-[1fr_auto_1fr_120px_auto] gap-2 mt-4 items-end">
      <label><span className="block text-xs font-medium mb-1">From</span>
        <input value={source} onChange={e => setSource(e.target.value.toUpperCase().slice(0,2))} maxLength={2} className="w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm" placeholder="NG" />
        <span className="text-[10px] text-[var(--av-text-muted)]">{labelFor(source)}</span>
      </label>
      <ArrowRight className="hidden md:block mb-5 text-[var(--av-text-muted)]" size={18} />
      <label><span className="block text-xs font-medium mb-1">To</span>
        <input value={target} onChange={e => setTarget(e.target.value.toUpperCase().slice(0,2))} maxLength={2} className="w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm" placeholder="US" />
        <span className="text-[10px] text-[var(--av-text-muted)]">{labelFor(target)}</span>
      </label>
      <label><span className="block text-xs font-medium mb-1">Period</span>
        <select value={days} onChange={e => setDays(e.target.value)} className="w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm">
          <option value="90">90d</option><option value="365">1y</option><option value="730">2y</option><option value="1825">5y</option>
        </select>
      </label>
      <button type="button" onClick={() => void run()} disabled={loading} className="inline-flex items-center justify-center gap-2 rounded-lg bg-[var(--av-primary)] px-4 py-2 text-sm font-medium text-white">
        {loading ? <Loader2 size={15} className="animate-spin" /> : <BarChart3 size={15} />} Analyse
      </button>
    </div>

    <div className="flex flex-wrap gap-1.5 mt-3">
      {POPULAR_COUNTRIES.slice(0, 8).map(([code, name]) => <button key={code} type="button" onClick={() => setTarget(code)} className="rounded-full border border-[var(--av-border)] px-2.5 py-1 text-[10px] text-[var(--av-text-secondary)] hover:border-[var(--av-primary)]">{name}</button>)}
      <button type="button" onClick={() => void run()} className="ml-auto inline-flex items-center gap-1 text-xs text-[var(--av-primary)]"><RefreshCw size={12}/> Refresh analysis</button>
    </div>

    {error && <ClaimNote tone="warn">{error}</ClaimNote>}

    {analysis && <div className="mt-5 space-y-4">
      <div className="grid grid-cols-2 md:grid-cols-4 gap-2">
        <Metric label="Paid revenue" value={snapshot?.paid_revenue ?? 0} />
        <Metric label="Open pipeline" value={snapshot?.open_pipeline ?? 0} />
        <Metric label="Won deals" value={snapshot?.won_deals ?? 0} />
        <Metric label="CRM contacts" value={snapshot?.crm_contacts ?? 0} />
        <Metric label="Net cash" value={snapshot?.net_cash ?? 0} />
        <Metric label="Active projects" value={snapshot?.active_projects ?? 0} />
        <Metric label="Overdue tasks" value={snapshot?.overdue_tasks ?? 0} />
        <Metric label="Open POs" value={snapshot?.open_purchase_orders ?? 0} />
      </div>

      <div className="grid grid-cols-1 lg:grid-cols-2 gap-4">
        <div className="rounded-xl border border-[var(--av-border)] p-4">
          <div className="flex items-center justify-between"><h3 className="font-medium">Target-market evidence</h3><ClaimTag type="FACT" /></div>
          <p className="text-xs text-[var(--av-text-secondary)] mt-1">{labelFor(analysis.target_country)} · recorded inside this business</p>
          <div className="grid grid-cols-2 gap-2 mt-3">
            <Metric label="Customers" value={exposure?.customers ?? 0} />
            <Metric label="Leads" value={exposure?.leads ?? 0} />
            <Metric label="Revenue exposure" value={exposure?.revenue ?? 0} />
            <Metric label="Deals" value={exposure?.deals ?? 0} />
          </div>
          {analysis.target_market_context.signals.length === 0 && <ClaimNote tone="muted">No verified external country signals are loaded for this market yet.</ClaimNote>}
        </div>

        <div className="rounded-xl border border-[var(--av-border)] p-4">
          <div className="flex items-center gap-2"><ShieldAlert size={17} className="text-[var(--av-warning)]"/><h3 className="font-medium">Gaps to close</h3></div>
          <div className="space-y-2 mt-3">
            {analysis.gaps.length ? analysis.gaps.map((gap, i) => <div key={i} className="rounded-lg bg-[var(--av-surface)] p-3">
              <div className="text-sm font-medium">{gap.title}</div>
              <div className="text-xs text-[var(--av-text-secondary)] mt-1">{gap.detail}</div>
            </div>) : <ClaimNote tone="info">No evidence gaps were detected by the current analysis.</ClaimNote>}
          </div>
        </div>
      </div>

      <div className="rounded-xl border border-[var(--av-border)] p-4">
        <div className="flex items-center justify-between"><h3 className="font-medium">Potential opportunities</h3><ClaimTag type="INFERENCE" /></div>
        <div className="grid grid-cols-1 md:grid-cols-2 gap-2 mt-3">
          {analysis.opportunities.length ? analysis.opportunities.map((item, i) => <div key={i} className="rounded-lg bg-[var(--av-surface)] p-3">
            <div className="text-sm font-medium">{item.title}</div><div className="text-xs text-[var(--av-text-secondary)] mt-1">{item.detail}</div>
          </div>) : <ClaimNote>No opportunity claim is issued yet. Avenize needs evidence rather than assumptions.</ClaimNote>}
        </div>
      </div>

      <ClaimNote tone="info">{analysis.disclaimer}</ClaimNote>
    </div>}
  </section>
}
