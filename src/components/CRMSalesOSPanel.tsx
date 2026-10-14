import { ArrowRight, Brain, CheckCircle2, Clock3, MessageCircle, Radar, ShieldCheck, Sparkles, UserRound } from 'lucide-react'
import { formatCurrency } from '../lib/format'
import { useCallback, useEffect, useRef, useState } from 'react'
import { supabase } from '../lib/supabase'
import { useBusiness } from '../lib/BusinessContext'
import { useAuth } from '../lib/AuthContext'

type Signal = {
  deal_id: string
  deal_title: string
  contact_name?: string | null
  stage?: string | null
  value?: number | null
  days_since_activity?: number | null
  cold_flag?: boolean | null
  cold_reason?: string | null
  call_score?: number | null
}

type ForecastIssue = {
  deal_id: string
  deal_title: string
  discrepancy_type: string
  discrepancy_reason: string
}

const askSarah = (question: string) => {
  window.location.assign(`/app/ask?q=${encodeURIComponent(question)}`)
}

export default function CRMSalesOSPanel() {
  const { activeBusinessId } = useBusiness()
  const { staff } = useAuth()
  const businessId = activeBusinessId ?? staff?.business_id ?? null
  const [signals, setSignals] = useState<Signal[]>([])
  const [issues, setIssues] = useState<ForecastIssue[]>([])
  const [loading, setLoading] = useState(true)
  const [loadError, setLoadError] = useState(false)
  const requestId = useRef(0)

  const load = useCallback(async () => {
    const currentRequest = ++requestId.current
    if (!businessId) {
      setSignals([])
      setIssues([])
      setLoadError(false)
      setLoading(false)
      return
    }
    // Do not leave the previous tenant's sales context visible during a switch.
    setSignals([])
    setIssues([])
    setLoading(true)
    setLoadError(false)
    try {
      const [signalsResult, issuesResult] = await Promise.all([
        supabase
          .from('smart_call_list')
          .select('deal_id,deal_title,contact_name,stage,value,days_since_activity,cold_flag,cold_reason,call_score')
          .eq('business_id', businessId)
          .order('call_score', { ascending: false })
          .limit(5),
        supabase
          .from('forecast_integrity')
          .select('deal_id,deal_title,discrepancy_type,discrepancy_reason')
          .eq('business_id', activeBusinessId)
          .limit(5),
      ])
      const failed = [signalsResult.error, issuesResult.error].filter(Boolean)
      if (failed.length) throw new Error(failed.map(error => error?.message).join('; '))
      if (currentRequest !== requestId.current) return
      setSignals((signalsResult.data ?? []) as Signal[])
      setIssues((issuesResult.data ?? []) as ForecastIssue[])
    } catch (error) {
      if (currentRequest !== requestId.current) return
      console.error('[CRMSalesOSPanel] Failed to load CRM sales signals', error)
      setLoadError(true)
      setSignals([])
      setIssues([])
    } finally {
      if (currentRequest === requestId.current) setLoading(false)
    }
  }, [businessId])

  useEffect(() => { void load() }, [load])

  const coldCount = signals.filter(signal => signal.cold_flag).length

  return (
    <section className="mb-6 overflow-hidden rounded-3xl border border-[var(--av-border)] bg-[var(--av-surface)] shadow-[var(--av-elevation-1)]">
      <div className="border-b border-[var(--av-border)] px-5 py-4">
        <div className="flex flex-wrap items-center justify-between gap-3">
          <div>
            <div className="flex items-center gap-2 text-sm font-semibold text-[var(--av-text)]">
              <Sparkles size={16} className="text-[var(--av-primary)]" />
              CRM Sales OS
            </div>
            <p className="mt-1 max-w-3xl text-xs leading-5 text-[var(--av-text-secondary)]">
              The CRM does more than store deals: it watches for stalled revenue, keeps customer context together,
              prepares follow-ups and keeps AI actions inside Avenize's permission and approval boundaries.
            </p>
          </div>
          <div className="inline-flex items-center gap-2 rounded-full bg-[var(--av-success-soft)] px-3 py-1.5 text-[11px] font-medium text-[var(--av-success)]">
            <ShieldCheck size={13} />
            Evidence-first
          </div>
        </div>
      </div>

      {loadError && <div role="status" className="border-b border-[var(--av-border)] bg-[var(--av-warning-soft)]/30 px-5 py-3 text-sm text-[var(--av-text)]">Sales signals are temporarily unavailable. You can continue using your CRM.</div>}
      <div className="grid gap-3 border-b border-[var(--av-border)] p-5 sm:grid-cols-2 lg:grid-cols-4">
        <Metric icon={<Radar size={16} />} label="Deals needing attention" value={loading ? '—' : signals.length} detail={coldCount ? `${coldCount} currently cold` : 'No cold deals in the current signal set'} />
        <Metric icon={<Clock3 size={16} />} label="Stalled revenue" value={loading ? '—' : coldCount} detail="Open deals with extended inactivity" />
        <Metric icon={<CheckCircle2 size={16} />} label="Forecast checks" value={loading ? '—' : issues.length} detail={issues.length ? 'Review evidence before relying on forecast' : 'No integrity issues found'} />
        <Metric icon={<UserRound size={16} />} label="AI + human handoff" value="Ready" detail="Sarah can prepare; people remain the decision makers" />
      </div>

      <div className="grid gap-4 p-5 lg:grid-cols-[1.2fr_.8fr]">
        <div>
          <div className="mb-3 flex items-center justify-between gap-3">
            <div>
              <h3 className="text-sm font-semibold text-[var(--av-text)]">Revenue radar</h3>
              <p className="text-[11px] text-[var(--av-text-secondary)]">Real pipeline evidence, not an AI guess.</p>
            </div>
            <button type="button" onClick={() => askSarah('Review my CRM revenue radar. Identify the open deals with the strongest evidence of needing attention, explain each signal, and prepare the next actions without executing them.')} className="inline-flex items-center gap-1 rounded-lg bg-[var(--av-primary)] px-3 py-2 text-[11px] font-medium text-white">
              Ask Sarah <ArrowRight size={13} />
            </button>
          </div>
          <div className="space-y-2">
            {signals.length === 0 ? (
              <Empty text="No open-deal signals are available yet. Create or update deals and Avenize will build the radar from live CRM data." />
            ) : signals.map(signal => (
              <div key={signal.deal_id} className="flex items-center gap-3 rounded-2xl border border-[var(--av-border)] bg-[var(--av-surface-2)] p-3">
                <div className="flex h-9 w-9 shrink-0 items-center justify-center rounded-xl bg-[var(--av-danger-soft)] text-[var(--av-danger)]"><Radar size={16} /></div>
                <div className="min-w-0 flex-1">
                  <div className="truncate text-sm font-medium text-[var(--av-text)]">{signal.contact_name || 'Unlinked contact'}</div>
                  <div className="truncate text-xs text-[var(--av-text-secondary)]">{signal.deal_title} · {signal.stage || 'Open'} · {signal.days_since_activity ?? 0}d since activity</div>
                  {signal.cold_reason && <div className="mt-1 truncate text-[11px] text-[var(--av-warning)]">{signal.cold_reason}</div>}
                </div>
                <div className="text-right">
                  <div className="text-sm font-bold text-[var(--av-text)]">{formatCurrency(signal.value ?? 0)}</div>
                  <div className="text-[10px] text-[var(--av-text-secondary)]">priority {signal.call_score ?? 0}</div>
                </div>
              </div>
            ))}
          </div>
        </div>

        <div>
          <h3 className="mb-1 text-sm font-semibold text-[var(--av-text)]">Sales actions</h3>
          <p className="mb-3 text-[11px] text-[var(--av-text-secondary)]">Deskcomm-inspired workflows, adapted to Avenize's wider business context.</p>
          <div className="space-y-2">
            <Action title="Recover stalled revenue" description="Find quiet deals and prepare evidence-backed next moves." icon={<Radar size={16} />} question="Review my CRM for stalled revenue. Identify the open deals that need attention, explain the evidence for each, and prepare the next action to consider." />
            <Action title="Prepare follow-ups" description="Combine pipeline, activity, invoices and meetings into one follow-up list." icon={<MessageCircle size={16} />} question="Prepare my CRM follow-up list. Prioritize customers and deals that need follow-up using live pipeline, activity, invoice and meeting context. Do not send anything without my approval." />
            <Action title="Brief me on a customer" description="Assemble commercial, financial and delivery context before I act." icon={<Brain size={16} />} question="Give me a customer relationship briefing from my CRM. Include open deals, pipeline value, recent activity, invoices, payments, projects and evidence-backed risks." />
          </div>
        </div>
      </div>

      {issues.length > 0 && (
        <div className="border-t border-[var(--av-border)] bg-[var(--av-warning-soft)]/30 px-5 py-4">
          <div className="mb-2 flex items-center gap-2 text-sm font-semibold text-[var(--av-text)]"><ShieldCheck size={15} /> Forecast integrity</div>
          <div className="grid gap-2 md:grid-cols-2">
            {issues.map(issue => (
              <div key={`${issue.deal_id}-${issue.discrepancy_type}`} className="rounded-xl bg-[var(--av-surface)] p-3">
                <div className="text-xs font-medium text-[var(--av-text)]">{issue.deal_title}</div>
                <div className="mt-1 text-[11px] leading-4 text-[var(--av-text-secondary)]">{issue.discrepancy_reason}</div>
              </div>
            ))}
          </div>
        </div>
      )}
    </section>
  )
}

function Metric({ icon, label, value, detail }: { icon: React.ReactNode; label: string; value: string | number; detail: string }) {
  return (
    <div className="rounded-2xl border border-[var(--av-border)] bg-[var(--av-surface-2)] p-3">
      <div className="mb-2 flex h-8 w-8 items-center justify-center rounded-xl bg-[var(--av-primary-soft)] text-[var(--av-primary)]">{icon}</div>
      <div className="text-[11px] text-[var(--av-text-secondary)]">{label}</div>
      <div className="mt-0.5 text-xl font-bold text-[var(--av-text)]">{value}</div>
      <div className="mt-1 line-clamp-2 text-[10px] leading-4 text-[var(--av-text-secondary)]">{detail}</div>
    </div>
  )
}

function Action({ title, description, icon, question }: { title: string; description: string; icon: React.ReactNode; question: string }) {
  return (
    <button type="button" onClick={() => askSarah(question)} className="group flex w-full items-center gap-3 rounded-2xl border border-[var(--av-border)] bg-[var(--av-surface-2)] p-3 text-left transition hover:-translate-y-0.5 hover:border-[var(--av-primary)]/40">
      <div className="flex h-9 w-9 shrink-0 items-center justify-center rounded-xl bg-[var(--av-primary-soft)] text-[var(--av-primary)]">{icon}</div>
      <div className="min-w-0 flex-1">
        <div className="text-xs font-semibold text-[var(--av-text)]">{title}</div>
        <div className="mt-0.5 text-[11px] leading-4 text-[var(--av-text-secondary)]">{description}</div>
      </div>
      <ArrowRight size={14} className="shrink-0 text-[var(--av-text-tertiary)] transition group-hover:translate-x-0.5" />
    </button>
  )
}

function Empty({ text }: { text: string }) {
  return <div className="rounded-2xl border border-dashed border-[var(--av-border)] p-5 text-center text-xs leading-5 text-[var(--av-text-secondary)]"><Clock3 size={17} className="mx-auto mb-2 opacity-50" />{text}</div>
}
