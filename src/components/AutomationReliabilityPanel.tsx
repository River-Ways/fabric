import { formatDateTime } from '../lib/format'

export type AutomationReliability = {
  authorized: boolean
  summary?: {
    total_failed: number
    total_retried: number
    dead_lettered_count: number
    avg_retries_to_success: number
  }
  dead_lettered?: Array<{
    id: string
    automation_name: string
    error_message: string | null
    retry_count: number
    executed_at: string
    last_attempted_at: string | null
  }>
}

type Props = {
  health: AutomationReliability | null
  unavailable?: boolean
}

export function AutomationReliabilityPanel({ health, unavailable = false }: Props) {
  if (health && !health.authorized) {
    return (
      <section aria-label="Automation reliability" className="mb-6 rounded-2xl border border-[var(--av-border)] bg-[var(--av-surface)] p-4">
        <h2 className="font-semibold text-[var(--av-text)]">Automation reliability</h2>
        <p className="mt-1 text-sm text-[var(--av-text-muted)]">Your current role cannot access automation reliability for this business.</p>
      </section>
    )
  }

  if (!health || !health.summary) {
    return (
      <section aria-label="Automation reliability" className="mb-6 rounded-2xl border border-[var(--av-border)] bg-[var(--av-surface)] p-4">
        <h2 className="font-semibold text-[var(--av-text)]">Automation reliability</h2>
        <p className="mt-1 text-sm text-[var(--av-text-muted)]">
          {unavailable ? 'Reliability details are unavailable. Check the automation health service.' : 'Loading automation reliability…'}
        </p>
      </section>
    )
  }

  const { summary } = health
  const deadLettered = health.dead_lettered ?? []

  return (
    <section aria-label="Automation reliability" className="mb-6 rounded-2xl border border-[var(--av-border)] bg-[var(--av-surface)] p-4">
      <div className="mb-3 flex items-center justify-between gap-3">
        <div>
          <h2 className="font-semibold text-[var(--av-text)]">Automation reliability</h2>
          <p className="text-xs text-[var(--av-text-muted)]">All recorded runs · operational reliability, not a productivity measure</p>
        </div>
        <span className={summary.dead_lettered_count > 0 ? 'rounded-full bg-[var(--av-danger-soft)] px-2 py-1 text-xs text-[var(--av-danger)]' : 'rounded-full bg-[var(--av-success-soft)] px-2 py-1 text-xs text-[var(--av-success)]'}>
          {summary.dead_lettered_count > 0 ? 'Review required' : 'No dead letters'}
        </span>
      </div>

      <div className="grid grid-cols-2 gap-3 md:grid-cols-4">
        <Metric label="Failed runs" value={summary.total_failed} />
        <Metric label="Recovered runs" value={summary.total_retried} />
        <Metric label="Dead-lettered" value={summary.dead_lettered_count} />
        <Metric label="Avg. retries to recover" value={summary.avg_retries_to_success} />
      </div>

      <div className="mt-4 border-t border-[var(--av-border)] pt-3">
        <h3 className="text-sm font-semibold text-[var(--av-text)]">Needs operator review</h3>
        {deadLettered.length === 0 ? (
          <p className="mt-2 text-xs text-[var(--av-text-muted)]">No dead-lettered automation runs need review.</p>
        ) : (
          <ul className="mt-2 space-y-2">
            {deadLettered.map(run => (
              <li key={run.id} className="rounded-xl border border-[var(--av-border)] p-3">
                <div className="flex flex-wrap items-center justify-between gap-2">
                  <span className="text-sm font-medium text-[var(--av-text)]">{run.automation_name}</span>
                  <span className="text-xs text-[var(--av-text-muted)]">{formatDateTime(new Date(run.last_attempted_at || run.executed_at))}</span>
                </div>
                <p className="mt-1 text-xs text-[var(--av-danger)]">{run.error_message || 'No error detail recorded'}</p>
                <p className="mt-1 text-[11px] text-[var(--av-text-muted)]">{run.retry_count} retries · Requires manual review</p>
              </li>
            ))}
          </ul>
        )}
      </div>
    </section>
  )
}

function Metric({ label, value }: { label: string; value: number }) {
  return (
    <div className="rounded-xl bg-[var(--av-surface-2)] p-3">
      <p className="text-[11px] text-[var(--av-text-muted)]">{label}</p>
      <p className="mt-1 text-xl font-semibold tabular-nums text-[var(--av-text)]">{Number.isFinite(value) ? value : '—'}</p>
    </div>
  )
}
