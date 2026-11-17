import { useCallback, useEffect, useRef, useState } from 'react'
import AvenizeState from '../components/AvenizeState'
import { AvenizePageHeader } from '../components/AvenizePageHeader'
import { useNavigate } from 'react-router-dom'
import { CheckCircle2, Clock3, GitBranch, Loader2, RotateCcw, Send, ShieldCheck, Sparkles, Square, XCircle } from 'lucide-react'
import { supabase } from '../lib/supabase'
import { useAuth } from '../lib/AuthContext'
import { useActiveBusinessId } from '../lib/BusinessContext'
import { useToast } from '../components/Toast'
import {
  approveSarahAction,
  createSarahPlan,
  executeSarahPlanNode,
  getSarahActionIntent,
  rejectSarahAction,
  requestSarahApproval,
  type SarahPlan,
  type SarahExecutionAction,
} from '../lib/sarahOrchestrator'
import { adjudicateSarahQuestion, type SarahAdjudicationResult } from '../lib/sarahAdjudication'
import { SarahEvidenceCard } from '../components/SarahEvidenceCard'
import { AiAnswer } from '../components/AiAnswer'
import { deriveAssistantState, isAiMessageBusy, type AiMessageState } from '../lib/aiMessageState'
import { businessObjectRoute, type BusinessObject } from '../lib/businessObject'
import { formatDateTime } from '../lib/format'

type Execution = { status: string; evidence: string[]; error?: string; runId?: string }
type Approval = { status: string; runId: string; intent?: ReturnType<typeof getSarahActionIntent> }

interface ChatMessage {
  role: 'user' | 'assistant'
  content: string
  state: AiMessageState
  /** The question this assistant turn answers — makes retry position-independent. */
  question?: string
  provider?: 'native' | 'deterministic'
  sources?: string[]
  confidence?: string
  /** Real business records Sarah resolved from live data. */
  objects?: BusinessObject[]
  plan?: SarahPlan
  adjudication?: SarahAdjudicationResult
  execution?: Execution
  approval?: Approval
}

interface PendingApproval {
  id: string
  requester_id: string
  question: string
  node_id: string
  action_type: string
  action_payload: unknown
  risk: string
  status: string
  expires_at: string | null
  created_at: string
}

const isBusinessContextCurrent = (context: { current: { businessId: string | null; generation: number } }, id: string | null, generation: number) =>
  context.current.businessId === id && context.current.generation === generation

const SUGGESTIONS = [
  'How is my business doing?',
  'What should I focus on right now?',
  'What is putting revenue at risk?',
  'Which customers or invoices need my attention?',
]

const BADGES: Record<string, { label: string; icon: typeof Sparkles }> = {
  native: { label: 'Sarah · native Avenize intelligence', icon: Sparkles },
}

const NODE_LABELS: Record<string, string> = {
  understand: 'Understand',
  'check-data': 'Check live data',
  investigate: 'Investigate',
  delegate: 'Delegate to specialist',
  act: 'Act',
  verify: 'Verify',
}

/** Sarah only executes the bounded action the plan actually describes. */
function actionForPlan(plan: SarahPlan): SarahExecutionAction | undefined {
  if (plan.mode !== 'execute') return undefined
  if (/\bcreate\s+(a\s+)?task\b/i.test(plan.objective)) {
    const title = plan.objective.replace(/^\s*(please\s+)?create\s+(a\s+)?task\s+(to\s+)?/i, '').trim().replace(/[.!?]+$/, '').slice(0, 500) || plan.objective.slice(0, 500)
    return { type: 'create_task', title, description: `Created by Sarah from: ${plan.objective}`, priority: 'medium' }
  }
  return undefined
}

const RISK_TONE: Record<string, string> = {
  low: 'var(--av-text-muted)',
  medium: 'var(--av-warning)',
  high: 'var(--av-danger)',
  critical: 'var(--av-danger)',
}

function PlanCard({
  plan,
  onExecute,
  onRequestApproval,
  executing,
  approval,
}: {
  plan: SarahPlan
  onExecute: () => void
  onRequestApproval: () => void
  executing: boolean
  approval?: Approval
}) {
  const action = actionForPlan(plan)
  const intent = action ? getSarahActionIntent(plan.objective, action) : undefined
  const needsApproval = Boolean(plan.approvalRequired || intent?.requiresApproval)
  const awaiting = approval?.status === 'awaiting_approval'

  return (
    <div className="rounded-xl border border-[var(--av-border)] bg-[var(--av-surface-elevated)] p-3 mt-3">
      <div className="flex items-center justify-between gap-3 mb-2">
        <div className="flex items-center gap-2 text-xs font-semibold text-[var(--av-text)]">
          <GitBranch size={13} className="text-[var(--av-primary)]" aria-hidden="true" /> Sarah plan
        </div>
        <span className="text-[10px] uppercase tracking-wide text-[var(--av-text-muted)]">{plan.mode}</span>
      </div>

      <ol className="space-y-1.5">
        {plan.nodes.map((node, index) => (
          <li key={node.id} className="flex items-center gap-2 text-[11px]">
            <span className="w-5 h-5 rounded-full border border-[var(--av-border)] flex items-center justify-center text-[9px] text-[var(--av-text-muted)]">{index + 1}</span>
            <span className="text-[var(--av-text)]">{NODE_LABELS[node.id] ?? node.id}</span>
            {node.requiresApproval ? (
              <span className="ml-auto inline-flex items-center gap-1 text-[10px] text-[var(--av-text-muted)]">
                <ShieldCheck size={11} aria-hidden="true" /> approval
              </span>
            ) : null}
          </li>
        ))}
      </ol>

      {action && needsApproval ? (
        <div className="mt-3 rounded-lg border border-[var(--av-border)] p-3 space-y-1.5">
          <div className="flex items-center gap-2 text-xs font-semibold text-[var(--av-text)]">
            <ShieldCheck size={13} aria-hidden="true" /> Approval required
          </div>
          {/* The user must see what changes, which record, and what else is affected. */}
          <div className="text-[11px] text-[var(--av-text-muted)]">
            <strong className="text-[var(--av-text)]">What will happen:</strong> {intent?.consequence}
          </div>
          <div className="text-[11px] text-[var(--av-text-muted)]">
            <strong className="text-[var(--av-text)]">Record affected:</strong> {intent?.affectedObject}
          </div>
          <div className="text-[11px] text-[var(--av-text-muted)]">
            <strong className="text-[var(--av-text)]">Risk:</strong>{' '}
            <span style={{ color: RISK_TONE[intent?.risk ?? 'low'] }}>{intent?.risk}</span>
          </div>
          <div className="text-[10px] text-[var(--av-text-muted)]">{intent?.affects}</div>
          <div className="text-[10px] text-[var(--av-text-muted)]">{intent?.rationale}</div>
          {awaiting ? (
            <div className="pt-1 flex items-center gap-1.5 text-[10px] text-[var(--av-text-muted)]">
              <Clock3 size={11} aria-hidden="true" /> Awaiting an authorized approver · {approval!.runId.slice(0, 8)}
            </div>
          ) : (
            <button
              type="button"
              onClick={onRequestApproval}
              disabled={executing}
              className="mt-1 w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-xs font-medium text-[var(--av-text)] hover:border-[var(--av-primary)] hover:text-[var(--av-primary)] disabled:opacity-50 flex items-center justify-center gap-2"
            >
              {executing ? <Loader2 size={13} className="animate-spin" aria-hidden="true" /> : <ShieldCheck size={13} aria-hidden="true" />}
              Request approval
            </button>
          )}
        </div>
      ) : null}

      {action && !needsApproval ? (
        <button
          type="button"
          onClick={onExecute}
          disabled={executing}
          className="mt-3 w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-xs font-medium text-[var(--av-text)] hover:border-[var(--av-primary)] hover:text-[var(--av-primary)] disabled:opacity-50 flex items-center justify-center gap-2"
        >
          {executing ? <Loader2 size={13} className="animate-spin" aria-hidden="true" /> : <CheckCircle2 size={13} aria-hidden="true" />}
          Execute this action
        </button>
      ) : null}

      <p className="mt-2 pt-2 border-t border-[var(--av-border)] text-[10px] text-[var(--av-text-muted)]">
        {needsApproval
          ? 'Approval is checked server-side against your business membership and the action risk — a browser flag is never trusted.'
          : 'Bounded, evidence-first plan · no action is reported complete without verification.'}
      </p>
    </div>
  )
}

export default function AskAvenize() {
  const { staff } = useAuth()
  const activeBusinessId = useActiveBusinessId(staff)
  const { showToast } = useToast()
  const navigate = useNavigate()

  const [messages, setMessages] = useState<ChatMessage[]>([])
  const [input, setInput] = useState(() =>
    typeof window === 'undefined' ? '' : new URLSearchParams(window.location.search).get('q') ?? '',
  )
  const [historyLoaded, setHistoryLoaded] = useState(false)
  const [executingIndex, setExecutingIndex] = useState<number | null>(null)
  const [pendingApprovals, setPendingApprovals] = useState<PendingApproval[]>([])
  const [reviewingRun, setReviewingRun] = useState<string | null>(null)
  const bottomRef = useRef<HTMLDivElement>(null)
  /** In-flight AI request. Held in a ref so Stop works without a re-render. */
  const inFlight = useRef<AbortController | null>(null)
  // Approval inbox reads are independent of chat history. Guard them as well:
  // a slow response from the previous workspace must never leak into this one.
  const approvalsRequestId = useRef(0)
  const businessContextRef = useRef({ businessId: activeBusinessId ?? null, generation: 0 })
  if (businessContextRef.current.businessId !== (activeBusinessId ?? null)) {
    businessContextRef.current = { businessId: activeBusinessId ?? null, generation: businessContextRef.current.generation + 1 }
  }

  const busy = isAiMessageBusy(messages[messages.length - 1]?.state ?? 'complete')

  const loadApprovals = useCallback(async () => {
    const requestId = ++approvalsRequestId.current
    const requestedBusinessId = activeBusinessId ?? null
    const contextGeneration = businessContextRef.current.generation
    if (!requestedBusinessId || !staff?.user_id) {
      setPendingApprovals([])
      return
    }
    const { data: activeStaff, error: staffError } = await supabase
      .from('staff')
      .select('id')
      .eq('user_id', staff.user_id)
      .eq('business_id', requestedBusinessId)
      .eq('is_active', true)
      .maybeSingle()
    if (requestId !== approvalsRequestId.current || !isBusinessContextCurrent(businessContextRef,requestedBusinessId, contextGeneration)) return
    if (staffError || !activeStaff?.id) {
      setPendingApprovals([])
      return
    }
    const { data, error } = await supabase
      .from('sarah_action_runs')
      .select('id,requester_id,question,node_id,action_type,action_payload,risk,status,expires_at,created_at')
      .eq('business_id', requestedBusinessId)
      .eq('status', 'awaiting_approval')
      .neq('requester_id', activeStaff.id)
      .order('created_at', { ascending: true })
      .limit(20)
    if (requestId !== approvalsRequestId.current || !isBusinessContextCurrent(businessContextRef,requestedBusinessId, contextGeneration)) return
    if (error) {
      console.warn('[sarah-approvals]', error.message)
      return
    }
    setPendingApprovals((data ?? []) as PendingApproval[])
  }, [activeBusinessId, staff?.user_id])

  useEffect(() => {
    let cancelled = false
    const requestedBusinessId = activeBusinessId ?? null
    const contextGeneration = businessContextRef.current.generation
    const isCurrentHistory = () => Boolean(requestedBusinessId && isBusinessContextCurrent(businessContextRef,requestedBusinessId, contextGeneration))
    setHistoryLoaded(false)
    setMessages([])
    setPendingApprovals([])
    setExecutingIndex(null)
    setReviewingRun(null)
    if (!activeBusinessId || !staff?.user_id) {
      setHistoryLoaded(true)
      return () => { cancelled = true }
    }
    supabase
      .from('copilot_messages')
      .select('role,content,provider,sources')
      .eq('user_id', staff.user_id)
      .eq('business_id', requestedBusinessId)
      .order('created_at', { ascending: false })
      .limit(20)
      .then(({ data, error }) => {
        // A workspace/account switch can finish a previous history request
        // after the new one. Never let that stale response replace this chat.
        if (cancelled || !isCurrentHistory()) return
        if (error) {
          console.warn('[sarah-history]', error.message)
          showToast('Recent conversation history could not be restored.', 'error')
        } else if (data?.length) {
          setMessages(
            data
              .reverse()
              .map((m: { role: string; content: string; provider?: string; sources?: string[] }) => ({
                role: m.role === 'user' ? ('user' as const) : ('assistant' as const),
                content: m.content,
                state: 'complete' as AiMessageState,
                provider: m.provider === 'native' ? ('native' as const) : undefined,
                sources: m.sources ?? undefined,
              })),
          )
        }
      })
      .catch((error) => {
        if (!cancelled && isCurrentHistory()) {
          console.warn('[sarah-history]', error)
          showToast('Recent conversation history could not be restored.', 'error')
        }
      })
      .finally(() => {
        if (!cancelled && isCurrentHistory()) setHistoryLoaded(true)
      })
    void loadApprovals()
    return () => {
      cancelled = true
      approvalsRequestId.current += 1
      inFlight.current?.abort()
    }
  }, [activeBusinessId, staff?.user_id, loadApprovals, showToast])

  useEffect(() => {
    bottomRef.current?.scrollIntoView({ behavior: 'smooth' })
  }, [messages])

  /** Stop generation. The request is aborted and the turn settles as cancelled. */
  const stop = () => {
    // Keep the active controller registered until its async turn settles.
    // Clearing it here lets a second ask start while the first is unwinding;
    // the first turn's finally block could then clear the second turn's ref.
    inFlight.current?.abort()
  }

  const executeTask = async (index: number, plan: SarahPlan) => {
    const contextGeneration = businessContextRef.current.generation
    const action = actionForPlan(plan)
    const mutationBusinessId = activeBusinessId
    if (!action || !mutationBusinessId || executingIndex !== null) return
    setExecutingIndex(index)
    try {
      const result = await executeSarahPlanNode(plan.objective, 'act', action, undefined, mutationBusinessId)
      if (!isBusinessContextCurrent(businessContextRef,mutationBusinessId, contextGeneration)) return
      setMessages((m) => m.map((msg, i) => (i === index ? { ...msg, execution: result } : msg)))
      if (result.status === 'verified') showToast('Sarah completed the action and verified it.', 'success')
      else showToast(result.error || 'Sarah could not complete that action.', 'error')
    } catch (e) {
      if (isBusinessContextCurrent(businessContextRef,mutationBusinessId, contextGeneration)) showToast(e instanceof Error ? e.message : 'Sarah could not execute that action.', 'error')
    } finally {
      if (isBusinessContextCurrent(businessContextRef,mutationBusinessId, contextGeneration)) setExecutingIndex(null)
    }
  }

  const requestApprovalFor = async (index: number, plan: SarahPlan) => {
    const contextGeneration = businessContextRef.current.generation
    const action = actionForPlan(plan)
    const mutationBusinessId = activeBusinessId
    if (!action || !mutationBusinessId || executingIndex !== null) return
    setExecutingIndex(index)
    try {
      const intent = getSarahActionIntent(plan.objective, action)
      const result = await requestSarahApproval(plan.objective, 'act', action, intent, mutationBusinessId)
      if (!isBusinessContextCurrent(businessContextRef,mutationBusinessId, contextGeneration)) return
      setMessages((m) => m.map((msg, i) => (i === index ? { ...msg, approval: { status: result.status, runId: result.runId, intent } } : msg)))
      showToast('Sarah submitted the action for authorized approval.', 'success')
      await loadApprovals()
    } catch (e) {
      if (isBusinessContextCurrent(businessContextRef,mutationBusinessId, contextGeneration)) showToast(e instanceof Error ? e.message : 'Sarah could not request approval.', 'error')
    } finally {
      if (isBusinessContextCurrent(businessContextRef,mutationBusinessId, contextGeneration)) setExecutingIndex(null)
    }
  }

  const reviewApproval = async (run: PendingApproval, approve: boolean) => {
    const contextGeneration = businessContextRef.current.generation
    const mutationBusinessId = activeBusinessId
    if (!mutationBusinessId || reviewingRun) return
    setReviewingRun(run.id)
    try {
      if (!isBusinessContextCurrent(businessContextRef,mutationBusinessId, contextGeneration)) return
      if (approve) await approveSarahAction(run.id, mutationBusinessId)
      else await rejectSarahAction(run.id, 'Declined by authorized approver.', mutationBusinessId)
      if (!isBusinessContextCurrent(businessContextRef,mutationBusinessId, contextGeneration)) return
      showToast(approve ? 'Sarah action approved.' : 'Sarah action declined.', 'success')
      await loadApprovals()
    } catch (e) {
      if (isBusinessContextCurrent(businessContextRef,mutationBusinessId, contextGeneration)) showToast(e instanceof Error ? e.message : 'Approval could not be completed.', 'error')
    } finally {
      if (isBusinessContextCurrent(businessContextRef,mutationBusinessId, contextGeneration)) setReviewingRun(null)
    }
  }

  /**
   * Ask Sarah. The assistant turn is created up-front as `thinking` so the user
   * always sees a state, and it settles into complete / error / cancelled —
   * never silently disappears.
   */
  const ask = async (question: string) => {
    const requestedBusinessId = activeBusinessId ?? null
    const contextGeneration = businessContextRef.current.generation
    const isCurrentTurn = () => Boolean(requestedBusinessId && isBusinessContextCurrent(businessContextRef,requestedBusinessId, contextGeneration))
    const q = question.trim()
    if (!q || inFlight.current || !historyLoaded) return
    setInput('')

    const assistantIndex = { current: -1 }
    setMessages((m) => {
      const next: ChatMessage[] = [...m, { role: 'user', content: q, state: 'complete' }]
      assistantIndex.current = next.length
      next.push({ role: 'assistant', content: '', state: 'thinking', question: q })
      return next
    })

    const controller = new AbortController()
    inFlight.current = controller

    const settle = (patch: Partial<ChatMessage>) => {
      if (!isCurrentTurn()) return
      setMessages((m) => m.map((msg, i) => (i === assistantIndex.current ? { ...msg, ...patch } : msg)))
    }

    try {
      const { data: { session } } = await supabase.auth.getSession()
      if (!isCurrentTurn()) return
      if (!session?.access_token) {
        showToast('Your session has expired. Please sign in again.', 'error')
        settle({ state: 'error', content: '' })
        return
      }

      let plan: SarahPlan | undefined
      try {
        plan = await createSarahPlan(q, [], requestedBusinessId ?? undefined)
      } catch (e) {
        console.warn('[sarah-plan]', e)
      }
      if (!isCurrentTurn()) return
      // Stop was pressed while the plan was being built — do not spend another
      // round trip on the answer.
      if (controller.signal.aborted) {
        settle({ state: 'cancelled', content: '' })
        return
      }

      const base = import.meta.env.VITE_SUPABASE_URL as string
      const res = await fetch(`${base}/functions/v1/ask-avenize`, {
        method: 'POST',
        headers: {
          apikey: import.meta.env.VITE_SUPABASE_ANON_KEY as string,
          Authorization: `Bearer ${session.access_token}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({ question: q, business_id: requestedBusinessId }),
        signal: controller.signal,
      })

      if (!isCurrentTurn()) return
      let data: { answer?: string; sources?: string[]; confidence?: string; provider?: string; objects?: BusinessObject[]; error?: string } = {}
      try {
        data = await res.json()
      } catch {
        data = {}
      }

      if (!res.ok || data.error) {
        showToast(data.error || 'Sarah could not answer right now.', 'error')
        settle({ state: 'error', content: '' })
        return
      }

      if (!isCurrentTurn()) return
      let adjudication: SarahAdjudicationResult | undefined
      try {
        adjudication = await adjudicateSarahQuestion(q, requestedBusinessId ?? undefined)
      } catch (e) {
        console.warn('[sarah-adjudicate]', e)
      }

      if (!isCurrentTurn()) return
      settle({
        state: 'complete',
        content: data.answer ?? '',
        provider: data.provider === 'native' ? 'native' : undefined,
        sources: data.sources,
        confidence: data.confidence,
        objects: Array.isArray(data.objects) ? data.objects : undefined,
        plan,
        adjudication,
      })
    } catch (e) {
      // An aborted request is the user's choice, not a failure.
      if (e instanceof DOMException && e.name === 'AbortError') {
        settle({ state: 'cancelled', content: '' })
        return
      }
      if (!isCurrentTurn()) return
      console.error('[ask-avenize]', e)
      showToast('Sarah could not answer right now.', 'error')
      settle({ state: 'error', content: '' })
    } finally {
      // An aborted/older turn must never clear a newer request controller.
      if (inFlight.current === controller) inFlight.current = null
    }
  }

  /** Retry re-asks the exact question that failed, dropping its error turn. */
  const retry = (index: number) => {
    const failed = messages[index]
    if (!failed?.question) return
    // Remove both halves of the failed turn before replaying it; otherwise the
    // original user prompt remains and retry appends a duplicate prompt.
    setMessages((m) => m.filter((message, i) => {
      if (i === index) return false
      if (i === index - 1 && message.role === 'user') return false
      return true
    }))
    void ask(failed.question)
  }

  const clearConversation = async () => {
    const requestedBusinessId = activeBusinessId ?? null
    const contextGeneration = businessContextRef.current.generation
    const isCurrentClear = () => Boolean(requestedBusinessId && isBusinessContextCurrent(businessContextRef, requestedBusinessId, contextGeneration))
    if (!staff?.user_id || !requestedBusinessId) {
      showToast('Select an active business and sign in again to clear your saved conversation.', 'error')
      return
    }
    // Stop the current turn only after validating the captured workspace.
    inFlight.current?.abort()
    const { error } = await supabase.from('copilot_messages').delete()
      .eq('user_id', staff.user_id)
      .eq('business_id', requestedBusinessId)
    // A workspace switch while the delete is in flight must not clear the
    // newly selected business's chat or surface a stale success/error toast.
    if (!isCurrentClear()) return
    if (error) {
      console.error('[sarah-history-clear]', error)
      showToast('Your saved conversation could not be cleared. Please try again.', 'error')
      return
    }
    setMessages([])
    showToast('Conversation history cleared.', 'success')
  }

  const openObject = (object: BusinessObject) => navigate(object.route || businessObjectRoute(object.type, null))

  return (
    <div className="max-w-2xl mx-auto p-4 md:p-6 flex flex-col av-full-height av-full-height-app">
      <AvenizePageHeader title={<><Sparkles size={20} className="text-[var(--av-primary)]" aria-hidden="true" /> Sarah</>} description="Your Avenize business operating assistant — grounded in your live business data.">
        {messages.length > 0 ? (
          <button
            onClick={clearConversation}
            className="min-h-11 min-w-11 rounded-lg text-[var(--av-text-muted)] hover:bg-[var(--av-surface-2)]"
            aria-label="Clear conversation view"
            title="Clear view"
          >
            <RotateCcw size={16} aria-hidden="true" />
          </button>
        ) : null}
      </AvenizePageHeader>

      {pendingApprovals.length > 0 ? (
        <div className="mb-3 rounded-xl border border-[var(--av-border)] bg-[var(--av-surface-elevated)] p-3">
          <div className="flex items-center gap-2 text-xs font-semibold text-[var(--av-text)] mb-2">
            <ShieldCheck size={13} className="text-[var(--av-primary)]" aria-hidden="true" /> Sarah approvals
          </div>
          <div className="space-y-2">
            {pendingApprovals.map((run) => (
              <div key={run.id} className="rounded-lg border border-[var(--av-border)] p-3">
                <div className="text-xs text-[var(--av-text)] font-medium">
                  {run.action_type.replace('_', ' ')} · {run.risk} risk
                </div>
                <div className="text-[11px] text-[var(--av-text-muted)] mt-1">{run.question}</div>
                <div className="text-[10px] text-[var(--av-text-muted)] mt-1">
                  Record: {run.action_type === 'create_task' ? 'Tasks' : run.action_type === 'update_deal' ? 'Deals' : 'Notifications'} · Approval expires{' '}
                  {run.expires_at ? formatDateTime(new Date(run.expires_at)) : 'soon'}
                </div>
                <div className="flex gap-2 mt-2">
                  <button
                    disabled={reviewingRun === run.id}
                    onClick={() => reviewApproval(run, true)}
                    className="flex-1 min-h-11 rounded-lg px-3 py-2 text-xs border border-[var(--av-border)] text-[var(--av-text)] hover:border-[var(--av-primary)] flex items-center justify-center gap-1.5 disabled:opacity-50"
                  >
                    <CheckCircle2 size={12} aria-hidden="true" /> Approve
                  </button>
                  <button
                    disabled={reviewingRun === run.id}
                    onClick={() => reviewApproval(run, false)}
                    className="flex-1 min-h-11 rounded-lg px-3 py-2 text-xs border border-[var(--av-border)] text-[var(--av-text)] hover:border-[var(--av-primary)] flex items-center justify-center gap-1.5 disabled:opacity-50"
                  >
                    <XCircle size={12} aria-hidden="true" /> Decline
                  </button>
                </div>
              </div>
            ))}
          </div>
        </div>
      ) : null}

      <div className="av-card flex-1 overflow-y-auto p-4 space-y-4" aria-live="polite" aria-busy={busy}>
        {!historyLoaded ? <AvenizeState compact kind="loading" title="Loading your conversation" description="Restoring your recent Sarah context." /> : null}

        {messages.length === 0 && historyLoaded ? (
          <div className="h-full flex flex-col items-center justify-center text-center space-y-4 py-8">
            <div className="w-12 h-12 rounded-2xl flex items-center justify-center" style={{ background: 'var(--av-primary)' }}>
              <Sparkles size={22} className="text-[var(--av-on-primary)]" aria-hidden="true" />
            </div>
            <div>
              <p className="text-sm font-medium text-[var(--av-text)]">Sarah is ready</p>
              <p className="text-xs text-[var(--av-text-muted)] mt-1 max-w-sm">
                Ask what is happening, what matters most, what is at risk, or what should happen next.
              </p>
            </div>
            <div className="flex flex-wrap justify-center gap-2 max-w-md">
              {SUGGESTIONS.map((s) => (
                <button
                  key={s}
                  onClick={() => ask(s)}
                  className="min-h-11 text-xs px-3 py-2 rounded-full border border-[var(--av-border)] text-[var(--av-text)] hover:border-[var(--av-primary)] hover:text-[var(--av-primary)] transition"
                >
                  {s}
                </button>
              ))}
            </div>
          </div>
        ) : null}

        {messages.map((m, i) =>
          m.role === 'user' ? (
            <div key={i} className="flex justify-end">
              <div className="max-w-[85%] rounded-2xl px-4 py-3 text-sm bg-[var(--av-primary)] text-[var(--av-on-primary)]">
                <p className="whitespace-pre-wrap">{m.content}</p>
              </div>
            </div>
          ) : (
            <div key={i} className="flex justify-start">
              <div className="max-w-[85%] rounded-2xl px-4 py-3 bg-[var(--av-surface-2)]">
                <AiAnswer
                  state={m.state}
                  content={m.content}
                  sources={m.sources}
                  objects={m.objects}
                  onRetry={m.state === 'error' || m.state === 'cancelled' ? () => retry(i) : undefined}
                  onOpenObject={openObject}
                  onObjectAction={(object) => openObject(object)}
                >
                  {m.adjudication ? <SarahEvidenceCard result={m.adjudication} /> : null}
                  {m.plan ? (
                    <PlanCard
                      plan={m.plan}
                      onExecute={() => executeTask(i, m.plan!)}
                      onRequestApproval={() => requestApprovalFor(i, m.plan!)}
                      executing={executingIndex === i}
                      approval={m.approval}
                    />
                  ) : null}
                  {m.execution ? (
                    <div className="mt-3 rounded-lg border border-[var(--av-border)] p-2 text-[11px]">
                      {m.execution.status === 'verified' ? (
                        <span className="text-[var(--av-primary)]">Verified · {m.execution.evidence.join(' · ')}</span>
                      ) : (
                        <span className="text-[var(--av-text-muted)]">{m.execution.error || m.execution.status}</span>
                      )}
                    </div>
                  ) : null}
                  {m.provider && BADGES[m.provider] ? (
                    <div className="flex items-center gap-1.5 mt-2 pt-2 border-t border-[var(--av-border)]">
                      {(() => {
                        const I = BADGES[m.provider!].icon
                        return <I size={11} className="text-[var(--av-text-muted)]" aria-hidden="true" />
                      })()}
                      <span className="text-[10px] text-[var(--av-text-muted)]">{BADGES[m.provider].label}</span>
                    </div>
                  ) : null}
                </AiAnswer>
              </div>
            </div>
          ),
        )}
        <div ref={bottomRef} />
      </div>

      <form
        className="mt-3 flex gap-2"
        onSubmit={(e) => {
          e.preventDefault()
          ask(input)
        }}
      >
        <input
          value={input}
          onChange={(e) => setInput(e.target.value)}
          placeholder="Ask Sarah about your business…"
          aria-label="Ask Sarah about your business"
          className="flex-1 rounded-xl border border-[var(--av-border)] px-4 py-3 text-sm bg-[var(--av-surface-elevated)] focus:outline-none focus:ring-2 focus:ring-[var(--av-primary)]"
          maxLength={2000}
        />
        {busy ? (
          <button
            type="button"
            onClick={stop}
            className="rounded-xl px-4 py-3 border border-[var(--av-border)] text-[var(--av-text)] flex items-center gap-2"
            aria-label="Stop Sarah"
          >
            <Square size={14} aria-hidden="true" /> Stop
          </button>
        ) : (
          <button
            type="submit"
            disabled={!input.trim() || !historyLoaded}
            className="rounded-xl px-4 py-3 text-white disabled:opacity-50"
            style={{ background: 'var(--av-gradient)' }}
            aria-label="Send question to Sarah"
          >
            <Send size={16} aria-hidden="true" />
          </button>
        )}
      </form>
    </div>
  )
}