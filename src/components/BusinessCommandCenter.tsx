import { useEffect, useMemo, useState } from 'react'
import { ArrowRight, Brain, CheckCircle2, CircleDot, Clock3, Compass, Sparkles } from 'lucide-react'
import { Link } from 'react-router-dom'
import type { BusinessBrain, BusinessHealth, Recommendation, ValueLedger } from '../lib/businessOS'
import type { BusinessFunction, FunctionHomeConfig } from '../lib/functionHome'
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

export default function BusinessCommandCenter({ brain, health, recommendations, ledger: _ledger, actions, functionLabel, seniorityLabel, businessFunction, homeConfig }: Props) {
  const contexts = CONTEXTS[businessFunction] ?? CONTEXTS.general
  const [context, setContext] = useState(contexts[0])

  useEffect(() => {
    if (!contexts.some(item => item.label === context.label)) setContext(contexts[0])
  }, [businessFunction])

  const work = useMemo(() => {
    const items: Array<{ id: string; title: string; detail: string; state: 'needs' | 'ready' | 'watch'; to: string }> = []
    actions.slice(0, 4).forEach(action => items.push({ id: `action:${action.id}`, title: action.title, detail: action.detail ?? 'Requires your attention', state: action.tone === 'red' ? 'needs' : 'watch', to: action.to }))
    recommendations.slice(0, Math.max(0, 4 - items.length)).forEach((item, index) => items.push({ id: `recommendation:${item.id || index}`, title: item.statement, detail: item.expected_impact?.description || 'Verified recommendation from your business data', state: item.severity === 'critical' ? 'needs' : 'ready', to: '/app/intelligence' }))
    return items
  }, [actions, recommendations])

  const stateLabel = health?.overall_score == null ? 'building the picture' : health.overall_score >= 80 ? 'healthy' : health.overall_score >= 60 ? 'needs attention' : 'at risk'
  // 'building the picture' means the score is null, which happens when no metric
  // carries a target. Setting targets is now possible in the cockpit, so point
  // there rather than leaving the state unexplained.
  const needsTargets = health?.overall_score == null
  const stateVariant = health?.overall_score == null || health.overall_score >= 80 ? 'secondary' : 'destructive'
  const objectiveText = brain ? `${functionLabel} intelligence is connected to the next decision.` : `${functionLabel} intelligence is being assembled from your business data.`
  const reviewText = recommendations.length > 0 ? 'Review the evidence and recommendation before committing to the next move.' : 'Review the available business evidence before committing to the next move.'
  const nextMove = actions[0]?.title || recommendations[0]?.statement || homeConfig.primaryCta.label
  const linkClass = 'inline-flex h-8 items-center gap-1 text-xs font-medium text-[var(--av-primary)] underline-offset-4 hover:underline focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)] focus-visible:ring-offset-2'

  const decisionSteps = [
    { label: 'Current state', value: stateLabel, to: needsTargets ? '/app/cockpit' : '/app', detail: needsTargets ? 'Set one target to turn this into a measurable business state.' : 'See the live business picture.' },
    { label: 'Review', value: reviewText, to: recommendations.length > 0 ? '/app/intelligence' : (actions[0]?.to || '/app'), detail: recommendations.length > 0 ? 'Open the evidence behind the recommendation.' : 'Open the available business evidence.' },
    { label: 'Next move', value: nextMove, to: actions[0]?.to || homeConfig.primaryCta.to, detail: actions[0]?.detail || 'Take the next useful action from here.' },
  ]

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
            <div className="flex shrink-0 items-center gap-2 text-xs text-[var(--av-text-muted)]" aria-label={`Business state: ${stateLabel}`}><CircleDot size={13} aria-hidden="true" /><span>Your live state</span><Badge variant={stateVariant}>{stateLabel}</Badge></div>
          </div>
          {needsTargets && (
            <p className="mt-1 text-xs leading-6 text-[var(--av-text-muted)]">
              A score needs one metric with both a value and a target.{' '}
              <Link to="/app/cockpit" className="font-medium text-[var(--av-primary)] underline-offset-4 hover:underline focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)] focus-visible:ring-offset-2">
                Set a target
              </Link>{' '}
              and your score appears immediately.
            </p>
          )}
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
              <div className="rounded-xl border border-dashed border-[var(--av-border)] p-5"><div className="flex items-start gap-3"><Sparkles size={17} className="mt-0.5 shrink-0 text-[var(--av-primary)]" aria-hidden="true" /><div><p className="text-sm font-medium text-[var(--av-text)]">No active work is being claimed.</p><p className="mt-1 text-sm leading-6 text-[var(--av-text-muted)]">When Avenize has verified work or an item needing your attention, it will appear here.</p></div></div></div>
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
            <div className="mb-4 flex items-center justify-between gap-4"><div className="flex items-center gap-2"><Compass size={17} aria-hidden="true" className="text-[var(--av-primary)]" /><h3 className="font-semibold text-[var(--av-text)]">Decision path</h3></div><Link to={homeConfig.primaryCta.to} className={linkClass}>{homeConfig.primaryCta.label} <ArrowRight size={12} aria-hidden="true" /></Link></div>
            <div className="space-y-0">
              {decisionSteps.map((step, index) => (
                <Link
                  key={step.label}
                  to={step.to}
                  className="group relative flex gap-3 pb-5 last:pb-0 rounded-lg focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)] focus-visible:ring-offset-2"
                  aria-label={step.label + ': ' + step.value}
                >
                  {index < decisionSteps.length - 1 && <span className="absolute left-[7px] top-5 h-full w-px bg-[var(--av-border)]" aria-hidden="true" />}
                  <span className={`relative z-10 mt-1 h-3.5 w-3.5 shrink-0 rounded-full border-2 ${step.label === 'Review' ? 'border-[var(--av-primary)] bg-[var(--av-primary)]/10' : 'border-[var(--av-border)] bg-[var(--av-surface)]'}`} aria-hidden="true" />
                  <span className="min-w-0 flex-1 pr-2">
                    <span className={`text-xs ${step.label === 'Review' ? 'font-semibold text-[var(--av-primary)]' : 'text-[var(--av-text-muted)]'}`}>{step.label}</span>
                    <span className="mt-0.5 block text-sm font-medium text-[var(--av-text)] group-hover:text-[var(--av-primary)]">{step.value}</span>
                    <span className="mt-1 block text-xs leading-5 text-[var(--av-text-muted)]">{step.detail}</span>
                  </span>
                  <ArrowRight size={14} className="mt-5 shrink-0 text-[var(--av-text-muted)] transition-transform group-hover:translate-x-0.5 group-hover:text-[var(--av-primary)]" aria-hidden="true" />
                </Link>
              ))}
            </div>
              ))}
            </div>
          </CardContent>
        </div>
      </Card>
    </section>
  )
}
