import { useEffect, useMemo, useState } from 'react'
import { Link } from 'react-router-dom'
import {
  Activity, ArrowRight, Bot, Brain, Briefcase, CheckCircle2,
  Clock3, FolderKanban, Headphones, Landmark, Megaphone, RefreshCw,
  ShieldCheck, Users, Wallet,
} from 'lucide-react'
import { Badge } from '@/components/ui/badge'
import { Button } from '@/components/ui/button'
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from '@/components/ui/card'
import { supabase } from '@/lib/supabase'
import { useBusiness } from '@/lib/BusinessContext'

type Agent = {
  id: string
  role: string
  name: string
  responsibility: string | null
  can_execute: boolean
  requires_human_review: boolean
  is_active: boolean
  created_at: string
}

type AgentLog = {
  id: string
  output_type: string
  claim_type: string | null
  summary: string
  confidence: number | null
  human_reviewed: boolean
  created_at: string
}

type SpecialistRun = {
  id: string
  run_id: string
  specialist: string
  objective: string
  status: 'verified' | 'partially_verified' | 'blocked'
  created_at: string
}

const departments = [
  { name: 'Finance', detail: 'Cash flow, budgets and financial operations', href: '/app/finance', icon: Wallet },
  { name: 'Sales', detail: 'Customers, leads and revenue pipeline', href: '/app/crm', icon: Briefcase },
  { name: 'Customer success', detail: 'Support requests, tickets and retention', href: '/app/tickets', icon: Headphones },
  { name: 'Marketing', detail: 'Campaigns, content and growth activity', href: '/app/campaigns', icon: Megaphone },
  { name: 'Operations', detail: 'Tasks, projects and business workflows', href: '/app/tasks', icon: FolderKanban },
  { name: 'People', detail: 'Employees, roles and team structure', href: '/app/hr', icon: Users },
  { name: 'Business knowledge', detail: 'Policies, documents and organisational memory', href: '/app/knowledge', icon: Landmark },
]

const roleDescriptions: Record<string, string> = {
  observer: 'Detect important changes and exceptions',
  analyst: 'Investigate patterns and possible explanations',
  researcher: 'Retrieve relevant information with provenance',
  forecaster: 'Estimate future outcomes with uncertainty',
  strategist: 'Generate options and trade-offs',
  operator: 'Carry out explicitly authorised low-risk actions',
  auditor: 'Check whether actions achieved intended outcomes',
  teacher: 'Turn validated outcomes into organisational learning',
}

function timeLabel(value: string) {
  const date = new Date(value)
  if (Number.isNaN(date.getTime())) return 'Time unavailable'
  return new Intl.DateTimeFormat(undefined, { dateStyle: 'medium', timeStyle: 'short' }).format(date)
}

function Metric({ label, value, note, icon: Icon }: {
  label: string
  value: string
  note: string
  icon: typeof Bot
}) {
  return (
    <Card>
      <CardContent className="flex items-start justify-between gap-3 p-4">
        <div className="min-w-0">
          <p className="text-xs font-medium text-[var(--av-text-muted)]">{label}</p>
          <p className="mt-2 text-2xl font-semibold tracking-tight text-[var(--av-text)]">{value}</p>
          <p className="mt-1 text-xs text-[var(--av-text-muted)]">{note}</p>
        </div>
        <span className="flex h-9 w-9 shrink-0 items-center justify-center rounded-xl bg-[var(--av-primary-subtle)] text-[var(--av-primary)]">
          <Icon size={17} />
        </span>
      </CardContent>
    </Card>
  )
}

export default function BusinessWorkforce() {
  const { activeBusinessId, loading: businessLoading } = useBusiness()
  const [agents, setAgents] = useState<Agent[]>([])
  const [logs, setLogs] = useState<AgentLog[]>([])
  const [runs, setRuns] = useState<SpecialistRun[]>([])
  const [openCases, setOpenCases] = useState<number | null>(null)
  const [loading, setLoading] = useState(true)
  const [refreshKey, setRefreshKey] = useState(0)
  const [sourceErrors, setSourceErrors] = useState<string[]>([])

  useEffect(() => {
    if (!activeBusinessId) {
      setAgents([])
      setLogs([])
      setRuns([])
      setOpenCases(null)
      setLoading(false)
      return
    }

    let active = true
    setLoading(true)

    const load = async () => {
      const [agentResult, logResult, runResult, caseResult] = await Promise.all([
        supabase.from('ai_agents')
          .select('id,role,name,responsibility,can_execute,requires_human_review,is_active,created_at')
          .eq('business_id', activeBusinessId)
          .order('created_at', { ascending: true })
          .limit(50),
        supabase.from('ai_agent_logs')
          .select('id,output_type,claim_type,summary,confidence,human_reviewed,created_at')
          .eq('business_id', activeBusinessId)
          .order('created_at', { ascending: false })
          .limit(8),
        supabase.from('sarah_specialist_runs')
          .select('id,run_id,specialist,objective,status,created_at')
          .eq('business_id', activeBusinessId)
          .order('created_at', { ascending: false })
          .limit(5),
        supabase.from('operational_intelligence_cases')
          .select('id', { count: 'exact', head: true })
          .eq('business_id', activeBusinessId)
          .in('status', ['open', 'acknowledged', 'in_progress']),
      ])

      if (!active) return
      const errors = [
        agentResult.error && 'AI agent registry',
        logResult.error && 'Agent activity',
        runResult.error && 'Specialist run history',
        caseResult.error && 'Operational exception queue',
      ].filter(Boolean) as string[]

      setAgents((agentResult.data ?? []) as Agent[])
      setLogs((logResult.data ?? []) as AgentLog[])
      setRuns((runResult.data ?? []) as SpecialistRun[])
      setOpenCases(caseResult.error ? null : (caseResult.count ?? 0))
      setSourceErrors(errors)
      setLoading(false)
    }

    void load()
    return () => { active = false }
  }, [activeBusinessId, refreshKey])

  const activeAgents = useMemo(() => agents.filter(agent => agent.is_active), [agents])
  const verifiedRuns = useMemo(() => runs.filter(run => run.status === 'verified').length, [runs])

  if (businessLoading) {
    return <div className="p-6 text-sm text-[var(--av-text-muted)]">Loading your business workforce…</div>
  }

  return (
    <div className="min-h-full bg-[var(--av-home-bg)] px-4 py-6 md:px-6 lg:px-8">
      <div className="mx-auto max-w-[1500px] space-y-6">
        <section className="relative overflow-hidden rounded-2xl border border-[var(--av-border)] bg-[var(--av-surface)] p-5 md:p-7">
          <div className="pointer-events-none absolute -right-16 -top-24 h-64 w-64 rounded-full bg-[var(--av-primary)] opacity-[0.07] blur-3xl" />
          <div className="relative flex flex-col gap-5 lg:flex-row lg:items-end lg:justify-between">
            <div className="max-w-3xl">
              <div className="flex items-center gap-2 text-xs font-semibold uppercase tracking-[0.16em] text-[var(--av-primary)]">
                <Brain size={15} /> Avenize intelligence
              </div>
              <h1 className="mt-3 text-2xl font-semibold tracking-tight text-[var(--av-text)] md:text-3xl">Business Workforce</h1>
              <p className="mt-2 max-w-2xl text-sm leading-6 text-[var(--av-text-muted)]">
                Bring your people, AI capabilities and business operations into one coordinated workspace.
                Avenize connects to the systems your team already uses instead of creating duplicate records.
              </p>
            </div>
            <div className="flex flex-wrap gap-2">
              <Link to="/app/ask" className="av-button inline-flex min-h-11 items-center justify-center gap-2 rounded-[var(--av-design-radius-md)] bg-[var(--av-primary)] px-4 text-sm font-medium text-white shadow-sm transition hover:bg-[var(--av-primary-hover)]"><Brain size={15} /> Ask Avenize</Link>
              <Link to="/app/intelligence/desks" className="av-button inline-flex min-h-11 items-center justify-center gap-2 rounded-[var(--av-design-radius-md)] border border-[var(--av-border)] bg-[var(--av-surface)] px-4 text-sm font-medium text-[var(--av-text)] transition hover:bg-[var(--av-surface-2)]">Operational desks <ArrowRight size={15} /></Link>
            </div>
          </div>
          <div className="relative mt-6 grid gap-2 border-t border-[var(--av-border)] pt-4 sm:grid-cols-3">
            <div className="flex items-center gap-2 text-xs text-[var(--av-text-muted)]"><ShieldCheck size={15} /> Tenant-scoped business data</div>
            <div className="flex items-center gap-2 text-xs text-[var(--av-text-muted)]"><CheckCircle2 size={15} /> Human review for sensitive actions</div>
            <div className="flex items-center gap-2 text-xs text-[var(--av-text-muted)]"><Activity size={15} /> Evidence-backed activity history</div>
          </div>
        </section>

        {!activeBusinessId && (
          <Card><CardContent className="p-6 text-sm text-[var(--av-text-muted)]">Select a business workspace to view its workforce.</CardContent></Card>
        )}

        {activeBusinessId && <>
          <div className="grid gap-3 sm:grid-cols-2 xl:grid-cols-4">
            <Metric label="Registered AI roles" value={loading ? '…' : String(agents.length)} note="Existing business agent registry" icon={Bot} />
            <Metric label="Active AI roles" value={loading ? '…' : String(activeAgents.length)} note="Currently marked active" icon={CheckCircle2} />
            <Metric label="Open operational cases" value={loading ? '…' : openCases === null ? '—' : String(openCases)} note="Open, acknowledged or in progress" icon={Activity} />
            <Metric label="Recent specialist runs" value={loading ? '…' : String(runs.length)} note={runs.length ? `${verifiedRuns} verified in this view` : 'No recent runs recorded'} icon={Clock3} />
          </div>

          {sourceErrors.length > 0 && (
            <Card className="border-amber-500/30">
              <CardContent className="flex flex-col gap-2 p-4 sm:flex-row sm:items-center sm:justify-between">
                <div>
                  <p className="text-sm font-medium text-[var(--av-text)]">Some workforce records could not be loaded</p>
                  <p className="mt-1 text-xs text-[var(--av-text-muted)]">Unavailable sources: {sourceErrors.join(', ')}. Other available records are still shown.</p>
                </div>
                <Button variant="outline" size="sm" onClick={() => setRefreshKey(value => value + 1)} disabled={loading}>
                  <RefreshCw size={14} /> Retry
                </Button>
              </CardContent>
            </Card>
          )}

          <section className="space-y-3">
            <div className="flex items-end justify-between gap-3">
              <div><h2 className="text-lg font-semibold text-[var(--av-text)]">Business departments</h2><p className="mt-1 text-sm text-[var(--av-text-muted)]">Open the existing Avenize workspace for each function.</p></div>
            </div>
            <div className="grid gap-3 sm:grid-cols-2 xl:grid-cols-3">
              {departments.map(department => {
                const Icon = department.icon
                return (
                  <Link key={department.name} to={department.href} className="group rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] p-4 transition hover:border-[var(--av-primary)] hover:bg-[var(--av-surface-muted)] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)]">
                    <div className="flex items-center justify-between gap-3">
                      <span className="flex h-9 w-9 items-center justify-center rounded-lg bg-[var(--av-surface-muted)] text-[var(--av-text)]"><Icon size={17} /></span>
                      <ArrowRight size={15} className="text-[var(--av-text-muted)] transition group-hover:translate-x-1" />
                    </div>
                    <h3 className="mt-3 text-sm font-semibold text-[var(--av-text)]">{department.name}</h3>
                    <p className="mt-1 text-xs leading-5 text-[var(--av-text-muted)]">{department.detail}</p>
                  </Link>
                )
              })}
            </div>
          </section>

          <div className="grid gap-4 xl:grid-cols-2">
            <Card>
              <CardHeader className="flex flex-row items-start justify-between gap-3">
                <div><CardTitle>AI role registry</CardTitle><CardDescription>Roles already registered for this business. This view does not grant or change execution permissions.</CardDescription></div>
                <Badge variant="outline">{activeAgents.length} active</Badge>
              </CardHeader>
              <CardContent className="space-y-3">
                {loading ? <p className="py-6 text-sm text-[var(--av-text-muted)]">Loading registered roles…</p> : agents.length ? agents.map(agent => (
                  <div key={agent.id} className="flex flex-col gap-2 rounded-lg border border-[var(--av-border)] p-3 sm:flex-row sm:items-center sm:justify-between">
                    <div className="min-w-0">
                      <div className="flex flex-wrap items-center gap-2"><p className="text-sm font-medium text-[var(--av-text)]">{agent.name}</p><Badge variant={agent.is_active ? 'secondary' : 'outline'}>{agent.is_active ? 'Active' : 'Inactive'}</Badge></div>
                      <p className="mt-1 text-xs text-[var(--av-text-muted)]">{agent.responsibility || roleDescriptions[agent.role] || 'Registered AI responsibility'}</p>
                    </div>
                    <div className="flex shrink-0 flex-wrap gap-1.5">
                      <Badge variant="outline">{agent.role}</Badge>
                      {agent.can_execute && <Badge variant="outline">Execution capability</Badge>}
                      {agent.requires_human_review && <Badge variant="outline">Human review</Badge>}
                    </div>
                  </div>
                )) : sourceErrors.includes('AI agent registry') ? <div className="py-8 text-center"><Bot size={22} className="mx-auto text-[var(--av-text-muted)]" /><p className="mt-2 text-sm font-medium text-[var(--av-text)]">AI role registry unavailable</p><p className="mt-1 text-xs text-[var(--av-text-muted)]">Retry when the business registry is reachable.</p></div> : <div className="py-8 text-center"><Bot size={22} className="mx-auto text-[var(--av-text-muted)]" /><p className="mt-2 text-sm font-medium text-[var(--av-text)]">No AI roles registered yet</p><p className="mt-1 text-xs text-[var(--av-text-muted)]">Avenize will show roles here when they are provisioned for this business.</p></div>}
              </CardContent>
            </Card>

            <Card>
              <CardHeader><CardTitle>Recent intelligence activity</CardTitle><CardDescription>Agent outputs and specialist runs recorded by existing Avenize services.</CardDescription></CardHeader>
              <CardContent className="space-y-3">
                {loading ? <p className="py-6 text-sm text-[var(--av-text-muted)]">Loading recent activity…</p> : <>
                  {logs.map(log => (
                    <div key={log.id} className="border-b border-[var(--av-border)] pb-3 last:border-0">
                      <div className="flex flex-wrap items-center gap-2"><Badge variant="outline">{log.claim_type || log.output_type}</Badge>{log.human_reviewed && <Badge variant="secondary">Reviewed</Badge>}<span className="ml-auto text-[11px] text-[var(--av-text-muted)]">{timeLabel(log.created_at)}</span></div>
                      <p className="mt-2 text-sm text-[var(--av-text)]">{log.summary}</p>
                    </div>
                  ))}
                  {runs.map(run => (
                    <div key={run.id} className="border-b border-[var(--av-border)] pb-3 last:border-0">
                      <div className="flex flex-wrap items-center gap-2"><Badge variant={run.status === 'verified' ? 'secondary' : 'outline'}>{run.status.replace('_', ' ')}</Badge><span className="text-xs text-[var(--av-text-muted)]">{run.specialist}</span><span className="ml-auto text-[11px] text-[var(--av-text-muted)]">{timeLabel(run.created_at)}</span></div>
                      <p className="mt-2 text-sm font-medium text-[var(--av-text)]">{run.objective}</p>
                    </div>
                  ))}
                  {logs.length === 0 && runs.length === 0 && sourceErrors.includes('Agent activity') && sourceErrors.includes('Specialist run history') ? <div className="py-8 text-center"><Activity size={22} className="mx-auto text-[var(--av-text-muted)]" /><p className="mt-2 text-sm font-medium text-[var(--av-text)]">Activity history unavailable</p><p className="mt-1 text-xs text-[var(--av-text-muted)]">Retry when the intelligence services are reachable.</p></div> : logs.length === 0 && runs.length === 0 && <div className="py-8 text-center"><Activity size={22} className="mx-auto text-[var(--av-text-muted)]" /><p className="mt-2 text-sm font-medium text-[var(--av-text)]">No recorded intelligence activity yet</p><p className="mt-1 text-xs text-[var(--av-text-muted)]">Activity appears here when Avenize intelligence services record real outputs.</p></div>}
                </>}
              </CardContent>
            </Card>
          </div>

          <Card>
            <CardContent className="flex flex-col gap-3 p-4 sm:flex-row sm:items-center sm:justify-between">
              <div><h2 className="text-sm font-semibold text-[var(--av-text)]">Continue in Avenize Intelligence</h2><p className="mt-1 text-xs text-[var(--av-text-muted)]">Ask questions, inspect specialist work and manage operational exceptions using the existing governed services.</p></div>
              <div className="flex flex-wrap gap-2">
                <Link to="/app/intelligence" className="av-button inline-flex min-h-9 items-center justify-center gap-2 rounded-[var(--av-design-radius-md)] border border-[var(--av-border)] bg-[var(--av-surface)] px-3 text-xs font-medium text-[var(--av-text)] transition hover:bg-[var(--av-surface-2)]">Intelligence hub <ArrowRight size={14} /></Link>
                <Link to="/app/ask" className="av-button inline-flex min-h-9 items-center justify-center gap-2 rounded-[var(--av-design-radius-md)] bg-[var(--av-primary)] px-3 text-xs font-medium text-white transition hover:bg-[var(--av-primary-hover)]">Open Ask Avenize <ArrowRight size={14} /></Link>
              </div>
            </CardContent>
          </Card>
        </>}
      </div>
    </div>
  )
}
