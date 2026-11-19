import { Link } from 'react-router-dom'
import { ArrowRight, Brain, Gauge, Landmark, Repeat2, Workflow } from 'lucide-react'
import { formatCompactCurrency, formatNumber } from '../lib/format'
import type { BusinessHealth, GovernedMetric } from '../lib/businessOS'

type PrincipleKey = 'leverage' | 'capital' | 'durability' | 'simplicity' | 'recurring'

const PRINCIPLES: {
  key: PrincipleKey
  title: string
  description: string
  icon: typeof Gauge
  href: string
  metricKeys: string[]
  metricNote?: string
  empty: string
}[] = [
  {
    key: 'leverage',
    title: 'Leverage',
    description: 'Get more useful work from the people and systems already in place.',
    icon: Gauge,
    href: '/app/automations',
    metricKeys: ['task_completion_rate', 'task_overdue_count'],
    metricNote: 'Task measures are execution proxies. Automation reliability and recovery are available in Automations; output per employee or per unit of cost is not yet governed.',
    empty: 'No governed execution signal is available yet.',
  },
  {
    key: 'capital',
    title: 'Capital velocity',
    description: 'See where cash is collected, delayed, or tied up.',
    icon: Landmark,
    href: '/app/finance',
    metricKeys: ['receivables_outstanding', 'overdue_receivables_pct', 'avg_collection_period_days', 'inventory_turnover_proxy'],
    metricNote: 'Collection period is currently a payment-recording-lag proxy. Inventory movement counts distinct products sold, not turnover. Neither is a full cash conversion cycle.',
    empty: 'Capital-flow metrics are not available for this period.',
  },
  {
    key: 'durability',
    title: 'Durable business memory',
    description: 'Preserve decisions, history, and useful operating knowledge.',
    icon: Brain,
    href: '/app/memory',
    metricKeys: [],
    metricNote: 'Lessons, decisions, and event history are available. Memory coverage and decision-outcome rates are not yet measured.',
    empty: 'Business memory coverage is not yet measured.',
  },
  {
    key: 'simplicity',
    title: 'Simplicity',
    description: 'Reduce avoidable operational friction and unreliable data.',
    icon: Workflow,
    href: '/app/search',
    metricKeys: [],
    empty: 'Operational friction and manual effort are not yet measured.',
  },
  {
    key: 'recurring',
    title: 'Recurring revenue',
    description: 'Build repeatable customer revenue and manage renewals.',
    icon: Repeat2,
    href: '/app/customer-success',
    metricKeys: ['customer_recurring_revenue', 'customer_retention_rate', 'revenue_retention_rate'],
    metricNote: 'Renewal workflows are available. Recurring revenue and retention remain unmeasured until customer billing identity is reliable.',
    empty: 'Recurring customer revenue is not yet measured by a governed metric.',
  },
]

function displayName(metric: GovernedMetric): string {
  if (metric.metric_key === 'avg_collection_period_days') return 'Payment-recording lag (proxy)'
  return metric.name
}

function displayValue(metric: GovernedMetric): string {
  if (metric.current_value == null || metric.confidence === 'insufficient' || metric.confidence === 'error') {
    return metric.insufficient_note || 'Insufficient data'
  }
  if (metric.unit === 'currency') return formatCompactCurrency(metric.current_value)
  if (metric.unit === '%' || metric.unit === 'percent') return `${formatNumber(metric.current_value)}%`
  if (metric.unit === 'days' || metric.unit === 'duration_days') return `${formatNumber(metric.current_value)} days`
  if (metric.unit === 'ratio') return `${formatNumber(metric.current_value)}×`
  if (metric.unit === 'number' || metric.unit === 'count') return formatNumber(metric.current_value)
  return `${formatNumber(metric.current_value)} ${metric.unit}`
}

/**
 * Five-principles lens over the canonical metric registry.
 * This is deliberately not a composite score: unavailable measures stay
 * unavailable, and no dashboard-local business formula is introduced.
 */
export function BusinessPrinciplesPanel({
  metrics,
  health,
}: {
  metrics: GovernedMetric[]
  health: BusinessHealth | null
}) {
  const byKey = new Map(metrics.map(metric => [metric.metric_key, metric]))

  return (
    <section aria-labelledby="business-principles-title" className="mb-6">
      <div className="mb-3 flex flex-col gap-1 sm:flex-row sm:items-end sm:justify-between">
        <div>
          <h2 id="business-principles-title" className="text-lg font-semibold text-[var(--av-text)]">
            Business performance principles
          </h2>
          <p className="text-sm text-[var(--av-text-secondary)]">
            Five lenses on business performance, using governed data where it exists.
          </p>
        </div>
        <span className="text-xs text-[var(--av-text-muted)]">
          {health?.overall_score == null ? 'Overall health score unavailable' : `Business health: ${Math.round(health.overall_score)}/100`}
        </span>
      </div>
      <div className="grid grid-cols-1 gap-3 sm:grid-cols-2 xl:grid-cols-5">
        {PRINCIPLES.map(principle => {
          const Icon = principle.icon
          const available = principle.metricKeys
            .map(key => byKey.get(key))
            .filter((metric): metric is GovernedMetric => Boolean(metric))
          return (
            <article
              key={principle.key}
              data-principle={principle.key}
              className="rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] p-4"
            >
              <div className="mb-2 flex items-center gap-2">
                <Icon size={17} aria-hidden="true" className="text-[var(--av-primary)]" />
                <h3 className="text-sm font-semibold text-[var(--av-text)]">{principle.title}</h3>
              </div>
              <p className="mb-3 min-h-10 text-xs leading-5 text-[var(--av-text-secondary)]">{principle.description}</p>
              {principle.metricNote && <p className="mb-2 text-[10px] leading-4 text-[var(--av-text-muted)]">{principle.metricNote}</p>}
              {available.length ? (
                <ul className="space-y-2">
                  {available.map(metric => (
                    <li key={metric.metric_key} className="border-t border-[var(--av-border)] pt-2 first:border-0 first:pt-0">
                      <span className="block text-[11px] text-[var(--av-text-muted)]">{displayName(metric)}</span>
                      <span className="block text-sm font-semibold text-[var(--av-text)]">{displayValue(metric)}</span>
                      <span className="block text-[10px] text-[var(--av-text-muted)]">
                        {metric.confidence === 'high' ? 'High confidence' : metric.confidence === 'medium' ? 'Medium confidence' : metric.confidence === 'low' ? 'Low confidence' : 'Evidence limited'}
                      </span>
                    </li>
                  ))}
                </ul>
              ) : (
                <p className="min-h-12 text-xs text-[var(--av-text-muted)]">{principle.empty}</p>
              )}
              <Link to={principle.href} className="mt-3 inline-flex items-center gap-1 text-xs font-medium text-[var(--av-primary)] hover:underline">
                Explore <ArrowRight size={12} aria-hidden="true" />
              </Link>
            </article>
          )
        })}
      </div>
    </section>
  )
}

export default BusinessPrinciplesPanel
