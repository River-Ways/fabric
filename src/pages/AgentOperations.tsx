import { useCallback, useEffect, useMemo, useState } from 'react'
import { Link } from 'react-router-dom'
import { supabase } from '../lib/supabase'
import { useAuth } from '../lib/AuthContext'
import { useBusiness } from '../lib/BusinessContext'
import { useToast } from '../components/Toast'
import { formatDate, formatCurrency } from '../lib/format'
import {
  Activity, ArrowRight, Bot, CheckCircle2, CircleAlert, Clock3, Pause,
  RefreshCw, ShieldCheck, Workflow, Zap,
} from 'lucide-react'

type Agent = {
  id: string
  name: string
  role: string
  responsibility: string | null
  can_execute: boolean
  requires_human_review: boolean
  is_active: boolean
}

type AutomationRun = {
  id: string
  automation_id: string
  status: 'success' | 'failed' | 'skipped'
  error_message: string | null
  executed_at: string
  automations: { name: string; business_id: string } | null
}

type AgentRun = {
  id: string
  question: string
  action_type: string
  risk: 'low' | 'medium' | 'high' | 'critical'
  status: string
  approval_required: boolean
  created_at: string
}

type Approval = {
  id: string
  type: string
  entity_name: string
  requester: string | null
  amount: number | null
  created_at: string
}

type SarahApproval = {
  id: string
  run_id: string
  status: string
  expires_at: string
  sarah_action_runs: { question: string; action_type: string; risk: 'low' | 'medium' | 'high' | 'critical'; requester_id: string } | null
}

type AgentControlEvent = {
  id: string
  agent_id: string | null
  event_scope: 'agent' | 'business'
  previous_is_active: boolean
  new_is_active: boolean
  reason: string | null
  created_at: string
}

type AgentLog = {
  id: string
  output_type: string
  summary: string
  claim_type: string | null
  created_at: string
  human_reviewed: boolean
  ai_agents: { name: string } | null
}

const ACTIVE_RUN_STATES = ['requested', 'executing', 'awaiting_approval']
const dateLabel = (value: string) => formatDate(value, { year: undefined, month: 'short', day: 'numeric', hour: 'numeric', minute: '2-digit' })
const dayLabel = (value: Date) => formatDate(value, { year: undefined, month: undefined, day: undefined, weekday: 'short' })

function Metric({ label, value, note, icon: Icon }: { label: string; value: string | number; note: string; icon: typeof Activity }) {
  return (
    <section className="av-card-base min-w-0 p-5">
      <div className="flex items-center justify-between gap-3">
        <p className="text-sm text-[var(--av-text-muted)]">{label}</p>
        <Icon size={17} className="text-[var(--av-primary)]" aria-hidden="true" />
      </div>
      <p className="mt-3 text-3xl font-semibold tracking-tight text-[var(--av-text)] tabular-nums">{value}</p>
      <p className="mt-1 text-xs text-[var(--av-text-muted)]">{note}</p>
    </section>
  )
}

function Status({ children, tone = 'neutral' }: { children: React.ReactNode; tone?: 'good' | 'warning' | 'danger' | 'neutral' }) {
  const tones = {
    good: 'bg-[var(--av-success-soft)] text-[var(--av-success)]',
    warning: 'bg-[var(--av-warning-soft)] text-[var(--av-warning)]',
    danger: 'bg-[var(--av-danger-soft)] text-[var(--av-danger)]',
    neutral: 'bg-[var(--av-surface-2)] text-[var(--av-text-muted)]',
  }
  return <span className={`inline-flex items-center gap-1.5 rounded-md px-2 py-1 text-xs font-medium ${tones[tone]}`}><span className="h-1.5 w-1.5 rounded-full bg-current" />{children}</span>
}

export default function AgentOperations() {
  const { staff } = useAuth()
  const { activeBusinessId, accessibleBusinesses } = useBusiness()
  const { showToast } = useToast()
  const businessId = activeBusinessId ?? staff?.business_id
  const activeWorkspaceRole = accessibleBusinesses.find(item => item.business_id === businessId)?.access_role ?? (businessId === staff?.business_id ? staff?.role : null)
  const canControlAgents = activeWorkspaceRole === 'owner' || activeWorkspaceRole === 'admin'
  const [agents, setAgents] = useState<Agent[]>([])
  const [automationRuns, setAutomationRuns] = useState<AutomationRun[]>([])
  const [agentRuns, setAgentRuns] = useState<AgentRun[]>([])
  const [approvals, setApprovals] = useState<Approval[]>([])
  const [sarahApprovals, setSarahApprovals] = useState<SarahApproval[]>([])
  const [actingOnApproval, setActingOnApproval] = useState<string | null>(null)
  const [pendingApprovalCount, setPendingApprovalCount] = useState<number | null>(null)
  const [logs, setLogs] = useState<AgentLog[]>([])
  const [controlEvents, setControlEvents] = useState<AgentControlEvent[]>([])
  const [controlEventsUnavailable, setControlEventsUnavailable] = useState(false)
  const [agentControlBusy, setAgentControlBusy] = useState(false)
  const [agentOperationsPaused, setAgentOperationsPaused] = useState(false)
  const [controlStateUnavailable, setControlStateUnavailable] = useState(false)
  const [loading, setLoading] = useState(true)
  const [refreshing, setRefreshing] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const [agentDataUnavailable, setAgentDataUnavailable] = useState(false)
  const [approvalDataUnavailable, setApprovalDataUnavailable] = useState(false)
  const [workflowDataUnavailable, setWorkflowDataUnavailable] = useState(false)
  const [runDataUnavailable, setRunDataUnavailable] = useState(false)
  const [logDataUnavailable, setLogDataUnavailable] = useState(false)

  const load = useCallback(async (quiet = false) => {
    if (!businessId) {
      setLoading(false)
      return
    }
    if (quiet) setRefreshing(true)
    else setLoading(true)
    setError(null)

    const [agentResult, automationResult, runResult, approvalResult, sarahApprovalResult, logResult, approvalCountResult, sarahApprovalCountResult, controlEventResult, controlStateResult] = await Promise.all([
      supabase.from('ai_agents')
        .select('id,name,role,responsibility,can_execute,requires_human_review,is_active')
        .eq('business_id', businessId)
        .order('created_at', { ascending: false }),
      supabase.from('automation_runs')
        .select('id,automation_id,status,error_message,executed_at,automations!inner(name,business_id)')
        .eq('automations.business_id', businessId)
        .order('executed_at', { ascending: false })
        .limit(40),
      supabase.from('sarah_action_runs')
        .select('id,question,action_type,risk,status,approval_required,created_at')
        .eq('business_id', businessId)
        .order('created_at', { ascending: false })
        .limit(40),
      supabase.from('approval_requests')
        .select('id,type,entity_name,requester,amount,created_at')
        .eq('business_id', businessId)
        .eq('status', 'pending')
        .order('created_at', { ascending: true })
        .limit(8),
      supabase.from('sarah_action_approvals')
        .select('id,run_id,status,expires_at,sarah_action_runs!inner(question,action_type,risk,requester_id)')
        .eq('business_id', businessId)
        .eq('status', 'pending')
        .order('created_at', { ascending: true })
        .limit(8),
      supabase.from('ai_agent_logs')
        .select('id,output_type,summary,claim_type,created_at,human_reviewed,ai_agents!inner(name,business_id)')
        .eq('business_id', businessId)
        .order('created_at', { ascending: false })
        .limit(8),
      supabase.from('approval_requests').select('id', { count: 'exact', head: true }).eq('business_id', businessId).eq('status', 'pending'),
      supabase.from('sarah_action_approvals').select('id', { count: 'exact', head: true }).eq('business_id', businessId).eq('status', 'pending'),
      supabase.from('ai_agent_control_events').select('id,agent_id,event_scope,previous_is_active,new_is_active,reason,created_at').eq('business_id', businessId).order('created_at', { ascending: false }).limit(10),
      supabase.from('ai_agent_control_state').select('is_paused').eq('business_id', businessId).maybeSingle(),
    ])

    const failures = [agentResult.error, automationResult.error, runResult.error, approvalResult.error, sarahApprovalResult.error, logResult.error, approvalCountResult.error, sarahApprovalCountResult.error, controlEventResult.error, controlStateResult.error].filter(Boolean)
    if (failures.length) {
      setError('Some operational data could not be loaded. Counts below are not presented as complete.')
    }
    setAgentDataUnavailable(Boolean(agentResult.error))
    setApprovalDataUnavailable(Boolean(approvalResult.error || sarahApprovalResult.error || approvalCountResult.error || sarahApprovalCountResult.error))
    setWorkflowDataUnavailable(Boolean(automationResult.error))
    setRunDataUnavailable(Boolean(runResult.error))
    setLogDataUnavailable(Boolean(logResult.error))
    setControlEventsUnavailable(Boolean(controlEventResult.error))
    setControlStateUnavailable(Boolean(controlStateResult.error))
    setAgentOperationsPaused(Boolean(controlStateResult.data?.is_paused))
    setAgents((agentResult.data ?? []) as Agent[])
    setAutomationRuns((automationResult.data ?? []) as unknown as AutomationRun[])
    setAgentRuns((runResult.data ?? []) as AgentRun[])
    setApprovals((approvalResult.data ?? []) as Approval[])
    setSarahApprovals((sarahApprovalResult.data ?? []) as unknown as SarahApproval[])
    setPendingApprovalCount((approvalCountResult.count ?? 0) + (sarahApprovalCountResult.count ?? 0))
    setLogs((logResult.data ?? []) as unknown as AgentLog[])
    setControlEvents((controlEventResult.data ?? []) as unknown as AgentControlEvent[])
    setLoading(false)
    setRefreshing(false)
  }, [businessId])

  useEffect(() => {
    void load()
  }, [load])

  const activeAgents = agents.filter(agent => agent.is_active)
  const runningCount = agentRuns.filter(run => ACTIVE_RUN_STATES.includes(run.status)).length
  const failedRuns = automationRuns.filter(run => run.status === 'failed').length
  const completedRuns = automationRuns.filter(run => run.status === 'success').length
  const chart = useMemo(() => Array.from({ length: 7 }, (_, index) => {
    const date = new Date()
    date.setHours(0, 0, 0, 0)
    date.setDate(date.getDate() - (6 - index))
    const next = new Date(date)
    next.setDate(next.getDate() + 1)
    const count = automationRuns.filter(run => {
      const executed = new Date(run.executed_at)
      return executed >= date && executed < next && run.status === 'success'
    }).length
    return { label: dayLabel(date), count }
  }), [automationRuns])
  const chartMax = Math.max(1, ...chart.map(item => item.count))
  const hasAgentData = agents.length > 0

  const setAllAgentsActive = async (isActive: boolean) => {
    if (!businessId || !canControlAgents || agentControlBusy) return
    const confirmed = window.confirm(isActive
      ? 'Resume all AI agents in this business? They may continue their configured work.'
      : 'Pause AI operations for this business? New Sarah actions will be prevented from executing. Actions already executing may finish; non-AI workflow automations continue.')
    if (!confirmed) return

    setAgentControlBusy(true)
    try {
      const { data, error: controlError } = await supabase.rpc('set_ai_agents_active', {
        p_business_id: businessId,
        p_is_active: isActive,
        p_reason: isActive ? 'Resumed by an authorised business owner/admin from AI Operations.' : 'Paused by an authorised business owner/admin from AI Operations.',
      })
      if (controlError) {
        showToast(controlError.message || 'Agent control could not be changed.', 'error')
        return
      }

      const changed = Number((data as { changed_count?: number } | null)?.changed_count ?? 0)
      showToast(`AI operations ${isActive ? 'resumed' : 'paused'}; ${changed} agent record${changed === 1 ? '' : 's'} updated.`, 'success')
      await load(true)
    } catch (controlFailure) {
      showToast(controlFailure instanceof Error ? controlFailure.message : 'Agent control could not be changed. Check your connection and retry.', 'error')
    } finally {
      setAgentControlBusy(false)
    }
  }

  const decideSarahApproval = async (runId: string, decision: 'approve' | 'reject') => {
    if (actingOnApproval) return
    if (!window.confirm(decision === 'approve' ? 'Approve this AI action? The approved action may proceed to execution.' : 'Reject this AI action?')) return

    setActingOnApproval(runId)
    try {
      const { error: actionError } = decision === 'approve'
        ? await supabase.rpc('approve_sarah_action', { p_run_id: runId })
        : await supabase.rpc('reject_sarah_action', { p_run_id: runId, p_reason: 'Rejected by an authorised reviewer from AI Operations.' })
      if (actionError) {
        showToast(actionError.message || 'The approval decision could not be recorded.', 'error')
        return
      }

      showToast(decision === 'approve' ? 'AI action approved.' : 'AI action rejected.', 'success')
      await load(true)
    } catch (actionFailure) {
      showToast(actionFailure instanceof Error ? actionFailure.message : 'The approval decision could not be recorded. Check your connection and retry.', 'error')
    } finally {
      setActingOnApproval(null)
    }
  }

  if (loading) {
    return <div className="flex min-h-64 items-center justify-center" role="status"><RefreshCw className="animate-spin text-[var(--av-primary)]" size={22} /><span className="sr-only">Loading AI operations</span></div>
  }

  return (
    <main className="mx-auto w-full max-w-[1440px] space-y-6 pb-20">
      <header className="flex min-h-[98px] flex-col justify-center gap-4 border-b border-[var(--av-border)] py-4 sm:flex-row sm:items-center sm:justify-between">
        <div>
          <div className="flex flex-wrap items-center gap-2">
            <h1 className="text-2xl font-semibold tracking-tight text-[var(--av-text)]">AI Operations</h1>
            <Status tone={controlStateUnavailable ? 'warning' : agentOperationsPaused ? 'danger' : activeAgents.length ? 'good' : 'neutral'}>{controlStateUnavailable ? 'Agent status unavailable' : agentOperationsPaused ? 'Sarah claims paused' : activeAgents.length ? 'Agents active' : 'No active agents'}</Status>
            <Status tone={runningCount ? 'warning' : 'neutral'}>{runningCount} running</Status>
          </div>
          <p className="mt-1 text-sm text-[var(--av-text-muted)]">Monitor automated work, inspect decisions and keep people in control.</p>
        </div>
        <div className="flex flex-wrap items-center gap-2">
          <button type="button" onClick={() => void load(true)} disabled={refreshing} className="inline-flex h-9 items-center gap-2 rounded-lg border border-[var(--av-border)] px-3 text-sm font-medium text-[var(--av-text)] hover:bg-[var(--av-surface-2)] disabled:opacity-50">
            <RefreshCw size={15} className={refreshing ? 'animate-spin' : ''} /> Refresh
          </button>
          <Link to="/app/workflows" className="inline-flex h-9 items-center gap-2 rounded-lg bg-[var(--av-primary)] px-3 text-sm font-semibold text-[var(--av-on-primary)] hover:bg-[var(--av-primary-hover)]">
            <Workflow size={15} /> New workflow
          </Link>
        </div>
      </header>

      {error && <div role="alert" className="rounded-lg border border-[var(--av-warning)]/30 bg-[var(--av-warning-soft)] p-3 text-sm text-[var(--av-text)]">{error}</div>}

      <section className="grid grid-cols-1 gap-4 sm:grid-cols-2 xl:grid-cols-4" aria-label="AI operations metrics">
        <Metric label="Active agents" value={agentDataUnavailable ? '—' : activeAgents.length} note={agentDataUnavailable ? 'Agent records unavailable' : hasAgentData ? `${agents.length} configured in this workspace` : 'No agent records configured'} icon={Bot} />
        <Metric label="Live agent runs" value={runDataUnavailable ? '—' : runningCount} note="Requested, executing or awaiting approval" icon={Activity} />
        <Metric label="Needs your approval" value={approvalDataUnavailable || pendingApprovalCount === null ? '—' : pendingApprovalCount} note="Pending business and AI action approvals" icon={ShieldCheck} />
        <Metric label="Successful workflow runs" value={workflowDataUnavailable || !automationRuns.length ? '—' : completedRuns} note={automationRuns.length ? `${failedRuns} failures in the latest ${automationRuns.length} runs` : 'No execution history available'} icon={CheckCircle2} />
      </section>

      <section className="grid grid-cols-1 gap-4 xl:grid-cols-[minmax(0,1.3667fr)_minmax(0,1fr)]">
        <div className="av-card-base min-w-0 p-5">
          <div className="mb-4 flex items-center justify-between gap-3">
            <div><h2 className="font-semibold text-[var(--av-text)]">Agent roster</h2><p className="mt-0.5 text-xs text-[var(--av-text-muted)]">Configured agents and their permitted autonomy.</p></div>
            <Bot size={18} className="text-[var(--av-primary)]" />
          </div>
          {agentDataUnavailable ? <p role="status" className="rounded-lg border border-dashed border-[var(--av-border)] p-6 text-center text-sm text-[var(--av-text-muted)]">Agent records could not be verified. Refresh to retry.</p> : !agents.length ? (
            <div className="rounded-lg border border-dashed border-[var(--av-border)] p-6 text-center">
              <Bot size={24} className="mx-auto text-[var(--av-text-muted)]" />
              <p className="mt-2 text-sm font-medium text-[var(--av-text)]">No AI agents configured</p>
              <p className="mt-1 text-xs text-[var(--av-text-muted)]">Agent telemetry will appear here when agents are configured for this workspace.</p>
            </div>
          ) : (
            <div className="divide-y divide-[var(--av-border)]">
              {agents.slice(0, 8).map(agent => (
                <div key={agent.id} className="flex flex-col gap-2 py-3 sm:flex-row sm:items-center sm:justify-between">
                  <div className="min-w-0"><p className="truncate text-sm font-medium text-[var(--av-text)]">{agent.name}</p><p className="mt-0.5 text-xs text-[var(--av-text-muted)]">{agent.responsibility || agent.role}</p></div>
                  <div className="flex flex-wrap items-center gap-2">
                    <Status tone={agent.is_active ? 'good' : 'neutral'}>{agent.is_active ? 'Active' : 'Paused'}</Status>
                    <Status tone={agent.requires_human_review ? 'warning' : 'neutral'}>{agent.requires_human_review ? 'Human review' : agent.can_execute ? 'Can execute' : 'Observe only'}</Status>
                  </div>
                </div>
              ))}
            </div>
          )}
          <div className="mt-4 flex flex-wrap items-center justify-between gap-2 border-t border-[var(--av-border)] pt-4">
            <p className="max-w-xl text-xs text-[var(--av-text-muted)]">Pausing marks every agent record inactive and blocks new Sarah action claims for this business. Already executing Sarah actions may finish; non-AI workflow automations continue independently. Other agent runtime paths still require separate enforcement verification.</p>
            <button type="button" onClick={() => void setAllAgentsActive(false)} disabled={!canControlAgents || agentControlBusy || controlStateUnavailable || agentOperationsPaused} title={!canControlAgents ? 'Only this business owner/admin can pause agents' : 'Pause every active agent in this business'} className="inline-flex h-8 items-center gap-2 rounded-lg border border-[var(--av-danger)]/40 px-3 text-xs font-semibold text-[var(--av-danger)] disabled:cursor-not-allowed disabled:opacity-40"><Pause size={13} /> {agentControlBusy ? 'Saving…' : 'Pause agents'}</button>
            <button type="button" onClick={() => void setAllAgentsActive(true)} disabled={!canControlAgents || agentControlBusy || controlStateUnavailable || !agentOperationsPaused} title={!canControlAgents ? 'Only this business owner/admin can resume agents' : 'Resume every paused agent in this business'} className="inline-flex h-8 items-center gap-2 rounded-lg border border-[var(--av-border)] px-3 text-xs font-semibold text-[var(--av-text)] disabled:cursor-not-allowed disabled:opacity-40">Resume agents</button>
          </div>
        </div>

        <div className="av-card-base min-w-0 p-5">
          <div className="mb-4 flex items-center justify-between"><div><h2 className="font-semibold text-[var(--av-text)]">Actions by day</h2><p className="mt-0.5 text-xs text-[var(--av-text-muted)]">Successful workflow executions · latest 40 records grouped by day</p></div><Zap size={18} className="text-[var(--av-primary)]" /></div>
          {workflowDataUnavailable ? <div className="flex h-44 items-center justify-center rounded-lg border border-dashed border-[var(--av-border)] text-center text-sm text-[var(--av-text-muted)]">Workflow telemetry could not be verified.</div> : automationRuns.length ? (
            <div className="flex h-44 items-end gap-3 border-b border-[var(--av-border)] pb-2" role="img" aria-label={chart.map(item => `${item.label}: ${item.count} successful runs`).join(', ')}>
              {chart.map(item => <div key={item.label} className="flex h-full min-w-0 flex-1 flex-col items-center justify-end gap-2"><span className="text-[10px] tabular-nums text-[var(--av-text-muted)]">{item.count || ''}</span><div className="w-full max-w-8 rounded-t-md bg-[var(--av-primary)]/80" style={{ height: `${Math.max(item.count ? 8 : 2, item.count / chartMax * 100)}%` }} /><span className="text-[10px] text-[var(--av-text-muted)]">{item.label}</span></div>)}
            </div>
          ) : <div className="flex h-44 items-center justify-center rounded-lg border border-dashed border-[var(--av-border)] text-center text-sm text-[var(--av-text-muted)]">No workflow execution telemetry yet.</div>}
          <div className="mt-4 flex items-center justify-between text-xs text-[var(--av-text-muted)]"><span>{completedRuns} successful in latest feed</span><span>{failedRuns} failed</span></div>
        </div>
      </section>

      <section className="grid grid-cols-1 gap-4">
        <div className="av-card-base min-w-0 p-5">
          <div className="mb-4 flex items-center justify-between"><div><h2 className="font-semibold text-[var(--av-text)]">Live runs</h2><p className="mt-0.5 text-xs text-[var(--av-text-muted)]">Recent agent requests and execution states.</p></div><Activity size={18} className="text-[var(--av-primary)]" /></div>
          {runDataUnavailable ? <p role="status" className="rounded-lg border border-dashed border-[var(--av-border)] p-6 text-center text-sm text-[var(--av-text-muted)]">Agent run history could not be verified.</p> : !agentRuns.length ? <p className="rounded-lg border border-dashed border-[var(--av-border)] p-6 text-center text-sm text-[var(--av-text-muted)]">No agent runs recorded yet.</p> : <div className="space-y-3">{agentRuns.slice(0, 6).map(run => <div key={run.id} className="flex items-start justify-between gap-3"><div className="min-w-0"><p className="truncate text-sm font-medium text-[var(--av-text)]">{run.question}</p><p className="mt-1 text-xs text-[var(--av-text-muted)]">{run.action_type.replaceAll('_', ' ')} · {dateLabel(run.created_at)}</p></div><Status tone={run.status === 'failed' || run.status === 'rejected' ? 'danger' : run.status === 'awaiting_approval' ? 'warning' : run.status === 'verified' ? 'good' : 'neutral'}>{run.status.replaceAll('_', ' ')}</Status></div>)}</div>}
          <Link to="/app/ask" className="mt-4 inline-flex items-center gap-1 text-sm font-medium text-[var(--av-primary)] hover:underline">Open Avenize AI <ArrowRight size={14} /></Link>
        </div>

        <div className="av-card-base min-w-0 p-5">
          <div className="mb-4 flex items-center justify-between"><div><h2 className="font-semibold text-[var(--av-text)]">Needs your approval</h2><p className="mt-0.5 text-xs text-[var(--av-text-muted)]">Pending requests stay in the existing approval engine.</p></div><ShieldCheck size={18} className="text-[var(--av-primary)]" /></div>
          {approvalDataUnavailable ? <p role="status" className="rounded-lg border border-dashed border-[var(--av-border)] p-6 text-center text-sm text-[var(--av-text-muted)]">Approval status could not be verified. Open the approvals workspace to retry.</p> : pendingApprovalCount === 0 ? <div className="flex min-h-28 flex-col items-center justify-center rounded-lg border border-dashed border-[var(--av-border)] p-4 text-center"><CheckCircle2 size={22} className="text-[var(--av-success)]" /><p className="mt-2 text-sm font-medium text-[var(--av-text)]">You're all caught up</p><p className="mt-1 text-xs text-[var(--av-text-muted)]">New approval requests will appear here.</p></div> : <div className="space-y-4">
            {sarahApprovals.map(item => <div key={item.id} className="rounded-lg border border-[var(--av-border)] p-3">
              <div className="flex flex-wrap items-center justify-between gap-2"><Status tone={item.sarah_action_runs?.risk === 'high' || item.sarah_action_runs?.risk === 'critical' ? 'danger' : item.sarah_action_runs?.risk === 'medium' ? 'warning' : 'neutral'}>{item.sarah_action_runs?.risk || 'AI action'} risk</Status><span className="text-xs text-[var(--av-text-muted)]">Expires {dateLabel(item.expires_at)}</span></div>
              <p className="mt-2 text-sm font-medium text-[var(--av-text)]">{item.sarah_action_runs?.question || 'AI action request'}</p>
              <p className="mt-1 text-xs text-[var(--av-text-muted)]">{item.sarah_action_runs?.action_type.replaceAll('_', ' ') || 'Action'} · requester {item.sarah_action_runs?.requester_id.slice(0, 8) || 'unknown'}</p>
              <div className="mt-3 flex flex-wrap gap-2">
                <button type="button" disabled={actingOnApproval !== null} onClick={() => void decideSarahApproval(item.run_id, 'approve')} className="inline-flex h-8 items-center gap-1 rounded-lg bg-[var(--av-primary)] px-3 text-xs font-semibold text-[var(--av-on-primary)] disabled:opacity-50"><CheckCircle2 size={13} /> {actingOnApproval === item.run_id ? 'Saving…' : 'Approve action'}</button>
                <button type="button" disabled={actingOnApproval !== null} onClick={() => void decideSarahApproval(item.run_id, 'reject')} className="inline-flex h-8 items-center gap-1 rounded-lg border border-[var(--av-border)] px-3 text-xs font-medium text-[var(--av-text)] disabled:opacity-50"><CircleAlert size={13} /> Reject</button>
              </div>
            </div>)}
            {approvals.map(item => <div key={item.id} className="flex items-start justify-between gap-3"><div className="min-w-0"><p className="truncate text-sm font-medium text-[var(--av-text)]">{item.entity_name}</p><p className="mt-1 text-xs text-[var(--av-text-muted)]">{item.type.replaceAll('_', ' ')} · {item.requester || 'Team member'} · {dateLabel(item.created_at)}</p></div>{item.amount !== null && <span className="shrink-0 text-sm font-semibold tabular-nums text-[var(--av-text)]">{formatCurrency(item.amount, 'NGN', { maximumFractionDigits: 0 })}</span>}</div>)}
          </div>}
          <Link to="/app/approvals" className="mt-4 inline-flex items-center gap-1 text-sm font-medium text-[var(--av-primary)] hover:underline">Review approvals <ArrowRight size={14} /></Link>
        </div>
      </section>

      <section className="av-card-base p-5">
        <div className="mb-4 flex items-center justify-between"><div><h2 className="font-semibold text-[var(--av-text)]">Agent activity</h2><p className="mt-0.5 text-xs text-[var(--av-text-muted)]">Recent recorded observations and outputs.</p></div><Clock3 size={18} className="text-[var(--av-primary)]" /></div>
        {logDataUnavailable ? <p role="status" className="rounded-lg border border-dashed border-[var(--av-border)] p-6 text-center text-sm text-[var(--av-text-muted)]">Agent activity could not be verified.</p> : !logs.length ? <p className="rounded-lg border border-dashed border-[var(--av-border)] p-6 text-center text-sm text-[var(--av-text-muted)]">No agent activity has been recorded.</p> : <div className="divide-y divide-[var(--av-border)]">{logs.map(log => <div key={log.id} className="flex flex-col gap-1 py-3 sm:flex-row sm:items-start sm:justify-between"><div className="min-w-0"><p className="text-sm text-[var(--av-text)]">{log.summary}</p><p className="mt-1 text-xs text-[var(--av-text-muted)]">{log.ai_agents?.name || 'AI agent'} · {log.output_type} · {log.claim_type || 'Unclassified'}</p></div><div className="flex shrink-0 items-center gap-2"><Status tone={log.human_reviewed ? 'good' : 'neutral'}>{log.human_reviewed ? 'Reviewed' : 'Unreviewed'}</Status><span className="text-xs text-[var(--av-text-muted)]">{dateLabel(log.created_at)}</span></div></div>)}</div>}
      </section>

      <section className="av-card-base p-5">
        <div className="mb-4 flex items-center justify-between"><div><h2 className="font-semibold text-[var(--av-text)]">Agent control history</h2><p className="mt-0.5 text-xs text-[var(--av-text-muted)]">Owner/admin pause and resume events for this business.</p></div><ShieldCheck size={18} className="text-[var(--av-primary)]" /></div>
        {controlEventsUnavailable ? <p role="status" className="rounded-lg border border-dashed border-[var(--av-border)] p-6 text-center text-sm text-[var(--av-text-muted)]">Agent control history could not be verified.</p> : !controlEvents.length ? <p className="rounded-lg border border-dashed border-[var(--av-border)] p-6 text-center text-sm text-[var(--av-text-muted)]">No pause or resume events recorded.</p> : <div className="divide-y divide-[var(--av-border)]">{controlEvents.map(event => <div key={event.id} className="flex flex-col gap-1 py-3 sm:flex-row sm:items-center sm:justify-between"><div className="min-w-0"><p className="text-sm font-medium text-[var(--av-text)]">{event.event_scope === 'business' ? (event.new_is_active ? 'Sarah action claims resumed' : 'Sarah action claims paused') : (event.new_is_active ? 'Agent resumed' : 'Agent paused')} · {(event.agent_id ? agents.find(agent => agent.id === event.agent_id)?.name : null) || (event.event_scope === 'business' ? 'All agents' : 'AI agent')}</p>{event.reason && <p className="mt-1 text-xs text-[var(--av-text-muted)]">{event.reason}</p>}</div><span className="shrink-0 text-xs text-[var(--av-text-muted)]">{dateLabel(event.created_at)}</span></div>)}</div>}
      </section>

      <div className="flex flex-wrap items-center justify-between gap-3 rounded-lg border border-[var(--av-border)] bg-[var(--av-surface-2)] p-4">
        <div className="flex items-start gap-3"><CircleAlert size={18} className="mt-0.5 shrink-0 text-[var(--av-text-muted)]" /><p className="text-xs text-[var(--av-text-muted)]">Time saved and connected-app totals are not shown until Avenize has measured those values from attributable telemetry and verified per-business connection records.</p></div>
        <Link to="/app/workflows" className="inline-flex shrink-0 items-center gap-1 text-sm font-medium text-[var(--av-primary)] hover:underline">Manage workflows <ArrowRight size={14} /></Link>
      </div>
    </main>
  )
}
