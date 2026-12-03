import { ArrowRight, BarChart3, CalendarClock, CircleDollarSign, Sparkles, Target, TrendingUp, Users } from 'lucide-react'
import { formatCompactCurrency, formatCurrency, formatDate } from '../lib/format'
import { getCrmSalesMetrics, getRecentCrmDeals, type CrmSalesDeal } from '../lib/crmSalesMetrics'

type Props = {
  deals: CrmSalesDeal[]
  contactsCount: number
  onOpenDeals: () => void
  onOpenPipeline: () => void
}

const askSarah = (question: string) => {
  window.location.assign(`/app/ask?q=${encodeURIComponent(question)}`)
}

export default function CRMSalesOverview({ deals, contactsCount, onOpenDeals, onOpenPipeline }: Props) {
  const metrics = getCrmSalesMetrics(deals)
  const recentDeals = getRecentCrmDeals(deals, 5)
  const maxStageValue = Math.max(1, ...metrics.stages.map(stage => stage.value))
  const openStageValue = metrics.stages
    .filter(stage => stage.key !== 'won' && stage.key !== 'lost')
    .reduce((sum, stage) => sum + stage.value, 0)

  return (
    <section className="mb-6 space-y-5" aria-label="Sales overview">
      <div className="flex flex-wrap items-end justify-between gap-3">
        <div>
          <div className="flex items-center gap-2 text-sm font-semibold text-[var(--av-text)]">
            <BarChart3 size={16} className="text-[var(--av-primary)]" />
            Sales overview
          </div>
          <p className="mt-1 text-xs text-[var(--av-text-secondary)]">
            A live view of {metrics.totalDeals} deals and {contactsCount} contacts in this workspace.
          </p>
        </div>
        <button type="button" onClick={() => askSarah('Give me a concise sales briefing using my current CRM data. Summarize open pipeline, weighted forecast, closed-won revenue, conversion evidence and the deals that most need attention. Do not change records or contact customers.')} className="inline-flex items-center gap-2 rounded-xl bg-[var(--av-primary)] px-3.5 py-2.5 text-xs font-semibold text-[var(--av-on-primary)] transition hover:brightness-110">
          <Sparkles size={14} /> Ask Sarah <ArrowRight size={13} />
        </button>
      </div>

      <div className="grid grid-cols-2 gap-3 xl:grid-cols-4">
        <Metric icon={<CircleDollarSign size={17} />} label="Open pipeline" value={formatCompactCurrency(metrics.openPipeline)} detail={`${metrics.openCount} active opportunities`} />
        <Metric icon={<TrendingUp size={17} />} label="Weighted forecast" value={formatCompactCurrency(metrics.weightedPipeline)} detail="Value × recorded deal probability" />
        <Metric icon={<Target size={17} />} label="Won revenue" value={formatCompactCurrency(metrics.wonRevenue)} detail={`${metrics.wonCount} closed-won deals`} />
        <Metric icon={<Users size={17} />} label="Win rate" value={metrics.winRate === null ? '—' : `${Math.round(metrics.winRate)}%`} detail={metrics.closedCount ? `${metrics.wonCount} won · ${metrics.lostCount} lost` : 'Available after the first closed deal'} />
      </div>

      <div className="grid gap-4 xl:grid-cols-[1.1fr_.9fr]">
        <div className="rounded-3xl border border-[var(--av-border)] bg-[var(--av-surface)] p-5 shadow-[var(--av-elevation-1)]">
          <div className="mb-4 flex items-start justify-between gap-3">
            <div>
              <h3 className="text-sm font-semibold text-[var(--av-text)]">Pipeline by stage</h3>
              <p className="mt-1 text-xs text-[var(--av-text-secondary)]">Actual deal values grouped by their current stage.</p>
            </div>
            <button type="button" onClick={onOpenPipeline} className="text-xs font-medium text-[var(--av-primary)] hover:underline">Open pipeline</button>
          </div>
          <div className="mb-4 flex h-2.5 overflow-hidden rounded-full bg-[var(--av-surface-2)]" aria-label="Open pipeline stage distribution">
            {metrics.stages.filter(stage => stage.key !== 'won' && stage.key !== 'lost').map(stage => (
              <div key={stage.key} title={`${stage.label}: ${formatCurrency(stage.value)}`} style={{ width: openStageValue ? `${stage.value / openStageValue * 100}%` : '0%' }} className={stage.key === 'hot' ? 'bg-[var(--av-danger)]' : stage.key === 'active' ? 'bg-[var(--av-primary)]' : stage.key === 'proposal' ? 'bg-[var(--av-info)]' : 'bg-[var(--av-warning)]'} />
            ))}
          </div>
          <div className="space-y-3">
            {metrics.stages.map(stage => (
              <div key={stage.key} className="grid grid-cols-[minmax(0,1fr)_auto] items-center gap-3">
                <div className="min-w-0">
                  <div className="mb-1 flex items-center justify-between gap-2 text-xs">
                    <span className="font-medium text-[var(--av-text)]">{stage.label}</span>
                    <span className="text-[var(--av-text-secondary)]">{stage.count} {stage.count === 1 ? 'deal' : 'deals'}</span>
                  </div>
                  <div className="h-1.5 overflow-hidden rounded-full bg-[var(--av-surface-2)]">
                    <div className="h-full rounded-full bg-[var(--av-primary)] transition-[width] duration-500" style={{ width: `${stage.value / maxStageValue * 100}%` }} />
                  </div>
                </div>
                <span className="min-w-[6.5rem] text-right text-xs font-semibold tabular-nums text-[var(--av-text)]">{formatCompactCurrency(stage.value)}</span>
              </div>
            ))}
          </div>
          {metrics.totalDeals === 0 && <p className="mt-4 rounded-xl border border-dashed border-[var(--av-border)] p-4 text-center text-xs text-[var(--av-text-secondary)]">Your stage breakdown will appear when your first deal is added.</p>}
        </div>

        <div className="rounded-3xl border border-[var(--av-border)] bg-[var(--av-surface)] p-5 shadow-[var(--av-elevation-1)]">
          <div className="mb-4 flex items-start justify-between gap-3">
            <div>
              <h3 className="text-sm font-semibold text-[var(--av-text)]">Recently created deals</h3>
              <p className="mt-1 text-xs text-[var(--av-text-secondary)]">Ordered by the record creation date.</p>
            </div>
            <button type="button" onClick={onOpenDeals} className="text-xs font-medium text-[var(--av-primary)] hover:underline">All deals</button>
          </div>
          {recentDeals.length ? <div className="space-y-1">
            {recentDeals.map(deal => (
              <div key={deal.id} className="flex items-center gap-3 rounded-xl px-2 py-3 transition hover:bg-[var(--av-surface-2)]">
                <div className="flex h-9 w-9 shrink-0 items-center justify-center rounded-xl bg-[var(--av-primary-soft)] text-[var(--av-primary)]"><CalendarClock size={16} /></div>
                <div className="min-w-0 flex-1">
                  <div className="truncate text-xs font-semibold text-[var(--av-text)]">{deal.title}</div>
                  <div className="truncate text-[11px] text-[var(--av-text-secondary)]">{deal.contact_name} · {formatDate(deal.created_at)}</div>
                </div>
                <div className="shrink-0 text-right">
                  <div className="text-xs font-semibold tabular-nums text-[var(--av-text)]">{formatCompactCurrency(Number(deal.value || 0))}</div>
                  <div className="text-[10px] capitalize text-[var(--av-text-secondary)]">{deal.stage}</div>
                </div>
              </div>
            ))}
          </div> : <div className="rounded-2xl border border-dashed border-[var(--av-border)] p-6 text-center text-xs text-[var(--av-text-secondary)]">No deal activity to show yet. Create a deal to start building your sales history.</div>}
        </div>
      </div>
    </section>
  )
}

function Metric({ icon, label, value, detail }: { icon: React.ReactNode; label: string; value: string; detail: string }) {
  return (
    <div className="rounded-2xl border border-[var(--av-border)] bg-[var(--av-surface)] p-4 shadow-[var(--av-elevation-1)]">
      <div className="mb-3 flex h-8 w-8 items-center justify-center rounded-xl bg-[var(--av-primary-soft)] text-[var(--av-primary)]">{icon}</div>
      <div className="text-[11px] text-[var(--av-text-secondary)]">{label}</div>
      <div className="mt-1 truncate text-xl font-bold tabular-nums text-[var(--av-text)]">{value}</div>
      <div className="mt-1 text-[10px] leading-4 text-[var(--av-text-secondary)]">{detail}</div>
    </div>
  )
}
