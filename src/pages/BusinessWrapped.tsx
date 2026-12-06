import { useMemo, useState } from 'react'
import { useBusiness } from '../lib/BusinessContext'
import { useAuth } from '../lib/AuthContext'
import { buildAvenizeMoments, buildWrappedSummary, getPeriodWindow, type WrappedPeriod } from '../lib/humanBusinessLayer'
import { loadHumanBusinessEvents } from '../lib/humanBusinessLayerService'
import AvenizeState from '../components/AvenizeState'

const PERIODS: WrappedPeriod[] = ['weekly', 'monthly', 'quarterly', 'yearly']

export default function BusinessWrapped() {
  const { staff } = useAuth()
  const { activeBusinessId, loading: businessLoading } = useBusiness()
  const businessId = activeBusinessId ?? staff?.business_id ?? null
  const [period, setPeriod] = useState<WrappedPeriod>('monthly')
  const [timezone, setTimezone] = useState('')
  const [refreshKey, setRefreshKey] = useState(0)
  const [result, setResult] = useState<Awaited<ReturnType<typeof loadHumanBusinessEvents>> | null>(null)
  const [loading, setLoading] = useState(false)
  const [error, setError] = useState<string | null>(null)

  const window = useMemo(() => {
    if (!timezone.trim()) return null
    try { return getPeriodWindow(new Date().toISOString(), period, timezone.trim()) }
    catch { return null }
  }, [period, timezone, refreshKey])

  async function load() {
    if (!businessId || !window) return
    setLoading(true)
    setError(null)
    const next = await loadHumanBusinessEvents(businessId, window)
    setResult(next)
    setLoading(false)
    if (next.status === 'unavailable') setError(next.error ?? 'Business activity is unavailable.')
  }

  if (businessLoading) return <AvenizeState kind="loading" title="Loading business context" description="Resolving the active business." />
  if (!businessId) return <AvenizeState kind="error" title="Business context unavailable" description="Select an accessible business before viewing its Wrapped summary." />

  const summary = result?.status === 'loaded' && window ? buildWrappedSummary(result.events, window, businessId) : null
  const moments = result?.status === 'loaded' ? buildAvenizeMoments(result.events, businessId) : []

  return <main className="mx-auto max-w-4xl space-y-6 p-4 md:p-6">
    <header>
      <p className="text-xs font-semibold uppercase tracking-widest opacity-60">Avenize intelligence</p>
      <h1 className="mt-2 text-2xl font-semibold">Business Wrapped</h1>
      <p className="mt-1 text-sm opacity-70">A source-backed view of business activity. Only verified events contribute to reported totals.</p>
    </header>
    <section className="rounded-2xl border p-4 space-y-4">
      <div className="flex flex-wrap gap-2" role="group" aria-label="Reporting period">
        {PERIODS.map(value => <button key={value} type="button" aria-pressed={period === value} onClick={() => { setPeriod(value); setResult(null) }} className={`rounded-full border px-3 py-2 text-sm capitalize ${period === value ? 'bg-current/10 font-semibold' : ''}`}>{value}</button>)}
      </div>
      <label className="block text-sm font-medium" htmlFor="wrapped-timezone">Business timezone (IANA)</label>
      <input id="wrapped-timezone" value={timezone} onChange={e => { setTimezone(e.target.value); setResult(null) }} placeholder="e.g. Africa/Lagos" className="w-full rounded-lg border p-3" autoComplete="off" />
      <p className="text-xs opacity-60">Use the timezone configured for this business. It is not inferred from your device.</p>
      {window && <p className="text-xs opacity-70">Period: {new Intl.DateTimeFormat(undefined, { dateStyle: 'medium', timeZone: timezone }).format(new Date(window.startAt))} – {new Intl.DateTimeFormat(undefined, { dateStyle: 'medium', timeZone: timezone }).format(new Date(Date.parse(window.endAt) - 1))}</p>}
      {!window && timezone.trim() && <p role="alert" className="text-sm text-red-600">Enter a valid IANA timezone, such as Africa/Lagos or Europe/London.</p>}
      <button type="button" disabled={!window || loading} onClick={() => void load()} className="rounded-lg px-4 py-2 font-medium disabled:opacity-50 border">{loading ? 'Loading…' : 'Load business story'}</button>
    </section>
    {error && <AvenizeState kind="error" title="Business activity unavailable" description={error}><button type="button" onClick={() => void load()} className="avenize-state__action">Try again</button></AvenizeState>}
    {summary && <section className="space-y-4">
      <div className="grid grid-cols-2 gap-3 md:grid-cols-4">
        <Metric label="Verified events" value={summary.verifiedEventCount} />
        <Metric label="Unverified events" value={summary.unverifiedEventCount} />
        <Metric label="People represented" value={summary.peopleCount} />
        <Metric label="Verified moments" value={moments.length} />
      </div>
      <div className="rounded-2xl border p-4">
        <h2 className="font-semibold">Evidence coverage</h2>
        <p className="mt-2 text-sm">{summary.sourceCoverage === 'verified-events-present' ? 'Verified source-backed events are available for this period.' : 'No verified events are available for this period. This does not prove that no business activity occurred.'}</p>
        {result?.truncated && <p role="status" className="mt-3 text-sm text-amber-700">The event read reached its safety limit. This summary is incomplete and must not be treated as a full-period total.</p>}
      </div>
      <div className="rounded-2xl border p-4">
        <h2 className="font-semibold">Verified activity</h2>
        {Object.entries(summary.totalsByKind).length ? <ul className="mt-3 space-y-2">{Object.entries(summary.totalsByKind).map(([kind, count]) => <li key={kind} className="flex justify-between gap-3 text-sm"><span className="capitalize">{kind.replaceAll('_', ' ')}</span><strong>{count}</strong></li>)}</ul> : <p className="mt-2 text-sm opacity-70">No verified activity to display yet.</p>}
      </div>
      <div className="rounded-2xl border p-4">
        <h2 className="font-semibold">Avenize Moments</h2>
        <p className="mt-1 text-xs opacity-60">Internal verified timeline. Nothing here is shared with customers.</p>
        {moments.length ? <ol className="mt-3 space-y-3">{moments.slice(0, 20).map(moment => <li key={moment.id} className="border-l-2 pl-3"><p className="text-sm font-medium capitalize">{moment.kind.replaceAll('_', ' ')}</p><time className="text-xs opacity-60">{new Intl.DateTimeFormat(undefined, { dateStyle: 'medium', timeStyle: 'short', timeZone: timezone }).format(new Date(moment.occurredAt))}</time></li>)}</ol> : <p className="mt-2 text-sm opacity-70">Verified moments will appear when attributable source evidence is available.</p>}
      </div>
    </section>}
  </main>
}

function Metric({ label, value }: { label: string; value: number }) {
  return <div className="rounded-2xl border p-4"><p className="text-xs opacity-60">{label}</p><p className="mt-2 text-2xl font-semibold tabular-nums">{value.toLocaleString()}</p></div>
}
