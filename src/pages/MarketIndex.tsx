// Market Index — the owner-facing "what is the market saying?" surface.
// Evidence-first: internal demand is calculated from CRM leads; external
// statements are recorded observations with mandatory provenance.

import { formatDate } from '../lib/format'
import { useEffect, useState, type ReactNode } from 'react'
import { supabase } from '../lib/supabase'
import { useAuth } from '../lib/AuthContext'
import { useDbState, DbStateBanner } from '../lib/useDbState'
import { ClaimTag, ClaimNote } from '../components/Evidence'
import { Globe, Loader2, ExternalLink, Plus, RefreshCw, TrendingUp, TrendingDown, Minus, MessageSquareText } from 'lucide-react'
import CountryMarketAnalysis from '../components/CountryMarketAnalysis'

type Observation = {
  id: string; signal_type: string; direction: string; headline: string; observation: string
  geography?: string | null; industry?: string | null; source: string; source_url: string
  observed_on: string; confidence?: number | null
}
const SIGNAL_TYPES = ['demand','pricing','competition','customer_voice','trend','regulatory'] as const
const DIRECTIONS = ['rising','falling','mixed','neutral'] as const
const emptyForm = () => ({
  signal_type: 'trend' as typeof SIGNAL_TYPES[number], direction: 'neutral' as typeof DIRECTIONS[number],
  headline: '', observation: '', geography: '', industry: '', source: '', source_url: '',
  observed_on: new Date().toISOString().slice(0,10), confidence: '',
})

export default function MarketIndex() {
  const { staff } = useAuth(); const bid = staff?.business_id; const dbState = useDbState()
  const [data,setData]=useState<any>(null); const [loading,setLoading]=useState(true); const [error,setError]=useState<string|null>(null)
  const [showAdd,setShowAdd]=useState(false); const [saving,setSaving]=useState(false); const [form,setForm]=useState(emptyForm)

  async function load() {
    if (!bid) return
    setLoading(true); setError(null)
    try {
      const [{ data: overview, error: overviewError }, ...benchmarks] = await Promise.all([
        supabase.rpc('market_voice_overview',{p_business_id:bid,p_days:90}),
        ...['revenue','customer_acquisition_cost','gross_margin','churn_rate'].map(async metric => {
          const {data,error}=await supabase.rpc('market_intelligence',{p_metric:metric})
          if(error) throw error
          return (data?.benchmarks||[]).map((b:any)=>({...b,metric}))
        }),
      ])
      if(overviewError) throw overviewError
      setData({overview,benchmarks:benchmarks.flat()})
    } catch(e) { setError(e instanceof Error ? e.message : 'Market intelligence data could not be loaded.') }
    finally { setLoading(false) }
  }
  useEffect(()=>{void load()},[bid])

  async function addObservation() {
    if(!bid) return
    if(!form.headline.trim()||!form.observation.trim()||!form.source.trim()||!form.source_url.trim()||!form.observed_on) {
      setError('Headline, observation, source, source URL and observation date are required.'); return
    }
    try {
      setSaving(true); setError(null)
      const {error:insertError}=await supabase.from('market_voice_observations').insert({
        business_id:bid, signal_type:form.signal_type, direction:form.direction,
        headline:form.headline.trim(), observation:form.observation.trim(),
        geography:form.geography.trim()||null, industry:form.industry.trim()||null,
        source:form.source.trim(), source_url:form.source_url.trim(), observed_on:form.observed_on,
        confidence:form.confidence?Number(form.confidence):null,
      })
      if(insertError) throw insertError
      setShowAdd(false); setForm(emptyForm()); await load()
    } catch(e) { setError(e instanceof Error ? e.message : 'The market observation could not be saved.') }
    finally { setSaving(false) }
  }

  const overview=data?.overview; const channels=overview?.internal_channels||[]; const observations:Observation[]=overview?.external_observations||[]
  return <div className="p-4 sm:p-6 max-w-6xl mx-auto">
    <DbStateBanner state={dbState}/>
    <div className="mb-6 flex flex-wrap items-start justify-between gap-4">
      <div><div className="flex items-center gap-2"><Globe size={24} className="text-[var(--av-primary)]"/><h1 className="text-2xl font-bold text-[var(--av-text)]">Market Pulse</h1></div>
        <p className="text-sm text-[var(--av-text-secondary)] mt-1 max-w-2xl">See what your recorded demand signals and verified market observations are saying — with the evidence kept visible.</p>
      </div>
      <div className="flex gap-2">
        <button type="button" onClick={()=>void load()} className="inline-flex items-center gap-2 px-3 py-2 rounded-xl border border-[var(--av-border)] text-sm font-medium"><RefreshCw size={15}/> Refresh</button>
        <button type="button" onClick={()=>setShowAdd(true)} className="inline-flex items-center gap-2 px-3 py-2 rounded-xl bg-[var(--av-primary)] text-white text-sm font-medium"><Plus size={15}/> Add market signal</button>
      </div>
    </div>
    {error&&<div className="mb-4"><ClaimNote tone="warn">{error}</ClaimNote></div>}
    <div className="mb-5"><CountryMarketAnalysis /></div>
    {loading?<div className="p-12 flex justify-center"><Loader2 className="animate-spin text-[var(--av-primary)]"/></div>:<div className="space-y-5">
      <section className="rounded-2xl bg-[var(--av-surface-elevated)] p-5 shadow-[var(--av-elevation-1)]">
        <div className="flex items-center justify-between mb-4"><div><h2 className="font-semibold text-[var(--av-text)]">What your demand is saying</h2><p className="text-xs text-[var(--av-text-tertiary)] mt-1">CRM leads, last 90 days · <ClaimTag type="FACT"/></p></div><TrendingUp size={19} className="text-[var(--av-primary)]"/></div>
        {channels.length?<div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-3">{channels.map((c:any)=><div key={c.channel} className="rounded-xl bg-[var(--av-surface)] p-4">
          <div className="text-sm font-medium text-[var(--av-text)] capitalize">{String(c.channel).replace(/_/g,' ')}</div><div className="text-2xl font-semibold text-[var(--av-text)] mt-1">{c.leads}</div><div className="text-xs text-[var(--av-text-secondary)]">leads</div>
          <div className="mt-3 flex justify-between text-xs"><span>Converted</span><span className="font-medium">{c.converted}</span></div><div className="flex justify-between text-xs"><span>Conversion</span><span className="font-medium">{c.conversion_rate==null?'—':Math.round(Number(c.conversion_rate)*100)+'%'}</span></div>
        </div>)}</div>:<ClaimNote>No CRM lead activity is recorded for the last 90 days. Avenize will not invent a market signal.</ClaimNote>}
      </section>
      <section className="rounded-2xl bg-[var(--av-surface-elevated)] p-5 shadow-[var(--av-elevation-1)]">
        <div className="flex items-center justify-between mb-4"><div><h2 className="font-semibold text-[var(--av-text)]">What the market is saying</h2><p className="text-xs text-[var(--av-text-tertiary)] mt-1">Recorded external observations · source-backed</p></div><MessageSquareText size={19} className="text-[var(--av-primary)]"/></div>
        {observations.length?<div className="space-y-3">{observations.map(o=><ObservationCard key={o.id} observation={o}/>)}</div>:<div className="rounded-xl border border-dashed border-[var(--av-border)] p-7 text-center">
          <MessageSquareText size={24} className="mx-auto text-[var(--av-text-muted)]"/><p className="text-sm font-medium mt-2">No market observations recorded yet</p><p className="text-xs text-[var(--av-text-secondary)] mt-1">Add a source-backed observation from research, customer conversations or approved market monitoring.</p>
          <button type="button" onClick={()=>setShowAdd(true)} className="mt-3 text-sm font-medium text-[var(--av-primary)]">Record the first signal</button>
        </div>}
      </section>
      <section className="rounded-2xl bg-[var(--av-surface-elevated)] p-5 shadow-[var(--av-elevation-1)]"><h2 className="font-semibold text-[var(--av-text)] mb-3">External benchmarks</h2>
        {data?.benchmarks?.length?<div className="space-y-3">{data.benchmarks.map((b:any,i:number)=><div key={i} className="text-sm border-b border-[var(--av-border)] last:border-0 pb-3">
          <div className="flex justify-between gap-3"><div><div className="font-medium capitalize">{String(b.metric).replace(/_/g,' ')}</div>{b.geography&&<div className="text-xs text-[var(--av-text-secondary)]">{b.geography}{b.industry ? ` · ${b.industry}` : ''}</div>}</div><span className="font-semibold">{b.value}{b.currency ? ` ${b.currency}` : ''}</span></div>
          <div className="mt-1 flex flex-wrap gap-3 text-xs text-[var(--av-text-muted)]"><span className="flex items-center gap-1"><ExternalLink size={11}/>{b.source}</span>{b.source_date&&<span>{formatDate(b.source_date)}</span>}{b.freshness&&<span className="capitalize">{b.freshness}</span>}</div>
          {b.methodology&&<div className="text-xs text-[var(--av-text-secondary)] mt-1">Method: {b.methodology}</div>}
        </div>)}</div>:<ClaimNote>No benchmark figures are available yet. Add only source-backed market figures with provenance.</ClaimNote>}
      </section>
      <ClaimNote tone="info"><b>Evidence rule:</b> internal pulse is computed from recorded CRM activity. External market statements retain source, URL and observation date. Avenize never fills missing market data with fabricated numbers.</ClaimNote>
    </div>}
    {showAdd&&<div className="fixed inset-0 z-50 bg-black/40 flex items-center justify-center p-4" onClick={()=>setShowAdd(false)}><div className="bg-[var(--av-surface-elevated)] rounded-2xl w-full max-w-2xl max-h-[90vh] overflow-y-auto p-5" onClick={e=>e.stopPropagation()}>
      <div className="flex justify-between mb-4"><div><h2 className="font-semibold text-lg">Record a market signal</h2><p className="text-xs text-[var(--av-text-secondary)] mt-1">Use a real source. This becomes part of the evidence trail.</p></div><button type="button" onClick={()=>setShowAdd(false)} className="text-sm">Close</button></div>
      <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
        <Field label="Signal type"><select value={form.signal_type} onChange={e=>setForm({...form,signal_type:e.target.value as typeof SIGNAL_TYPES[number]})}>{SIGNAL_TYPES.map(x=><option key={x}>{x}</option>)}</select></Field>
        <Field label="Direction"><select value={form.direction} onChange={e=>setForm({...form,direction:e.target.value as typeof DIRECTIONS[number]})}>{DIRECTIONS.map(x=><option key={x}>{x}</option>)}</select></Field>
        <Field label="Headline" full><input value={form.headline} onChange={e=>setForm({...form,headline:e.target.value})} placeholder="What changed?"/></Field>
        <Field label="Observation" full><textarea value={form.observation} onChange={e=>setForm({...form,observation:e.target.value})} rows={4} placeholder="Describe what the source actually says. Keep interpretation separate."/></Field>
        <Field label="Geography"><input value={form.geography} onChange={e=>setForm({...form,geography:e.target.value})} placeholder="Nigeria, Lagos, etc."/></Field>
        <Field label="Industry"><input value={form.industry} onChange={e=>setForm({...form,industry:e.target.value})} placeholder="Industry"/></Field>
        <Field label="Source"><input value={form.source} onChange={e=>setForm({...form,source:e.target.value})} placeholder="Publication / dataset / interview"/></Field>
        <Field label="Source URL"><input value={form.source_url} onChange={e=>setForm({...form,source_url:e.target.value})} placeholder="https://..."/></Field>
        <Field label="Observed on"><input type="date" value={form.observed_on} onChange={e=>setForm({...form,observed_on:e.target.value})}/></Field>
        <Field label="Confidence (0–1)"><input type="number" min="0" max="1" step="0.01" value={form.confidence} onChange={e=>setForm({...form,confidence:e.target.value})} placeholder="Optional"/></Field>
      </div>
      <div className="mt-5 flex justify-end gap-2"><button type="button" onClick={()=>setShowAdd(false)} className="px-4 py-2 rounded-xl border text-sm">Cancel</button><button type="button" onClick={()=>void addObservation()} disabled={saving} className="px-4 py-2 rounded-xl bg-[var(--av-primary)] text-white text-sm font-medium">{saving?'Saving…':'Save signal'}</button></div>
    </div></div>}
  </div>
}

function ObservationCard({observation:o}:{observation:Observation}) {
  const Icon=o.direction==='rising'?TrendingUp:o.direction==='falling'?TrendingDown:Minus
  return <article className="rounded-xl border border-[var(--av-border)] p-4"><div className="flex items-start justify-between gap-3"><div>
    <div className="flex flex-wrap items-center gap-2"><span className="text-[10px] uppercase font-bold rounded-full px-2 py-0.5 bg-[var(--av-primary-soft)] text-[var(--av-primary)]">{o.signal_type.replace(/_/g,' ')}</span><span className="inline-flex items-center gap-1 text-xs text-[var(--av-text-secondary)]"><Icon size={13}/>{o.direction}</span>{o.confidence!=null&&<span className="text-xs text-[var(--av-text-muted)]">{Math.round(o.confidence*100)}% confidence</span>}</div>
    <h3 className="font-medium text-[var(--av-text)] mt-2">{o.headline}</h3></div><span className="text-xs text-[var(--av-text-muted)]">{formatDate(o.observed_on)}</span></div>
    <p className="text-sm text-[var(--av-text-secondary)] mt-2 whitespace-pre-wrap">{o.observation}</p><div className="mt-3 flex flex-wrap items-center gap-3 text-xs text-[var(--av-text-muted)]"><span>{o.source}</span>{o.geography&&<span>· {o.geography}</span>}{o.industry&&<span>· {o.industry}</span>}<a href={o.source_url} target="_blank" rel="noreferrer" className="inline-flex items-center gap-1 text-[var(--av-primary)]"><ExternalLink size={11}/>Source</a></div>
  </article>
}
function Field({label,children,full=false}:{label:string;children:ReactNode;full?:boolean}) {
  return <label className={full?'sm:col-span-2 block':'block'}><span className="block text-xs font-medium text-[var(--av-text-secondary)] mb-1">{label}</span>{children}</label>
}
