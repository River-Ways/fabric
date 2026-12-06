import { useCallback, useEffect, useMemo, useState } from 'react'
import { ArrowRight, CalendarDays, HeartHandshake, Loader2, RefreshCw, Sparkles, Users } from 'lucide-react'
import { useAuth } from '../lib/AuthContext'
import { useActiveBusinessId } from '../lib/BusinessContext'
import {
  adaptCanonicalBusinessEvents,
  buildWrappedSummary,
  getPeriodWindow,
  type WrappedPeriod,
} from '../lib/humanBusinessLayer'
import { buildWrappedStory, type WrappedStory } from '../lib/humanBusinessNarrative'
import AvenizeState from '../components/AvenizeState'
import FeatureSuggestions from '../components/FeatureSuggestions'
import { supabase } from '../lib/supabase'
import type { CanonicalBusinessEventRow } from '../lib/humanBusinessLayer'

const PERIODS: Array<{ value: WrappedPeriod; label: string }> = [
  { value: 'weekly', label: 'This week' },
  { value: 'monthly', label: 'This month' },
  { value: 'quarterly', label: 'This quarter' },
  { value: 'yearly', label: 'This year' },
]

async function fetchPeriodEvents(businessId: string, startAt: string, endAt: string): Promise<CanonicalBusinessEventRow[]> {
  const pageSize = 1000
  const rows: CanonicalBusinessEventRow[] = []
  for (let offset = 0; ; offset += pageSize) {
    const { data, error } = await supabase
      .from('business_events')
      .select('id,business_id,event_type,occurred_at,entity_id,payload')
      .eq('business_id', businessId)
      .gte('occurred_at', startAt)
      .lt('occurred_at', endAt)
      .order('occurred_at', { ascending: true })
      .order('id', { ascending: true })
      .range(offset, offset + pageSize - 1)
    if (error) throw error
    const page = (data ?? []) as CanonicalBusinessEventRow[]
    rows.push(...page)
    if (page.length < pageSize) return rows
  }
}

function periodLabel(period: WrappedPeriod) {
  return PERIODS.find((item) => item.value === period)?.label ?? period
}

function dateRange(startAt: string, endAt: string, timezone: string) {
  const formatter = new Intl.DateTimeFormat(undefined, { dateStyle: 'medium', timeZone: timezone })
  return `${formatter.format(new Date(startAt))} – ${formatter.format(new Date(Date.parse(endAt) - 1))}`
}

export default function BusinessWrapped() {
  const { staff } = useAuth()
  const businessId = useActiveBusinessId(staff)
  const [period, setPeriod] = useState<WrappedPeriod>('weekly')
  const [timezone, setTimezone] = useState<string | null>(null)
  const [story, setStory] = useState<WrappedStory | null>(null)
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState<string | null>(null)
  const [reloadKey, setReloadKey] = useState(0)

  const load = useCallback(async () => {
    if (!businessId) {
      setLoading(false)
      setError('Choose an active business workspace to view its story.')
      return
    }
    setLoading(true)
    setError(null)
    setStory(null)
    try {
      // The business timezone is authoritative for period boundaries. Never
      // silently substitute the device timezone or assume a country default.
      const { data: business, error: businessError } = await supabase
        .from('businesses')
        .select('timezone')
        .eq('id', businessId)
        .maybeSingle()
      if (businessError) throw businessError
      const businessTimezone = typeof business?.timezone === 'string' ? business.timezone : ''
      if (!businessTimezone.trim()) {
        setTimezone(null)
        setError('Set a valid business timezone in workspace settings before generating a period recap.')
        return
      }
      setTimezone(businessTimezone)
      const window = getPeriodWindow(new Date().toISOString(), period, businessTimezone)
      const rows = await fetchPeriodEvents(businessId, window.startAt, window.endAt)
      const events = adaptCanonicalBusinessEvents(rows)
      const summary = buildWrappedSummary(events, window, businessId)
      setStory(buildWrappedStory(summary, events, businessId))
    } catch (cause) {
      console.error('Business Wrapped could not load:', cause)
      setError('The business story could not be prepared from the available records. No activity has been assumed to be zero.')
    } finally {
      setLoading(false)
    }
  }, [businessId, period, reloadKey])

  useEffect(() => { void load() }, [load])

  const range = useMemo(() => story && timezone
    ? dateRange(story.startAt, story.endAt, timezone)
    : null, [story, timezone])

  return (
    <div className="mx-auto max-w-5xl space-y-6">
      <header className="flex flex-col gap-4 sm:flex-row sm:items-end sm:justify-between">
        <div>
          <div className="mb-2 inline-flex items-center gap-2 rounded-full border border-[var(--av-border)] px-3 py-1 text-xs text-[var(--av-text-secondary)]">
            <Sparkles size={14} className="text-[var(--av-primary)]" /> Your business, in its own words
          </div>
          <h1 className="text-2xl font-semibold tracking-tight text-[var(--av-text)] sm:text-3xl">Business Wrapped</h1>
          <p className="mt-1 max-w-2xl text-sm text-[var(--av-text-secondary)]">
            A thoughtful recap of the work, people and moments recorded in your business — grounded in verified activity.
          </p>
        </div>
        <div className="flex flex-wrap items-center gap-2">
          <label htmlFor="wrapped-period" className="sr-only">Choose recap period</label>
          <select id="wrapped-period" value={period} onChange={(event) => setPeriod(event.target.value as WrappedPeriod)}
            className="min-h-10 rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] px-3 text-sm text-[var(--av-text)]">
            {PERIODS.map((item) => <option key={item.value} value={item.value}>{item.label}</option>)}
          </select>
          <button type="button" onClick={() => setReloadKey((value) => value + 1)}
            className="inline-flex min-h-10 items-center gap-2 rounded-xl border border-[var(--av-border)] px-3 text-sm text-[var(--av-text)] hover:bg-[var(--av-surface-2)]">
            <RefreshCw size={15} /> Refresh
          </button>
        </div>
      </header>

      {loading ? (
        <div className="flex min-h-56 items-center justify-center gap-3 rounded-2xl border border-[var(--av-border)] text-sm text-[var(--av-text-secondary)]">
          <Loader2 size={18} className="animate-spin" /> <span role="status" aria-live="polite">Gathering verified business moments…</span>
        </div>
      ) : error ? (
        <AvenizeState kind="error" title="Your recap is not ready" description={error}>
          <button type="button" onClick={() => setReloadKey((value) => value + 1)} className="avenize-state__action">Try again</button>
        </AvenizeState>
      ) : story ? (
        <>
          <section className="rounded-2xl border border-[var(--av-border)] bg-[var(--av-surface)] p-5 sm:p-7">
            <div className="flex flex-wrap items-center justify-between gap-2 text-xs text-[var(--av-text-muted)]">
              <span className="inline-flex items-center gap-2"><CalendarDays size={14} /> {periodLabel(period)}</span>
              <span>{range}</span>
            </div>
            <div className="mt-5 flex flex-wrap items-end justify-between gap-4">
              <div>
                <p className="text-sm text-[var(--av-text-secondary)]">Verified moments recorded</p>
                <p className="mt-1 text-5xl font-semibold tracking-tight text-[var(--av-text)] tabular-nums">
                  {story.cards[0]?.metric ?? '—'}
                </p>
              </div>
              <span className={`rounded-full px-3 py-1 text-xs ${story.confidence === 'verified-activity' ? 'bg-[var(--av-success-soft)] text-[var(--av-success)]' : 'bg-[var(--av-surface-2)] text-[var(--av-text-secondary)]'}`}>
                {story.confidence === 'verified-activity' ? 'Evidence-backed recap' : 'More activity needed'}
              </span>
            </div>
          </section>

          <section aria-label="Business recap cards" aria-live="polite" className="space-y-3">
            {story.cards.map((card, index) => (
              <article key={`${card.kind}-${index}`} className="rounded-2xl border border-[var(--av-border)] bg-[var(--av-surface)] p-5 sm:p-6">
                <div className="flex items-start gap-3">
                  <div className="mt-0.5 flex h-9 w-9 shrink-0 items-center justify-center rounded-xl bg-[var(--av-primary-soft)] text-[var(--av-primary)]">
                    {card.kind === 'people' ? <Users size={18} /> : card.kind === 'closing' ? <HeartHandshake size={18} /> : <Sparkles size={18} />}
                  </div>
                  <div className="min-w-0 flex-1">
                    <div className="flex flex-wrap items-center justify-between gap-2">
                      <h2 className="font-semibold text-[var(--av-text)]">{card.title}</h2>
                      {card.metric !== null && <span className="text-sm font-semibold tabular-nums text-[var(--av-text)]">{card.metric}</span>}
                    </div>
                    <p className="mt-1 text-sm leading-6 text-[var(--av-text-secondary)]">{card.body}</p>
                    {card.evidenceEventIds.length > 0 && (
                      <p className="mt-3 text-xs text-[var(--av-text-muted)]">{card.evidenceEventIds.length} supporting record(s)</p>
                    )}
                  </div>
                </div>
              </article>
            ))}
          </section>

          <p className="text-xs leading-5 text-[var(--av-text-muted)]">
            This recap reflects verified records available in Avenize for this business and period. It is not a complete statement of business performance. Missing integrations or unrecorded work may not appear. Sharing is not enabled from this view.
          </p>
        </>
      ) : null}
      <FeatureSuggestions suggestions={[
        { label: 'Activity timeline', path: '/app/activity', description: 'Review recent recorded business activity' },
        { label: 'Reports', path: '/app/reports', description: 'Explore operational and financial reports' },
        { label: 'Projects', path: '/app/projects', description: 'Keep milestones and delivery records current' },
      ]} />
    </div>
  )
}
