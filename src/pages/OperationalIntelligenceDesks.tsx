import { useCallback, useEffect, useMemo, useState } from 'react'
import { AlertTriangle, ArrowRight, CheckCircle2, ClipboardCheck, Clock3, DollarSign, FileWarning, Filter, History, RefreshCw, ShieldCheck, Ship, UserRoundCheck, Users, XCircle } from 'lucide-react'
import { Badge } from '../components/ui/badge'
import { Button } from '../components/ui/button'
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from '../components/ui/card'
import { supabase } from '../lib/supabase'
import { useBusiness } from '../lib/BusinessContext'

type DeskId = 'port' | 'coi' | 'churn'
type CaseStatus = 'open' | 'acknowledged' | 'in_progress' | 'resolved' | 'dismissed'
type Severity = 'low' | 'medium' | 'high' | 'critical'

type DeskCase = {
  id: string
  business_id: string
  desk: DeskId
  signal_type: string
  status: CaseStatus
  severity: Severity
  title: string
  description: string | null
  amount_at_risk: number
  currency: string
  owner_user_id: string | null
  source_type: string | null
  source_id: string | null
  due_at: string | null
  resolved_at: string | null
  root_cause: string | null
  next_action: string | null
  outcome: string | null
  recovery_amount: number
  recovery_currency: string | null
  acknowledged_at: string | null
  started_at: string | null
  outcome_at: string | null
  metadata: Record<string, unknown>
  created_at: string
  updated_at: string
}

type CaseAction = {
  id: string
  action_type: string
  from_status: string | null
  to_status: string | null
  actor_user_id: string
  owner_user_id: string | null
  note: string | null
  recovery_amount: number | null
  recovery_currency: string | null
  created_at: string
}

type Desk = {
  id: DeskId
  title: string
  eyebrow: string
  description: string
  icon: typeof Ship
  accent: string
  signals: string[]
  emptyTitle: string
  emptyDescription: string
}

const desks: Desk[] = [
  { id: 'port', title: 'Detention & Demurrage Port Audit Desk', eyebrow: 'Cost leakage', description: 'Continuously reconcile shipment events, free time, rates and invoices to surface avoidable port charges and build dispute-ready evidence.', icon: Ship, accent: 'bg-sky-50 text-sky-700', signals: ['Free-time expiry', 'Event mismatch', 'Rate anomaly', 'Invoice exception'], emptyTitle: 'No port exceptions have been recorded', emptyDescription: 'This queue is live but stays empty until shipment, port or invoice workflows write a detected exception.' },
  { id: 'coi', title: 'Subcontractor COI Compliance Desk', eyebrow: 'Exposure control', description: 'Track certificates, coverage requirements and expiration windows before an uninsured subcontractor becomes an operational or liability problem.', icon: ShieldCheck, accent: 'bg-emerald-50 text-emerald-700', signals: ['Expiring soon', 'Expired', 'Missing COI', 'Coverage gap'], emptyTitle: 'No compliance exceptions have been recorded', emptyDescription: 'This queue is live but stays empty until subcontractor and certificate workflows write a detected exception.' },
  { id: 'churn', title: 'Involuntary Churn & Silent Recovery Desk', eyebrow: 'Revenue recovery', description: 'Detect payment failure, inactivity and declining customer signals early, then turn them into owned recovery actions before revenue becomes lost.', icon: RefreshCw, accent: 'bg-violet-50 text-violet-700', signals: ['Payment failure', 'Usage decline', 'Dormant account', 'Contract risk'], emptyTitle: 'No recovery cases have been recorded', emptyDescription: 'This queue is live but stays empty until customer, billing or activity workflows write a detected recovery case.' },
]

const signalIcons = [AlertTriangle, Clock3, FileWarning, XCircle]

function Metric({ label, value, icon: Icon, tone = '' }: { label: string; value: string; icon: typeof DollarSign; tone?: string }) {
  return <Card className="min-w-0"><CardContent className="flex items-center justify-between gap-4 pt-5"><div><p className="text-xs font-medium text-[var(--av-text-muted)]">{label}</p><p className="mt-1 text-2xl font-semibold tracking-tight text-[var(--av-text)]">{value}</p></div><div className={`flex h-10 w-10 shrink-0 items-center justify-center rounded-xl ${tone || 'bg-[var(--av-surface-muted)] text-[var(--av-text)]'}`}><Icon size={18} /></div></CardContent></Card>
}

function formatMoney(value: number, currency: string) {
  try { return new Intl.NumberFormat(undefined, { style: 'currency', currency, maximumFractionDigits: 0 }).format(value) } catch { return `${currency} ${Math.round(value).toLocaleString()}` }
}

function relativeDate(value: string | null) {
  if (!value) return 'No due date'
  const date = new Date(value)
  if (Number.isNaN(date.getTime())) return 'Invalid date'
  const days = Math.ceil((date.getTime() - Date.now()) / 86400000)
  if (days < 0) return `${Math.abs(days)}d overdue`
  if (days === 0) return 'Due today'
  if (days === 1) return 'Due tomorrow'
  return `Due in ${days}d`
}

export default function OperationalIntelligenceDesks() {
  const { activeBusinessId, loading: businessLoading } = useBusiness()
  const [active, setActive] = useState<DeskId>('port')
  const [filter, setFilter] = useState('all')
  const [cases, setCases] = useState<DeskCase[]>([])
  const [selectedCaseId, setSelectedCaseId] = useState<string | null>(null)
  const [actions, setActions] = useState<CaseAction[]>([])
  const [currentUserId, setCurrentUserId] = useState<string | null>(null)
  const [loading, setLoading] = useState(true)
  const [actionLoading, setActionLoading] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const [actionError, setActionError] = useState<string | null>(null)
  const [note, setNote] = useState('')
  const [rootCause, setRootCause] = useState('')
  const [nextAction, setNextAction] = useState('')
  const [outcome, setOutcome] = useState('')
  const [recoveryAmount, setRecoveryAmount] = useState('')
  const desk = desks.find((item) => item.id === active) ?? desks[0]
  const Icon = desk.icon

  const loadCases = useCallback(async () => {
    if (!activeBusinessId) { setCases([]); setLoading(false); return }
    setLoading(true)
    setError(null)
    const { data, error: queryError } = await supabase
      .from('operational_intelligence_cases')
      .select('id,business_id,desk,signal_type,status,severity,title,description,amount_at_risk,currency,owner_user_id,source_type,source_id,due_at,resolved_at,root_cause,next_action,outcome,recovery_amount,recovery_currency,acknowledged_at,started_at,outcome_at,metadata,created_at,updated_at')
      .eq('business_id', activeBusinessId)
      .eq('desk', active)
      .order('created_at', { ascending: false })
      .limit(100)
    if (queryError) { setError(queryError.message); setCases([]) } else { setCases((data ?? []) as DeskCase[]) }
    setLoading(false)
  }, [active, activeBusinessId])

  const loadActions = useCallback(async (caseId: string | null) => {
    if (!caseId) { setActions([]); return }
    const { data, error: queryError } = await supabase.from('operational_intelligence_case_actions').select('id,action_type,from_status,to_status,actor_user_id,owner_user_id,note,recovery_amount,recovery_currency,created_at').eq('case_id', caseId).order('created_at', { ascending: false }).limit(50)
    if (!queryError) setActions((data ?? []) as CaseAction[])
  }, [])

  useEffect(() => { void loadCases() }, [loadCases])
  useEffect(() => { void supabase.auth.getUser().then(({ data }) => setCurrentUserId(data.user?.id ?? null)) }, [])
  useEffect(() => { void loadActions(selectedCaseId) }, [loadActions, selectedCaseId])

  useEffect(() => {
    if (!activeBusinessId) return
    const channel = supabase.channel(`oi-desk-${activeBusinessId}-${active}`).on('postgres_changes', { event: '*', schema: 'public', table: 'operational_intelligence_cases', filter: `business_id=eq.${activeBusinessId}` }, () => { void loadCases() }).subscribe()
    return () => { void supabase.removeChannel(channel) }
  }, [activeBusinessId, active, loadCases])

  const filteredCases = useMemo(() => filter === 'all' ? cases : cases.filter(item => item.signal_type === filter), [cases, filter])
  const selectedCase = cases.find(item => item.id === selectedCaseId) ?? null
  const openCases = cases.filter(item => !['resolved', 'dismissed'].includes(item.status))
  const valueAtRisk = openCases.reduce((sum, item) => sum + Number(item.amount_at_risk || 0), 0)
  const recoveredValue = cases.reduce((sum, item) => sum + Number(item.recovery_amount || 0), 0)
  const recoveryOpportunities = cases.filter(item => active === 'churn' && !['resolved', 'dismissed'].includes(item.status)).length
  const assignedActions = openCases.filter(item => Boolean(item.owner_user_id)).length
  const currencies = new Set(openCases.map(item => item.currency).filter(Boolean))
  const riskValue = currencies.size <= 1 ? formatMoney(valueAtRisk, [...currencies][0] ?? 'NGN') : `${currencies.size} currencies`
  const signalRows = useMemo(() => desk.signals.map((signal, index) => ({ signal, icon: signalIcons[index], count: cases.filter(item => item.signal_type === signal).length })), [cases, desk])

  const selectDesk = (id: DeskId) => { setActive(id); setFilter('all'); setSelectedCaseId(null) }

  const runTransition = async (status: CaseStatus | null, extra: { owner?: string | null } = {}) => {
    if (!selectedCaseId) return
    setActionLoading(true); setActionError(null)
    const { error: rpcError } = await supabase.rpc('transition_operational_intelligence_case', {
      p_case_id: selectedCaseId,
      p_status: status,
      p_owner_user_id: extra.owner ?? null,
      p_root_cause: rootCause.trim() || null,
      p_next_action: nextAction.trim() || null,
      p_outcome: outcome.trim() || null,
      p_recovery_amount: recoveryAmount.trim() ? Number(recoveryAmount) : null,
      p_recovery_currency: recoveryAmount.trim() ? (selectedCase?.recovery_currency || selectedCase?.currency || 'NGN') : null,
      p_note: note.trim() || null,
    })
    if (rpcError) setActionError(rpcError.message)
    else { setNote(''); await loadCases(); await loadActions(selectedCaseId) }
    setActionLoading(false)
  }

  const claimCase = () => currentUserId ? void runTransition(null, { owner: currentUserId }) : setActionError('Your signed-in user could not be identified.')

  useEffect(() => {
    if (!selectedCase) return
    setRootCause(selectedCase.root_cause ?? '')
    setNextAction(selectedCase.next_action ?? '')
    setOutcome(selectedCase.outcome ?? '')
    setRecoveryAmount(selectedCase.recovery_amount ? String(selectedCase.recovery_amount) : '')
    setActionError(null)
  }, [selectedCaseId, selectedCase?.id])

  return (
    <div className="min-h-full bg-[var(--av-background,#f8fafc)] px-4 py-6 md:px-6 lg:px-8">
      <div className="mx-auto max-w-[1500px] space-y-6">
        <div className="flex flex-col gap-4 lg:flex-row lg:items-end lg:justify-between">
          <div className="max-w-3xl"><div className="flex items-center gap-2 text-xs font-semibold uppercase tracking-[0.14em] text-[var(--av-primary)]"><ClipboardCheck size={15} /> Operational intelligence</div><h1 className="mt-2 text-2xl font-semibold tracking-tight text-[var(--av-text)] md:text-3xl">Exception-to-outcome desks</h1><p className="mt-2 max-w-2xl text-sm leading-6 text-[var(--av-text-muted)]">Avenize watches business signals, identifies exposure or leakage, assigns the next move and measures the resulting recovery. These desks are designed for action, not reporting.</p></div>
          <div className="flex flex-wrap gap-2"><Button variant="outline"><Filter size={15} /> Filters</Button><Button variant="outline" onClick={() => void loadCases()} disabled={loading || businessLoading}><RefreshCw size={15} className={loading ? 'animate-spin' : ''} /> Refresh signals</Button></div>
        </div>

        <div className="grid gap-3 md:grid-cols-2 xl:grid-cols-4">
          <Metric label="Open exceptions" value={loading ? '…' : String(openCases.length)} icon={AlertTriangle} tone="bg-amber-50 text-amber-700" />
          <Metric label="Value at risk" value={loading ? '…' : riskValue} icon={DollarSign} tone="bg-rose-50 text-rose-700" />
          <Metric label="Recovery opportunities" value={loading ? '…' : String(recoveryOpportunities)} icon={RefreshCw} tone="bg-violet-50 text-violet-700" />
          <Metric label="Recovered value" value={loading ? '…' : formatMoney(recoveredValue, cases[0]?.recovery_currency || cases[0]?.currency || 'NGN')} icon={CheckCircle2} tone="bg-emerald-50 text-emerald-700" />
        </div>

        <Card><CardContent className="p-2"><div className="grid gap-2 md:grid-cols-3">{desks.map((item) => { const ItemIcon = item.icon; const selected = item.id === active; return <button key={item.id} onClick={() => selectDesk(item.id)} className={`rounded-xl p-4 text-left transition-colors ${selected ? 'bg-[var(--av-surface-muted)] ring-1 ring-[var(--av-border)]' : 'hover:bg-[var(--av-surface-muted)]'}`} aria-pressed={selected}><div className="flex items-start justify-between gap-3"><span className={`flex h-9 w-9 items-center justify-center rounded-lg ${item.accent}`}><ItemIcon size={17} /></span>{selected && <Badge variant="secondary">Active desk</Badge>}</div><p className="mt-3 text-[11px] font-semibold uppercase tracking-wider text-[var(--av-text-muted)]">{item.eyebrow}</p><p className="mt-1 text-sm font-semibold text-[var(--av-text)]">{item.title}</p></button> })}</div></CardContent></Card>

        {error && <Card className="border-red-200 bg-red-50/50"><CardContent className="flex flex-col gap-3 p-4 sm:flex-row sm:items-center sm:justify-between"><div><p className="text-sm font-semibold text-red-800">Could not load live desk data</p><p className="mt-1 text-xs text-red-700">{error}</p></div><Button variant="outline" size="sm" onClick={() => void loadCases()}>Retry</Button></CardContent></Card>}

        <div className="grid gap-6 xl:grid-cols-[minmax(0,1fr)_390px]">
          <Card><CardHeader className="border-b border-[var(--av-border)]"><div className="flex flex-col gap-3 sm:flex-row sm:items-start sm:justify-between"><div><div className="flex items-center gap-2"><span className={`flex h-9 w-9 items-center justify-center rounded-lg ${desk.accent}`}><Icon size={17} /></span><div><CardTitle>{desk.title}</CardTitle><CardDescription>{desk.description}</CardDescription></div></div></div><Badge variant="outline">Live tenant queue</Badge></div><div className="flex flex-wrap gap-2 pt-3">{(['all', ...desk.signals] as string[]).map(item => <button key={item} onClick={() => setFilter(item)} className={`rounded-full border px-3 py-1.5 text-xs font-medium transition-colors ${filter === item ? 'border-[var(--av-primary)] bg-[var(--av-primary)] text-white' : 'border-[var(--av-border)] text-[var(--av-text-muted)] hover:bg-[var(--av-surface-muted)]'}`}>{item === 'all' ? 'All signals' : item}</button>)}</div></CardHeader>
            <CardContent className="p-0">{loading ? <div className="flex min-h-[300px] items-center justify-center text-sm text-[var(--av-text-muted)]"><RefreshCw size={17} className="mr-2 animate-spin" /> Loading live cases…</div> : filteredCases.length ? <div className="divide-y divide-[var(--av-border)]">{filteredCases.map(item => <button key={item.id} type="button" onClick={() => setSelectedCaseId(item.id)} className={`block w-full p-5 text-left transition-colors hover:bg-[var(--av-surface-muted)] ${selectedCaseId === item.id ? 'bg-[var(--av-surface-muted)]' : ''}`}><div className="flex flex-col gap-3 md:flex-row md:items-start md:justify-between"><div className="min-w-0"><div className="flex flex-wrap items-center gap-2"><Badge variant={item.severity === 'critical' || item.severity === 'high' ? 'destructive' : 'secondary'}>{item.severity}</Badge><Badge variant="outline">{item.signal_type}</Badge><Badge variant="outline">{item.status.replace('_', ' ')}</Badge>{item.owner_user_id && <Badge variant="outline">Assigned</Badge>}</div><h2 className="mt-2 text-sm font-semibold text-[var(--av-text)]">{item.title}</h2>{item.description && <p className="mt-1 text-sm leading-6 text-[var(--av-text-muted)]">{item.description}</p>}</div><div className="shrink-0 text-left md:text-right"><p className="text-xs text-[var(--av-text-muted)]">Value at risk</p><p className="mt-1 text-sm font-semibold text-[var(--av-text)]">{formatMoney(Number(item.amount_at_risk || 0), item.currency)}</p><p className="mt-1 text-xs text-[var(--av-text-muted)]">{relativeDate(item.due_at)}</p></div></div><div className="mt-4 flex flex-wrap gap-2 text-xs text-[var(--av-text-muted)]">{item.source_type && <span className="rounded-md bg-[var(--av-surface-muted)] px-2 py-1">Source: {item.source_type}</span>}{item.next_action && <span className="rounded-md bg-[var(--av-surface-muted)] px-2 py-1">Next: {item.next_action}</span>}{item.recovery_amount > 0 && <span className="rounded-md bg-emerald-50 px-2 py-1 text-emerald-700">Recovered: {formatMoney(Number(item.recovery_amount), item.recovery_currency || item.currency)}</span>}</div></button>)}</div> : <div className="flex min-h-[300px] flex-col items-center justify-center px-6 py-12 text-center"><div className={`flex h-12 w-12 items-center justify-center rounded-2xl ${desk.accent}`}><Icon size={21} /></div><h2 className="mt-4 text-sm font-semibold text-[var(--av-text)]">{filter === 'all' ? desk.emptyTitle : `No ${filter.toLowerCase()} cases are open`}</h2><p className="mt-1 max-w-md text-sm leading-6 text-[var(--av-text-muted)]">{filter === 'all' ? desk.emptyDescription : 'No live cases match this signal in the active business.'}</p></div>}</CardContent>
          </Card>

          <div className="space-y-4">
            {selectedCase ? <Card><CardHeader><div className="flex items-start justify-between gap-3"><div><CardTitle>Case action center</CardTitle><CardDescription>Move this exception from detection to measured outcome.</CardDescription></div><Badge variant="outline">{selectedCase.status.replace('_', ' ')}</Badge></div></CardHeader><CardContent className="space-y-4">
              {actionError && <div className="rounded-lg border border-red-200 bg-red-50 px-3 py-2 text-xs text-red-700">{actionError}</div>}
              <div className="grid grid-cols-2 gap-2">
                {selectedCase.status === 'open' && <Button size="sm" onClick={() => void runTransition('acknowledged')} disabled={actionLoading}>Acknowledge</Button>}
                {selectedCase.status === 'acknowledged' && <Button size="sm" onClick={() => void runTransition('in_progress')} disabled={actionLoading}>Start action</Button>}
                {selectedCase.status === 'in_progress' && <Button size="sm" onClick={() => void runTransition('resolved')} disabled={actionLoading}>Resolve</Button>}
                {!['resolved','dismissed'].includes(selectedCase.status) && <Button variant="outline" size="sm" onClick={claimCase} disabled={actionLoading || Boolean(selectedCase.owner_user_id === currentUserId)}>Assign to me</Button>}
                {selectedCase.status === 'open' && <Button variant="outline" size="sm" onClick={() => void runTransition('dismissed')} disabled={actionLoading}>Dismiss</Button>}
                {['resolved','dismissed'].includes(selectedCase.status) && <Button variant="outline" size="sm" onClick={() => void runTransition('open')} disabled={actionLoading}>Reopen</Button>}
              </div>
              <div className="space-y-3">
                <label className="block"><span className="text-xs font-medium text-[var(--av-text)]">Root cause</span><textarea value={rootCause} onChange={e => setRootCause(e.target.value)} rows={2} className="mt-1 w-full rounded-lg border border-[var(--av-border)] bg-transparent px-3 py-2 text-sm outline-none focus:ring-2 focus:ring-[var(--av-primary)]" placeholder="What caused the exception?" /></label>
                <label className="block"><span className="text-xs font-medium text-[var(--av-text)]">Next action</span><textarea value={nextAction} onChange={e => setNextAction(e.target.value)} rows={2} className="mt-1 w-full rounded-lg border border-[var(--av-border)] bg-transparent px-3 py-2 text-sm outline-none focus:ring-2 focus:ring-[var(--av-primary)]" placeholder="What must happen next?" /></label>
                <label className="block"><span className="text-xs font-medium text-[var(--av-text)]">Outcome / recovery note</span><textarea value={outcome} onChange={e => setOutcome(e.target.value)} rows={2} className="mt-1 w-full rounded-lg border border-[var(--av-border)] bg-transparent px-3 py-2 text-sm outline-none focus:ring-2 focus:ring-[var(--av-primary)]" placeholder="What changed or was recovered?" /></label>
                <label className="block"><span className="text-xs font-medium text-[var(--av-text)]">Recovered value</span><input inputMode="decimal" value={recoveryAmount} onChange={e => setRecoveryAmount(e.target.value)} className="mt-1 w-full rounded-lg border border-[var(--av-border)] bg-transparent px-3 py-2 text-sm outline-none focus:ring-2 focus:ring-[var(--av-primary)]" placeholder="0" /></label>
                <label className="block"><span className="text-xs font-medium text-[var(--av-text)]">Action note</span><textarea value={note} onChange={e => setNote(e.target.value)} rows={2} className="mt-1 w-full rounded-lg border border-[var(--av-border)] bg-transparent px-3 py-2 text-sm outline-none focus:ring-2 focus:ring-[var(--av-primary)]" placeholder="Record what was done." /></label>
                <Button className="w-full" onClick={() => void runTransition(null)} disabled={actionLoading}>{actionLoading ? 'Saving…' : 'Save case intelligence'}</Button>
              </div>
            </CardContent></Card> : <Card><CardContent className="flex min-h-[250px] flex-col items-center justify-center p-6 text-center"><UserRoundCheck size={22} className="text-[var(--av-primary)]" /><p className="mt-3 text-sm font-semibold text-[var(--av-text)]">Select a case to operate it</p><p className="mt-1 text-xs leading-5 text-[var(--av-text-muted)]">Ownership, status, root cause, next action and recovery are recorded against the live case.</p></CardContent></Card>}

            {selectedCase && <Card><CardHeader><CardTitle className="flex items-center gap-2"><History size={16} /> Audit trail</CardTitle><CardDescription>Every operational transition is tenant-scoped and attributable.</CardDescription></CardHeader><CardContent className="space-y-3">{actions.length ? actions.map(action => <div key={action.id} className="rounded-lg bg-[var(--av-surface-muted)] p-3"><div className="flex items-center justify-between gap-2"><Badge variant="secondary">{action.action_type.replace('_',' ')}</Badge><span className="text-[11px] text-[var(--av-text-muted)]">{new Date(action.created_at).toLocaleString()}</span></div>{action.note && <p className="mt-2 text-xs leading-5 text-[var(--av-text-muted)]">{action.note}</p>}{action.recovery_amount ? <p className="mt-1 text-xs font-medium text-emerald-700">Recovered {formatMoney(action.recovery_amount, action.recovery_currency || selectedCase.currency)}</p> : null}</div>) : <p className="text-xs text-[var(--av-text-muted)]">No actions recorded yet. The first transition will create the audit trail.</p>}</CardContent></Card>}

            <Card><CardHeader><CardTitle>Signal coverage</CardTitle><CardDescription>Live cases currently detected for this desk.</CardDescription></CardHeader><CardContent className="space-y-2">{signalRows.map(({ signal, icon: SignalIcon, count }) => <div key={signal} className="flex items-center justify-between rounded-xl bg-[var(--av-surface-muted)] px-3 py-3"><div className="flex items-center gap-2.5"><SignalIcon size={15} className="text-[var(--av-text-muted)]" /><span className="text-xs font-medium text-[var(--av-text)]">{signal}</span></div><Badge variant="secondary">{count}</Badge></div>)}</CardContent></Card>
            <Card><CardHeader><CardTitle>Operating model</CardTitle><CardDescription>The desk moves each exception through one controlled loop.</CardDescription></CardHeader><CardContent><div className="space-y-3">{['Detect signal', 'Validate against business rules', 'Assign owner', 'Execute recovery', 'Measure outcome'].map((step, index) => <div key={step} className="flex items-center gap-3"><span className="flex h-7 w-7 shrink-0 items-center justify-center rounded-full bg-[var(--av-surface-muted)] text-[11px] font-semibold text-[var(--av-text-muted)]">{index + 1}</span><span className="text-xs font-medium text-[var(--av-text)]">{step}</span></div>)}</div></CardContent></Card>
          </div>
        </div>

        <Card className="border-dashed"><CardContent className="flex flex-col gap-4 p-5 md:flex-row md:items-center md:justify-between"><div className="flex items-start gap-3"><Users size={18} className="mt-0.5 text-[var(--av-primary)]" /><div><p className="text-sm font-semibold text-[var(--av-text)]">Built for accountable operations</p><p className="mt-1 text-xs leading-5 text-[var(--av-text-muted)]">Every desk now supports ownership, status progression, root cause, next action, outcome, recovery value and an attributable audit trail.</p></div></div><span className="flex items-center gap-1 text-xs font-medium text-[var(--av-text-muted)]"><CheckCircle2 size={14} /> Operational workflow ready</span></CardContent></Card>
      </div>
    </div>
  )
}