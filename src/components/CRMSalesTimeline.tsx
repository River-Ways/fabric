import { CalendarDays, CircleDot, Clock3 } from 'lucide-react'
import { formatCompactCurrency, formatDate } from '../lib/format'
import { getRecentCrmDeals, type CrmSalesDeal } from '../lib/crmSalesMetrics'

type Props = {
  deals: CrmSalesDeal[]
  onSelectDeal: (dealId: string) => void
}

const stageTone: Record<CrmSalesDeal['stage'], string> = {
  hot: 'bg-[var(--av-danger-soft)] text-[var(--av-danger)]',
  active: 'bg-[var(--av-primary-soft)] text-[var(--av-primary)]',
  proposal: 'bg-[var(--av-info-soft)] text-[var(--av-info)]',
  negotiation: 'bg-[var(--av-warning-soft)] text-[var(--av-warning)]',
  won: 'bg-[var(--av-success-soft)] text-[var(--av-success)]',
  lost: 'bg-[var(--av-surface-2)] text-[var(--av-text-secondary)]',
}

export default function CRMSalesTimeline({ deals, onSelectDeal }: Props) {
  const ordered = getRecentCrmDeals(deals, deals.length)
  const grouped = ordered.reduce<Array<{ key: string; label: string; deals: CrmSalesDeal[] }>>((groups, deal) => {
    const date = new Date(deal.created_at)
    const key = `${date.getFullYear()}-${date.getMonth()}`
    const label = new Intl.DateTimeFormat(undefined, { month: 'long', year: 'numeric' }).format(date)
    const current = groups[groups.length - 1]
    if (current?.key === key) current.deals.push(deal)
    else groups.push({ key, label, deals: [deal] })
    return groups
  }, [])

  return (
    <section className="rounded-3xl border border-[var(--av-border)] bg-[var(--av-surface)] p-5 shadow-[var(--av-elevation-1)]" aria-label="Deal creation timeline">
      <div className="mb-5 flex flex-wrap items-end justify-between gap-3">
        <div>
          <div className="flex items-center gap-2 text-sm font-semibold text-[var(--av-text)]"><CalendarDays size={16} className="text-[var(--av-primary)]" /> Deal timeline</div>
          <p className="mt-1 text-xs text-[var(--av-text-secondary)]">Chronological view using each deal's recorded creation date. It does not imply a forecast close date.</p>
        </div>
        <span className="text-xs text-[var(--av-text-secondary)]">{ordered.length} {ordered.length === 1 ? 'deal' : 'deals'}</span>
      </div>

      {grouped.length === 0 ? (
        <div className="rounded-2xl border border-dashed border-[var(--av-border)] p-8 text-center text-xs text-[var(--av-text-secondary)]"><Clock3 size={18} className="mx-auto mb-2 opacity-50" />No dated deals to display yet.</div>
      ) : (
        <div className="space-y-6">
          {grouped.map(group => (
            <div key={group.key}>
              <h3 className="mb-3 text-xs font-semibold uppercase tracking-[0.12em] text-[var(--av-text-secondary)]">{group.label}</h3>
              <div className="relative ml-2 space-y-2 border-l border-[var(--av-border)] pl-5">
                {group.deals.map(deal => (
                  <button key={deal.id} type="button" onClick={() => onSelectDeal(deal.id)} className="relative flex w-full flex-wrap items-center gap-3 rounded-2xl border border-[var(--av-border)] bg-[var(--av-surface-2)] p-3 text-left transition hover:-translate-y-0.5 hover:border-[var(--av-primary)]/50">
                    <span className="absolute -left-[1.68rem] top-5 flex h-3 w-3 items-center justify-center rounded-full border-2 border-[var(--av-surface)] bg-[var(--av-primary)]"><CircleDot size={8} className="text-[var(--av-on-primary)]" /></span>
                    <span className="min-w-0 flex-1">
                      <span className="block truncate text-xs font-semibold text-[var(--av-text)]">{deal.title}</span>
                      <span className="mt-1 block truncate text-[11px] text-[var(--av-text-secondary)]">{deal.contact_name} · Created {formatDate(deal.created_at)}</span>
                    </span>
                    <span className="flex items-center gap-2">
                      <span className={`rounded-full px-2 py-1 text-[10px] font-medium capitalize ${stageTone[deal.stage]}`}>{deal.stage}</span>
                      <span className="min-w-[5.5rem] text-right text-xs font-semibold tabular-nums text-[var(--av-text)]">{formatCompactCurrency(Number(deal.value || 0))}</span>
                    </span>
                  </button>
                ))}
              </div>
            </div>
          ))}
        </div>
      )}
    </section>
  )
}
