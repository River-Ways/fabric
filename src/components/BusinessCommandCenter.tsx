import { useEffect, useMemo, useState } from 'react'
import { ArrowRight, Brain, CheckCircle2, CircleDot, Clock3, Compass, Loader2, Sparkles, TriangleAlert } from 'lucide-react'
import { Link } from 'react-router-dom'
import type { BusinessBrain, BusinessHealth, Recommendation, ValueLedger } from '../lib/businessOS'
import type { BusinessFunction, FunctionHomeConfig } from '../lib/functionHome'
import { deriveCommandCenterState, type CommandCenterStatus, type EvidenceCounts } from '../lib/commandCenterState'
import { Badge } from '@/components/ui/badge'
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from '@/components/ui/card'
import { Tabs, TabsContent, TabsList, TabsTrigger } from '@/components/ui/tabs'

interface ActionItem { id: string; title: string; to: string; tone: 'red' | 'amber' | 'blue'; detail?: string }
interface Props {
  brain: BusinessBrain | null
  health: BusinessHealth | null
  recommendations: Recommendation[]
  ledger: ValueLedger | null
  actions: ActionItem[]
  functionLabel: string
  seniorityLabel: string
  businessFunction: BusinessFunction
  homeConfig: FunctionHomeConfig
  /** Evidence counts for the business, or null while still loading. */
  counts: EvidenceCounts | null
  /** First load in flight. */
  loading?: boolean
  /** A load genuinely failed. Distinct from an empty result. */
  failed?: boolean
}

type Context = { label: string; summary: string; to: string }

const CONTEXTS: Record<BusinessFunction, Context[]> = {
  general: [
    { label: 'Business', summary: 'Whole-business operating view', to: '/app' },
    { label: 'Revenue', summary: 'Revenue and pipeline decisions', to: '/app/crm' },
    { label: 'Cash', summary: 'Cash, collections and profitability', to: '/app/finance' },
    { label: 'Operations', summary: 'Execution, workload and delivery', to: '/app/operations' },
    { label: 'People', summary: 'People, ownership and follow-through', to: '/app/people' },
    { label: 'Customer', summary: 'Customer, demand and relationship flow', to: '/app/crm' },
  ],
  marketing: [
    { label: 'Campaigns', summary: 'Campaign reach, response and momentum', to: '/app/campaigns' },
    { label: 'Leads', summary: 'Lead quality and conversion', to: '/app/crm' },
    { label: 'Pipeline', summary: 'Marketing contribution to revenue', to: '/app/crm' },
    { label: 'Customers', summary: 'Demand, relationships and retention', to: '/app/crm' },
  ],
  sales: [
    { label: 'Pipeline', summary: 'Deals, stages and conversion', to: '/app/crm' },
    { label: 'Revenue', summary: 'Revenue performance and velocity', to: '/app/crm' },
    { label: 'Customers', summary: 'Customer relationships and follow-up', to: '/app/crm' },
    { label: 'Quotes', summary: 'Quotes, acceptance and order flow', to: '/app/crm' },
  ],
  finance: [
    { label: 'Cash', summary: 'Cash position and movement', to: '/app/finance' },
    { label: 'Receivables', summary: 'Collections and overdue value', to: '/app/finance' },
    { label: 'Profit', summary: 'Profitability and leakage', to: '/app/finance' },
    { label: 'Payments', summary: 'Payments, invoices and exceptions', to: '/app/finance' },
  ],
  hr: [
    { label: 'People', summary: 'Team health and capacity', to: '/app/people' },
    { label: 'Attendance', summary: 'Attendance and availability', to: '/app/people' },
    { label: 'Leave', summary: 'Leave requests and upcoming absence', to: '/app/people' },
    { label: 'Workload', summary: 'People ownership and follow-through', to: '/app/tasks' },
  ],
  operations: [
    { label: 'Operations', summary: 'Execution, capacity and bottlenecks', to: '/app/operations' },
    { label: 'Inventory', summary: 'Stock, suppliers and orders', to: '/app/inventory' },
    { label: 'Workload', summary: 'Open work and delivery pressure', to: '/app/tasks' },
    { label: 'Cost', summary: 'Operational cost and leakage', to: '/app/finance' },
  ],
  projects: [
    { label: 'Projects', summary: 'Delivery, milestones and deadlines', to: '/app/projects' },
    { label: 'Workload', summary: 'Team capacity and open work', to: '/app/tasks' },
    { label: 'Blocked', summary: 'Bottlenecks and dependencies', to: '/app/projects' },
    { label: 'Margin', summary: 'Delivery economics and value', to: '/app/finance' },
  ],
}

const STATUS_ICON: Record<CommandCenterStatus, typeof CircleDot> = {
  loading: Loader2,
  error: TriangleAlert,
  insufficient_evidence: Sparkles,
  building_picture: Sparkles,
  attention_required: Sparkles,
  action_available: CheckCircle2,
  ready: CircleDot,
}

const STATUS_VARIANT: Record<CommandCenterStatus, 'secondary' | 'destructive' | 'outline'> = {
  loading: 'outline',
  error: 'destructive',
  insufficient_evidence: 'outline',
  building_picture: 'outline',
  attention_required: 'destructive',
  action_available: 'secondary',
  ready: 'secondary',
}

export default function BusinessCommandCenter({
  brain,
  health,
  recommendations,
  ledger: _ledger,
  actions,
  functionLabel,
  seniorityLabel,
  businessFunction,
  homeConfig,
  counts,
  loading = false,
  failed = false,
}: Props) {
  const contexts = CONTEXTS[businessFunction] ?? CONTEXTS.general
  const [context, setContext] = useState(contexts[0])
  const [expandedEvidence, setExpandedEvidence] = useState(false)

  useEffect(() => {
    if (!contexts.some(item => item.label === context.label)) setContext(contexts[0])
  }, [businessFunction])

  useEffect(() => { setExpandedEvidence(false) }, [businessFunction])

  const work = useMemo(() => {
    const items: Array<{ id: string; title: string; detail: string; state: 'needs' | 'ready' | 'watch'; to: string }> = []
    actions.slice(0, 4).forEach(action => items.push({ id: `action:${action.id}`, title: action.title, detail: action.detail ?? 'Requires your attention', state: action.tone === 'red' ? 'needs' : 'watch', to: action.to }))
    recommendations.slice(0, Math.max(0, 4 - items.length)).forEach((item, index) => items.push({ id: `recommendation:${item.id || index}`, title: item.statement, detail: item.expected_impact?.description || 'Verified recommendation from your business data', state: item.severity === 'critical' ? 'needs' : 'ready', to: '/app/intelligence' }))
    return items
  }, [actions, recommendations])

  const model = useMemo(() => deriveCommandCenterState({
    loading,
    failed,
    attentionCount: actions.length,
    recommendationCount: recommendations.length,
    healthScore: health?.overall_score ?? null,
    counts: counts ?? {},
  }), [loading, failed, actions.length, recommendations.length, health?.overall_score, counts])

  const StateIcon = STATUS_ICON[model.status]
  const objectiveText = brain
    ? `${functionLabel} intelligence is connected to the next decision.`
    : `${functionLabel} intelligence is being assembled from your business data.`
  const linkClass = 'inline-flex h-8 items-center gap-1 text-xs font-medium text-[var(--av-primary)] underline-offset-4 hover:underline focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)] focus-visible:ring-offset-2'

  return (
    <section className="mb-8" aria-label={`${functionLabel} command center`}>
      <Card className="overflow-hidden rounded-2xl shadow-sm">
        <CardHeader className="gap-5 border-b border-[var(--av-border)] p-5 sm:p-7">
          <div className="flex flex-col gap-4 lg:flex-row lg:items-end lg:justify-between">
            <div className="min-w-0">
              <div className="flex items-center gap-2 text-xs font-medium uppercase tracking-[0.12em] text-[var(--av-text-muted)]"><Compass size={14} aria-hidden="true" />{functionLabel} command center</div>
              <CardTitle className="mt-2 text-xl sm:text-2xl">What matters now</CardTitle>
              <CardDescription className="mt-2 max-w-2xl text-sm leading-6">{functionLabel}{seniorityLabel ? ` · ${seniorityLabel}` : ''}. {objectiveText}</CardDescription>
            </div>
            <div className="flex shrink-0 items-center gap-2 text-xs text-[var(--av-text-muted)]" aria-label={`Business state: ${model.stateLabel}`}>
              <StateIcon size={13} aria-hidden="true" className={model.status === 'loading' ? 'animate-spin' : undefined} />
              <span>Your live state</span>
              <Badge variant={STATUS_VARIANT[model.status]}>{model.stateLabel}</Badge>
            </div>
          </div>
          <Tabs value={context.label} onValueChange={value => { const next = contexts.find(item => item.label === value); if (next) setContext(next) }}>
            <TabsList className="max-w-full overflow-x-auto">
              {contexts.map(item => <TabsTrigger key={item.label} value={item.label}>{item.label}</TabsTrigger>)}
            </TabsList>
            <TabsContent value={context.label} className="mt-0 text-xs text-[var(--av-text-muted)]">{context.summary}</TabsContent>
          </Tabs>
        </CardHeader>

        <div className="grid lg:grid-cols-[1.1fr_0.9fr]">
          <CardContent className="border-b border-[var(--av-border)] p-5 sm:p-7 lg:border-b-0 lg:border-r">
            <div className="mb-4 flex items-center justify-between gap-4">
              <div className="flex min-w-0 items-center gap-2"><Brain size={17} aria-hidden="true" className="shrink-0 text-[var(--av-primary)]" /><h3 className="font-semibold text-[var(--av-text)]">Your Avenize work</h3></div>
              <Link to="/app/ask" className={linkClass}>Ask Sarah <ArrowRight size={12} aria-hidden="true" /></Link>
            </div>
            {work.length === 0 ? (
              <div className="rounded-xl border border-dashed border-[var(--av-border)] p-5" data-testid="cc-no-work">
                <div className="flex items-start gap-3"><Sparkles size={17} className="mt-0.5 shrink-0 text-[var(--av-primary)]" aria-hidden="true" /><div>
                  <p className="text-sm font-medium text-[var(--av-text)]">Nothing is waiting on you right now.</p>
                  <p className="mt-1 text-sm leading-6 text-[var(--av-text-muted)]">No approvals or overdue work are assigned to you. Avenize will list them here the moment one appears.</p>
                </div></div>
              </div>
            ) : (
              <div className="space-y-2">
                {work.map(item => (
                  <Link key={item.id} to={item.to} className="group flex min-h-12 items-center gap-3 rounded-xl border border-[var(--av-border)] px-3.5 py-3 transition-colors hover:bg-[var(--av-surface-muted)] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)] focus-visible:ring-offset-2">
                    <span className="flex h-8 w-8 shrink-0 items-center justify-center rounded-full bg-[var(--av-surface-muted)]" aria-hidden="true">{item.state === 'ready' ? <CheckCircle2 size={15} /> : item.state === 'needs' ? <Sparkles size={14} /> : <Clock3 size={14} />}</span>
                    <span className="min-w-0 flex-1"><span className="block truncate text-sm font-medium text-[var(--av-text)]">{item.title}</span><span className="mt-0.5 block truncate text-xs text-[var(--av-text-muted)]">{item.detail}</span></span>
                    <span className="text-xs font-medium text-[var(--av-primary)] opacity-0 transition-opacity group-hover:opacity-100 group-focus-visible:opacity-100">Open</span>
                  </Link>
                ))}
              </div>
            )}
          </CardContent>

          <CardContent className="p-5 sm:p-7">
            <div className="mb-4 flex items-center justify-between gap-4">
              <div className="flex items-center gap-2"><Compass size={17} aria-hidden="true" className="text-[var(--av-primary)]" /><h3 className="font-semibold text-[var(--av-text)]">Decision path</h3></div>
            </div>

            {/* Keyed on status so the state-change motion runs when the business
                state actually changes, not on every render. */}
            <div key={model.status} className="av-state-change space-y-4" data-testid="cc-state" data-state={model.status}>
              <p className="text-sm leading-6 text-[var(--av-text)]" data-testid="cc-summary">{model.summary}</p>

              {model.knows.length > 0 && (
                <div data-testid="cc-knows">
                  <p className="text-xs font-medium uppercase tracking-[0.08em] text-[var(--av-text-muted)]">What Avenize knows</p>
                  <ul className="mt-1.5 space-y-1">
                    {model.knows.map(item => <li key={item} className="text-sm text-[var(--av-text)]">{item}</li>)}
                  </ul>
                </div>
              )}

              {model.gaps.length > 0 && (
                <div data-testid="cc-gaps">
                  <p className="text-xs font-medium uppercase tracking-[0.08em] text-[var(--av-text-muted)]">What is missing, and why it matters</p>
                  <ul className="mt-1.5 space-y-1.5">
                    {model.gaps.slice(0, 3).map(item => <li key={item} className="text-sm leading-6 text-[var(--av-text-muted)]">{item}</li>)}
                  </ul>
                </div>
              )}

              {/* Decide card: the single highest-value next action, with its
                  effect stated so the click is never a surprise, and its
                  rationale stated so the sequencing is explainable. */}
              <div className="rounded-xl border border-[var(--av-border)] p-4" data-testid="cc-action-card">
                <p className="text-xs font-medium uppercase tracking-[0.08em] text-[var(--av-text-muted)]">Highest-value next action</p>
                <p className="mt-1 text-sm font-medium text-[var(--av-text)]" data-testid="cc-action-label">{model.action.label}</p>
                <p className="mt-1 text-sm leading-6 text-[var(--av-text-muted)]" data-testid="cc-action-effect">{model.action.effect}</p>
                <p className="mt-1 text-xs leading-5 text-[var(--av-text-muted)]" data-testid="cc-action-rationale">{model.action.rationale}</p>
                <Link
                  to={model.action.to}
                  className="mt-3 inline-flex min-h-10 items-center gap-1.5 rounded-lg bg-[var(--av-primary)] px-4 text-sm font-medium text-[var(--av-surface)] transition-colors hover:bg-[var(--av-primary-hover)] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)] focus-visible:ring-offset-2"
                  data-testid="cc-action-link"
                >
                  {model.action.label} <ArrowRight size={14} aria-hidden="true" />
                </Link>
              </div>

              {/* Evidence disclosure: what exists, with real counts, one click
                  away. Level-4 detail kept out of the first glance. */}
              <div>
                <button
                  type="button"
                  onClick={() => setExpandedEvidence(v => !v)}
                  aria-expanded={expandedEvidence}
                  className="inline-flex items-center gap-1 text-xs font-medium text-[var(--av-primary)] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)] focus-visible:ring-offset-2"
                  data-testid="cc-evidence-toggle"
                >
                  {expandedEvidence ? 'Hide business evidence' : 'Show business evidence'} <ArrowRight size={12} aria-hidden="true" className={expandedEvidence ? 'rotate-90 transition-transform' : 'transition-transform'} />
                </button>
                {expandedEvidence && (
                  <ul className="av-feedback mt-2 space-y-1.5" data-testid="cc-evidence-list">
                    {model.evidenceRows.map(row => (
                      <li key={row.label}>
                        <Link to={row.to} className="flex items-baseline justify-between gap-3 rounded-lg px-2 py-1.5 text-sm text-[var(--av-text)] hover:bg-[var(--av-surface-muted)] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)]">
                          <span className="truncate">{row.label}</span>
                          <span className="shrink-0 text-xs text-[var(--av-text-muted)]">{row.detail}</span>
                        </Link>
                      </li>
                    ))}
                  </ul>
                )}
              </div>

              <Link to={homeConfig.primaryCta.to} className={linkClass} data-testid="cc-primary-cta">{homeConfig.primaryCta.label} <ArrowRight size={12} aria-hidden="true" /></Link>
            </div>
          </CardContent>
        </div>
      </Card>
    </section>
  )
}
