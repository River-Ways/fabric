import { useMemo } from 'react'
import { ArrowRight, CheckCircle2, CircleDot, Clock3, Sparkles } from 'lucide-react'
import { Link } from 'react-router-dom'
import type { BusinessBrain, BusinessHealth, Recommendation, ValueLedger } from '../lib/businessOS'
import type { FunctionHomeConfig } from '../lib/functionHome'
import type { CardKind } from '../lib/roleHomeConfig'
import { Badge } from '@/components/ui/badge'
import { Card, CardContent, CardHeader, CardTitle } from '@/components/ui/card'
import { formatCompactCurrency } from '../lib/format'

interface ActionItem { id: string; title: string; to: string; tone: 'red' | 'amber' | 'blue'; detail?: string }
interface Props {
  brain: BusinessBrain | null
  health: BusinessHealth | null
  recommendations: Recommendation[]
  ledger: ValueLedger | null
  actions: ActionItem[]
  functionLabel: string
  seniorityLabel: string
  homeConfig: FunctionHomeConfig
  loading: boolean
  partial: boolean
}

/**
 * Where each function's work lives, derived from the function's own declared
 * card kinds so this never becomes a second source of truth. Revealed only by
 * the "Explore your business" disclosure — the homepage is the front door, not
 * the warehouse.
 */
const DESTINATIONS: Partial<Record<CardKind, { label: string; summary: string; to: string }>> = {
  revenue: { label: 'Revenue', summary: 'Revenue performance', to: '/app/cockpit' },
  cash: { label: 'Cash', summary: 'Cash and collections', to: '/app/finance' },
  profit: { label: 'Profit', summary: 'Profitability and leakage', to: '/app/finance' },
  pipeline: { label: 'Pipeline', summary: 'Deals, stages and conversion', to: '/app/crm' },
  customers: { label: 'Customers', summary: 'Customer relationships and follow-up', to: '/app/crm' },
  opportunities: { label: 'Opportunities', summary: 'Detected opportunities', to: '/app/intelligence' },
  risks: { label: 'Risks', summary: 'Risks and leakage', to: '/app/risks' },
  operations: { label: 'Operations', summary: 'Execution, capacity and bottlenecks', to: '/app/operations' },
  people: { label: 'People', summary: 'Team health and capacity', to: '/app/people' },
  value_ledger: { label: 'Value ledger', summary: 'Value Avenize has recorded', to: '/app/cockpit' },
  diagnoses: { label: 'Diagnoses', summary: 'What changed and why', to: '/app/intelligence' },
  campaign_performance: { label: 'Campaigns', summary: 'Campaign reach and response', to: '/app/campaigns' },
  lead_quality: { label: 'Leads', summary: 'Lead quality and conversion', to: '/app/crm' },
  receivables: { label: 'Receivables', summary: 'Collections and overdue value', to: '/app/finance' },
  attendance: { label: 'Attendance', summary: 'Attendance and availability', to: '/app/attendance' },
  leave_balance: { label: 'Leave', summary: 'Leave requests and upcoming absence', to: '/app/leave' },
  project_delivery: { label: 'Projects', summary: 'Delivery, milestones and deadlines', to: '/app/projects' },
  workload: { label: 'Workload', summary: 'Open work and delivery pressure', to: '/app/tasks' },
}

/** How many supporting signals are shown before the rest fold behind a disclosure. */
const VISIBLE_SIGNALS = 3

export default function BusinessCommandCenter({ brain, health, recommendations, ledger, actions, functionLabel, seniorityLabel, homeConfig, loading, partial }: Props) {
  /**
   * The function's own declared signals become the exploration links, so the
   * home config is the single source of truth for what this function cares
   * about. Order is the config's declared priority order.
   */
  const destinations = useMemo(() => {
    const kinds = [...homeConfig.primaryCards, ...homeConfig.secondaryCards]
    const seen = new Set<string>()
    return kinds
      .map(kind => DESTINATIONS[kind])
      .filter((entry): entry is { label: string; summary: string; to: string } => Boolean(entry))
      .filter(entry => (seen.has(entry.label) ? false : (seen.add(entry.label), true)))
  }, [homeConfig])

  /**
   * Supporting signals, most urgent first. Ordered deterministically
   * (attention before recommendation, then recency) so the same business state
   * always presents the same way — a homepage that reshuffles itself reads as
   * noise.
   */
  const signals = useMemo(() => {
    const items: Array<{ id: string; title: string; detail: string; urgent: boolean; to: string }> = []
    actions.forEach(action => items.push({
      id: `action:${action.id}`,
      title: action.title,
      detail: action.detail ?? 'Requires your attention',
      urgent: action.tone === 'red',
      to: action.to,
    }))
    recommendations.forEach((item, index) => items.push({
      id: `recommendation:${item.id || index}`,
      title: item.statement,
      detail: item.expected_impact?.description || 'From your business data',
      urgent: item.severity === 'critical',
      to: '/app/intelligence',
    }))
    return items
  }, [actions, recommendations])

  const score = health?.overall_score ?? null
  const stateLabel = health == null ? 'data unavailable' : score == null ? 'building the picture' : score >= 80 ? 'healthy' : score >= 60 ? 'needs attention' : 'at risk'
  const stateVariant = health == null ? 'outline' : score == null || score >= 80 ? 'secondary' : 'destructive'
  const needsTargets = health != null && score == null

  // Level 1 — the single most useful next action. The only element on the page
  // allowed to be visually dominant.
  const focus = signals[0] ?? null
  const focusDetail = focus?.detail
    ?? (recommendations.length > 0
      ? 'Review the evidence before committing to the next move.'
      : health != null
        ? 'Nothing needs your attention right now.'
        : 'Avenize could not confirm that everything is clear because the business health snapshot is unavailable.')

  const supporting = signals.slice(1)
  const visibleSupporting = supporting.slice(0, VISIBLE_SIGNALS)
  const hiddenSupporting = supporting.slice(VISIBLE_SIGNALS)

  // Context, second: surfaced only when it carries real recorded value.
  const recordedValue = ledger?.total_value ?? 0
  const hasValue = recordedValue > 0

  const linkClass = 'inline-flex items-center gap-1 text-xs font-medium text-[var(--av-primary)] underline-offset-4 hover:underline focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)] focus-visible:ring-offset-2'

  return (
    <section className="mb-6" aria-label={`${functionLabel} home`} aria-busy={loading}>
      <Card className="overflow-hidden rounded-2xl shadow-sm">
        <CardHeader className="p-5 sm:p-7">
          {/* Where am I — identity and business state, stated plainly. */}
          <div className="flex flex-col gap-3 sm:flex-row sm:items-start sm:justify-between">
            <div className="min-w-0">
              <p className="text-xs font-medium uppercase tracking-[0.12em] text-[var(--av-text-muted)]">
                {functionLabel}{seniorityLabel ? ` · ${seniorityLabel}` : ''}
              </p>
              <CardTitle className="mt-2 text-xl sm:text-2xl">Your business is {stateLabel}.</CardTitle>
            </div>
            <Badge variant={stateVariant} className="shrink-0" aria-label={`Business state: ${stateLabel}`}>
              <CircleDot size={12} aria-hidden="true" className="mr-1" />{stateLabel}
            </Badge>
          </div>
          {needsTargets && (
            <p className="mt-2 text-xs leading-6 text-[var(--av-text-muted)]">
              A score needs one metric with both a value and a target.{' '}
              <Link to="/app/cockpit" className="font-medium text-[var(--av-primary)] underline-offset-4 hover:underline">Set a target</Link>{' '}
              and your score appears immediately.
            </p>
          )}
        </CardHeader>

        {loading && (
          <p role="status" aria-live="polite" className="border-t border-[var(--av-border)] px-5 py-3 text-xs text-[var(--av-text-muted)] sm:px-7">
            Refreshing your business picture…
          </p>
        )}
        {partial && !loading && (
          <p role="status" className="border-t border-[var(--av-border)] px-5 py-3 text-xs text-[var(--av-warning)] sm:px-7">
            Some business data could not be loaded. Verify the underlying records before acting on this snapshot.
          </p>
        )}

        <CardContent className="border-t border-[var(--av-border)] p-5 sm:p-7">
          {/* What matters / what can I do next — one dominant focus. */}
          <h2 className="text-xs font-semibold uppercase tracking-[0.12em] text-[var(--av-text-muted)]">What matters now</h2>
          {focus ? (
            <div className="mt-3">
              <p className="text-base font-semibold leading-6 text-[var(--av-text)]">{focus.title}</p>
              <p className="mt-1 text-sm leading-6 text-[var(--av-text-muted)]">{focusDetail}</p>
              <Link
                to={focus.to}
                className="mt-4 inline-flex min-h-11 items-center gap-2 rounded-xl bg-[var(--av-primary)] px-4 text-sm font-semibold text-white hover:bg-[var(--av-primary-hover)] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)] focus-visible:ring-offset-2"
              >
                Take action <ArrowRight size={14} aria-hidden="true" />
              </Link>
            </div>
          ) : health != null ? (
            <div className="mt-3 flex items-start gap-3">
              <CheckCircle2 size={17} className="mt-0.5 shrink-0 text-[var(--av-success)]" aria-hidden="true" />
              <div>
                <p className="text-sm font-medium text-[var(--av-text)]">{focusDetail}</p>
                <p className="mt-1 text-sm leading-6 text-[var(--av-text-muted)]">
                  When something needs you, Avenize will bring it here.
                </p>
              </div>
            </div>
          ) : (
            <div className="mt-3 flex items-start gap-3">
              <CircleDot size={17} className="mt-0.5 shrink-0 text-[var(--av-text-muted)]" aria-hidden="true" />
              <div>
                <p className="text-sm font-medium text-[var(--av-text)]">{focusDetail}</p>
                <Link to="/app/cockpit" className="mt-2 inline-flex min-h-11 items-center text-sm font-medium text-[var(--av-primary)] underline-offset-4 hover:underline">
                  Review business health <ArrowRight size={14} className="ml-1" aria-hidden="true" />
                </Link>
              </div>
            </div>
          )}
        </CardContent>

        {/* Level 2 — a small number of supporting signals. */}
        {visibleSupporting.length > 0 && (
          <CardContent className="border-t border-[var(--av-border)] p-5 sm:p-7">
            <h2 className="text-xs font-semibold uppercase tracking-[0.12em] text-[var(--av-text-muted)]">Also worth knowing</h2>
            <ul className="mt-3 space-y-1">
              {visibleSupporting.map(item => (
                <li key={item.id}>
                  <SignalRow item={item} />
                </li>
              ))}
            </ul>

            {/* Level 3 — progressive revelation: the rest on request. */}
            {hiddenSupporting.length > 0 && (
              <details className="mt-2">
                <summary className="inline-flex min-h-11 cursor-pointer items-center gap-1 text-xs font-medium text-[var(--av-primary)] marker:content-none focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)] focus-visible:ring-offset-2">
                  Show {hiddenSupporting.length} more
                </summary>
                <ul className="mt-1 space-y-1">
                  {hiddenSupporting.map(item => (
                    <li key={item.id}>
                      <SignalRow item={item} />
                    </li>
                  ))}
                </ul>
              </details>
            )}
          </CardContent>
        )}

        {/* Level 4 — deep detail and context, only when asked for. */}
        <CardContent className="border-t border-[var(--av-border)] p-5 sm:p-7">
          <details>
            <summary className="inline-flex min-h-11 cursor-pointer items-center gap-1 text-xs font-medium text-[var(--av-primary)] marker:content-none focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)] focus-visible:ring-offset-2">
              Explore your business
            </summary>
            <div className="mt-3 space-y-4">
              <ul className="space-y-1">
                {destinations.map(context => (
                  <li key={context.label}>
                    <Link
                      to={context.to}
                      className="group flex min-h-11 items-center gap-3 rounded-xl px-2.5 py-2 transition-colors hover:bg-[var(--av-surface-muted)] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)] focus-visible:ring-offset-2"
                    >
                      <span className="min-w-0 flex-1">
                        <span className="block text-sm text-[var(--av-text)]">{context.label}</span>
                        <span className="block truncate text-xs text-[var(--av-text-muted)]">{context.summary}</span>
                      </span>
                      <ArrowRight size={13} className="shrink-0 text-[var(--av-text-muted)]" aria-hidden="true" />
                    </Link>
                  </li>
                ))}
              </ul>

              {hasValue && (
                <p className="text-xs leading-6 text-[var(--av-text-muted)]">
                  Avenize has recorded{' '}
                  <span className="font-semibold text-[var(--av-text)]">{formatRecordedValue(recordedValue)}</span>{' '}
                  of verified value for this business.{' '}
                  <Link to="/app/cockpit" className={linkClass}>See the ledger</Link>
                </p>
              )}

              {brain && (
                <p className="text-xs leading-6 text-[var(--av-text-muted)]">
                  {functionLabel} intelligence is connected to the next decision.{' '}
                  <Link to="/app/cockpit" className={linkClass}>{homeConfig.primaryCta.label}</Link>
                </p>
              )}
            </div>
          </details>
        </CardContent>
      </Card>
    </section>
  )
}

function SignalRow({ item }: { item: { title: string; detail: string; urgent: boolean; to: string } }) {
  return (
    <Link
      to={item.to}
      className="group flex min-h-11 items-center gap-3 rounded-xl px-2.5 py-2 transition-colors hover:bg-[var(--av-surface-muted)] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)] focus-visible:ring-offset-2"
    >
      <span className="shrink-0" aria-hidden="true">
        {item.urgent
          ? <Clock3 size={14} className="text-[var(--av-warning)]" />
          : <Sparkles size={14} className="text-[var(--av-text-muted)]" />}
      </span>
      <span className="min-w-0 flex-1">
        <span className="block truncate text-sm text-[var(--av-text)]">{item.title}</span>
        <span className="block truncate text-xs text-[var(--av-text-muted)]">{item.detail}</span>
      </span>
      <ArrowRight size={13} className="shrink-0 text-[var(--av-text-muted)]" aria-hidden="true" />
    </Link>
  )
}

/** Plain-language value, without inventing precision the ledger does not have. */
function formatRecordedValue(value: number): string {
  // Locale/currency aware: never hard-code the naira symbol in a generic surface.
  return formatCompactCurrency(value)
}
