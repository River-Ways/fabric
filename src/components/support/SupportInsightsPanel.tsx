import { AlertTriangle, BarChart3, Clock, RefreshCw, Users } from 'lucide-react'
import EmptyState from '../EmptyState'
import { formatMinutes, type SupportInsights } from '../../lib/support'

interface Props {
  insights: SupportInsights | null
  loading: boolean
  error: string | null
  days: number
  onDaysChange: (days: number) => void
  onRetry: () => void
}

function pct(value: number | null): string {
  return value === null || value === undefined ? '—' : `${value}%`
}

export default function SupportInsightsPanel({ insights, loading, error, days, onDaysChange, onRetry }: Props) {
  if (loading && !insights) {
    return (
      <div className="space-y-3" aria-busy="true">
        <div className="grid gap-3 sm:grid-cols-2 lg:grid-cols-4">
          {[1, 2, 3, 4].map((i) => <div key={i} className="h-24 animate-pulse rounded-2xl bg-[var(--av-surface-3)]" />)}
        </div>
        <div className="h-64 animate-pulse rounded-2xl bg-[var(--av-surface-3)]" />
      </div>
    )
  }

  if (error && !insights) {
    return (
      <div role="alert" className="rounded-2xl bg-[var(--av-danger-soft)] p-6">
        <h2 className="font-semibold text-[var(--av-text)]">Insights could not load</h2>
        <p className="mt-1 text-sm text-[var(--av-text-secondary)]">{error}</p>
        <button type="button" onClick={onRetry} className="mt-4 inline-flex items-center gap-2 rounded-xl bg-[var(--av-primary)] px-4 py-2 text-sm font-medium text-white">
          <RefreshCw size={15} aria-hidden="true" /> Try again
        </button>
      </div>
    )
  }

  if (!insights) return null

  const total = insights.totals.total
  const trend = insights.trend.slice(-30)
  const trendMax = Math.max(1, ...trend.map((day) => Math.max(day.opened, day.resolved)))

  return (
    <div className="space-y-4">
      <div className="flex flex-wrap items-center justify-between gap-2">
        <div>
          <h2 className="text-lg font-semibold text-[var(--av-text)]">Support insights</h2>
          <p className="text-sm text-[var(--av-text-secondary)]">
            Measured from real cases, replies and SLA clocks. Empty values stay empty instead of becoming a fabricated zero.
          </p>
        </div>
        <div role="group" aria-label="Reporting period" className="flex rounded-xl border border-[var(--av-border)] p-1">
          {[7, 30, 90].map((value) => (
            <button
              key={value}
              type="button"
              onClick={() => onDaysChange(value)}
              aria-pressed={days === value}
              className={`rounded-lg px-3 py-1.5 text-xs font-medium ${
                days === value ? 'bg-[var(--av-primary)] text-white' : 'text-[var(--av-text-secondary)]'
              }`}
            >
              {value}d
            </button>
          ))}
        </div>
      </div>

      {total === 0 ? (
        <div className="rounded-2xl bg-[var(--av-surface)] shadow-[var(--av-shadow-sm)]">
          <EmptyState
            icon={BarChart3}
            title="Insights begin with the first case"
            description="Response time, resolution time, SLA compliance and team load appear here once a case exists."
            gamified
            milestone="Your first measured case"
            hint="Open one case and reply once. The first-response clock starts with that reply."
            tip="No data is invented: an empty metric stays “—” until there is a real sample."
          />
        </div>
      ) : (
        <>
          <div className="grid gap-3 sm:grid-cols-2 lg:grid-cols-4">
            {[
              { label: 'Open', value: insights.totals.open, hint: 'Not started' },
              { label: 'In progress', value: insights.totals.active, hint: 'Being worked' },
              { label: 'Waiting', value: insights.totals.waiting, hint: 'On the customer' },
              { label: 'Resolved / closed', value: insights.totals.resolved + insights.totals.closed, hint: 'Completed' },
            ].map((card) => (
              <div key={card.label} className="rounded-2xl bg-[var(--av-surface)] p-[var(--av-support-row-pad)] shadow-[var(--av-shadow-sm)]">
                <p className="text-xs font-medium uppercase tracking-wide text-[var(--av-text-muted)]">{card.label}</p>
                <p className="mt-2 text-3xl font-semibold text-[var(--av-text)]">{card.value}</p>
                <p className="mt-1 text-xs text-[var(--av-text-muted)]">{card.hint}</p>
              </div>
            ))}
          </div>

          <div className="grid gap-3 sm:grid-cols-2 lg:grid-cols-4">
            <Metric label="SLA compliance" value={pct(insights.sla.compliance_pct)} hint={`${insights.sla.met} met · ${insights.sla.breached} breached`} />
            <Metric label="Avg first response" value={formatMinutes(insights.first_response.avg_minutes)} hint={`${insights.first_response.sample} measured`} />
            <Metric label="Avg resolution" value={formatMinutes(insights.resolution.avg_minutes)} hint={`${insights.resolution.sample} resolved`} />
            <Metric
              label="Customer satisfaction"
              value={insights.csat.avg_rating === null ? '—' : `${insights.csat.avg_rating}/5`}
              hint={`${insights.csat.responses} responses`}
            />
          </div>

          <div className="grid gap-4 lg:grid-cols-2">
            <section className="rounded-2xl bg-[var(--av-surface)] p-[var(--av-support-row-pad)] shadow-[var(--av-shadow-sm)]">
              <h3 className="text-sm font-semibold text-[var(--av-text)]">Opened and resolved</h3>
              <p className="text-xs text-[var(--av-text-muted)]">Last {trend.length} days</p>
              <div className="mt-4 flex h-40 items-end gap-1" aria-hidden="true">
                {trend.map((day) => (
                  <div key={day.day} className="flex flex-1 flex-col items-center justify-end gap-0.5">
                    <div className="w-full rounded-t bg-[var(--av-primary)]" style={{ height: `${(day.opened / trendMax) * 100}%`, minHeight: day.opened ? 2 : 0 }} />
                    <div className="w-full rounded-t bg-[var(--av-success)]/70" style={{ height: `${(day.resolved / trendMax) * 100}%`, minHeight: day.resolved ? 2 : 0 }} />
                  </div>
                ))}
              </div>
              <div className="mt-2 flex items-center gap-4 text-xs text-[var(--av-text-muted)]">
                <span className="inline-flex items-center gap-1"><span className="h-2 w-2 rounded-full bg-[var(--av-primary)]" /> Opened</span>
                <span className="inline-flex items-center gap-1"><span className="h-2 w-2 rounded-full bg-[var(--av-success)]/70" /> Resolved</span>
              </div>
            </section>

            <section className="rounded-2xl bg-[var(--av-surface)] p-[var(--av-support-row-pad)] shadow-[var(--av-shadow-sm)]">
              <h3 className="inline-flex items-center gap-2 text-sm font-semibold text-[var(--av-text)]">
                <Users size={15} aria-hidden="true" /> Team workload
              </h3>
              {insights.team.length === 0 ? (
                <p className="mt-3 text-sm text-[var(--av-text-muted)]">No case is assigned yet.</p>
              ) : (
                <div className="mt-3 overflow-x-auto">
                  <table className="w-full text-left text-xs">
                    <thead>
                      <tr className="text-[var(--av-text-muted)]">
                        <th className="pb-2 font-medium">Owner</th>
                        <th className="pb-2 font-medium">Open</th>
                        <th className="pb-2 font-medium">Resolved</th>
                        <th className="pb-2 font-medium">Avg resolution</th>
                      </tr>
                    </thead>
                    <tbody>
                      {insights.team.map((member) => (
                        <tr key={member.assignee_id} className="border-t border-[var(--av-border)]">
                          <td className="py-2 text-[var(--av-text)]">{member.name}</td>
                          <td className="py-2">{member.open_cases}</td>
                          <td className="py-2">{member.resolved_cases}</td>
                          <td className="py-2">{formatMinutes(member.avg_resolution_minutes)}</td>
                        </tr>
                      ))}
                    </tbody>
                  </table>
                </div>
              )}
            </section>
          </div>

          <div className="grid gap-4 lg:grid-cols-2">
            <section className="rounded-2xl bg-[var(--av-surface)] p-[var(--av-support-row-pad)] shadow-[var(--av-shadow-sm)]">
              <h3 className="inline-flex items-center gap-2 text-sm font-semibold text-[var(--av-text)]">
                <AlertTriangle size={15} aria-hidden="true" /> SLA pressure
              </h3>
              <div className="mt-3 grid grid-cols-2 gap-3 text-sm">
                <div className="rounded-xl bg-[var(--av-surface-2)] p-3">
                  <p className="text-xs text-[var(--av-text-muted)]">First-response breaches</p>
                  <p className="mt-1 text-2xl font-semibold text-[var(--av-text)]">{insights.first_response.breaches}</p>
                </div>
                <div className="rounded-xl bg-[var(--av-surface-2)] p-3">
                  <p className="text-xs text-[var(--av-text-muted)]">Resolution breaches</p>
                  <p className="mt-1 text-2xl font-semibold text-[var(--av-text)]">{insights.sla.breached}</p>
                </div>
              </div>
            </section>

            <section className="rounded-2xl bg-[var(--av-surface)] p-[var(--av-support-row-pad)] shadow-[var(--av-shadow-sm)]">
              <h3 className="inline-flex items-center gap-2 text-sm font-semibold text-[var(--av-text)]">
                <Clock size={15} aria-hidden="true" /> Repeat customers
              </h3>
              {insights.repeat_customers.length === 0 ? (
                <p className="mt-3 text-sm text-[var(--av-text-muted)]">No customer opened more than one case in this period.</p>
              ) : (
                <ul className="mt-3 space-y-2 text-sm">
                  {insights.repeat_customers.map((customer) => (
                    <li key={customer.customer_key} className="flex items-center justify-between gap-2 border-t border-[var(--av-border)] pt-2 first:border-0 first:pt-0">
                      <span className="truncate text-[var(--av-text)]">{customer.customer_name ?? customer.customer_key}</span>
                      <span className="rounded-full bg-[var(--av-warning-soft)] px-2 py-0.5 text-xs text-[var(--av-warning)]">{customer.cases} cases</span>
                    </li>
                  ))}
                </ul>
              )}
            </section>
          </div>
        </>
      )}
    </div>
  )
}

function Metric({ label, value, hint }: { label: string; value: string; hint: string }) {
  return (
    <div className="rounded-2xl bg-[var(--av-surface)] p-[var(--av-support-row-pad)] shadow-[var(--av-shadow-sm)]">
      <p className="text-xs font-medium uppercase tracking-wide text-[var(--av-text-muted)]">{label}</p>
      <p className="mt-2 text-2xl font-semibold text-[var(--av-text)]">{value}</p>
      <p className="mt-1 text-xs text-[var(--av-text-muted)]">{hint}</p>
    </div>
  )
}
