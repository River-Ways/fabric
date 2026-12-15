import { useCallback, useEffect, useRef, useState } from 'react'
import { ArrowRightLeft, Check, Clock3, Plus, RotateCcw, X } from 'lucide-react'
import { supabase } from '../lib/supabase'
import { useActiveStaff } from '../lib/BusinessContext'
import { useToast } from '../components/Toast'

type HandoffStatus = 'handed_off' | 'accepted' | 'declined' | 'completed'
type Handoff = {
  id: string
  business_id: string
  from_staff_id: string | null
  to_staff_id: string | null
  context: string
  objective: string | null
  status: HandoffStatus
  next_action: string | null
  deadline: string | null
  created_at: string
  accepted_at: string | null
}
type StaffOption = { id: string; full_name: string | null; name: string | null; job_title: string | null }

const statusLabel: Record<HandoffStatus, string> = {
  handed_off: 'Awaiting response',
  accepted: 'Accepted',
  declined: 'Declined',
  completed: 'Completed',
}

export default function Handoffs() {
  const { activeStaff, businessId } = useActiveStaff()
  const { showToast } = useToast()
  const workspaceRef = useRef<string | null>(businessId)
  workspaceRef.current = businessId
  const generation = useRef(0)
  const [rows, setRows] = useState<Handoff[]>([])
  const [people, setPeople] = useState<StaffOption[]>([])
  const [loading, setLoading] = useState(true)
  const [showForm, setShowForm] = useState(false)
  const [saving, setSaving] = useState(false)
  const [recipient, setRecipient] = useState('')
  const [context, setContext] = useState('')
  const [objective, setObjective] = useState('')
  const [nextAction, setNextAction] = useState('')
  const [deadline, setDeadline] = useState('')

  const personName = (id: string | null) => {
    if (!id) return 'Unassigned'
    const person = people.find(p => p.id === id)
    return person?.full_name || person?.name || 'Team member'
  }

  const load = useCallback(async () => {
    const requestBusiness = businessId
    const requestGeneration = ++generation.current
    if (!requestBusiness || !activeStaff || activeStaff.business_id !== requestBusiness) {
      setRows([])
      setPeople([])
      setLoading(false)
      return
    }
    setLoading(true)
    try {
      const [handoffs, members] = await Promise.all([
        supabase.from('handoffs').select('id,business_id,from_staff_id,to_staff_id,context,objective,status,next_action,deadline,created_at,accepted_at')
          .eq('business_id', requestBusiness).order('created_at', { ascending: false }),
        supabase.from('staff').select('id,full_name,name,job_title')
          .eq('business_id', requestBusiness).or('active.is.null,active.eq.true').or('is_active.is.null,is_active.eq.true').order('full_name'),
      ])
      if (handoffs.error) throw handoffs.error
      if (requestGeneration !== generation.current || workspaceRef.current !== requestBusiness) return
      setRows((handoffs.data || []) as Handoff[])
      if (members.error) throw members.error
      setPeople((members.data || []) as StaffOption[])
    } catch (error) {
      if (requestGeneration !== generation.current || workspaceRef.current !== requestBusiness) return
      console.error('Could not load handoffs:', error)
      setRows([])
      showToast('Handoffs could not be loaded. Check your access and try again.', 'error')
    } finally {
      if (requestGeneration === generation.current && workspaceRef.current === requestBusiness) setLoading(false)
    }
  }, [businessId, activeStaff, showToast])

  useEffect(() => {
    setRows([])
    setPeople([])
    void load()
    return () => { generation.current += 1 }
  }, [load])

  const createHandoff = async () => {
    if (!businessId || !activeStaff || activeStaff.business_id !== businessId ||
        !recipient || recipient === activeStaff.id || !context.trim()) return
    setSaving(true)
    try {
      const { data, error } = await supabase.from('handoffs').insert({
        business_id: businessId,
        from_staff_id: activeStaff.id,
        to_staff_id: recipient,
        context: context.trim(),
        objective: objective.trim() || null,
        next_action: nextAction.trim() || null,
        deadline: deadline ? new Date(deadline).toISOString() : null,
        status: 'handed_off',
      }).select('id,business_id,from_staff_id,to_staff_id,context,objective,status,next_action,deadline,created_at,accepted_at').single()
      if (error) throw error
      if (workspaceRef.current !== businessId) return
      setRows(prev => [data as Handoff, ...prev])
      setContext('')
      setObjective('')
      setNextAction('')
      setDeadline('')
      setRecipient('')
      setShowForm(false)
      showToast('Handoff sent', 'success')
    } catch (error) {
      console.error('Could not create handoff:', error)
      showToast('Handoff could not be sent. Check the recipient and try again.', 'error')
    } finally {
      setSaving(false)
    }
  }

  const transition = async (handoff: Handoff, status: HandoffStatus) => {
    if (!businessId || !activeStaff || handoff.business_id !== businessId) return
    const allowed = status === 'accepted' || status === 'declined'
      ? handoff.to_staff_id === activeStaff.id && handoff.status === 'handed_off'
      : status === 'handed_off'
        ? handoff.from_staff_id === activeStaff.id && handoff.status === 'declined'
        : status === 'completed' && handoff.status === 'accepted' &&
          (handoff.from_staff_id === activeStaff.id || handoff.to_staff_id === activeStaff.id)
    if (!allowed) return
    try {
      const { data, error } = await supabase.from('handoffs').update({ status })
        .eq('id', handoff.id).eq('business_id', businessId)
        .eq('status', handoff.status)
        .select('id,business_id,from_staff_id,to_staff_id,context,objective,status,next_action,deadline,created_at,accepted_at').maybeSingle()
      if (error) throw error
      if (!data) throw new Error('Handoff changed before this action completed')
      if (workspaceRef.current !== businessId) return
      setRows(prev => prev.map(row => row.id === handoff.id ? data as Handoff : row))
      showToast(status === 'accepted' ? 'Handoff accepted' : status === 'declined' ? 'Handoff declined' : 'Handoff completed', 'success')
    } catch (error) {
      console.error('Could not update handoff:', error)
      showToast('That handoff could not be updated. Refresh and try again.', 'error')
    }
  }

  const formatDeadline = (value: string | null) => value
    ? new Date(value).toLocaleString(undefined, { dateStyle: 'medium', timeStyle: 'short' })
    : 'No deadline'

  if (loading) return <div className="mx-auto max-w-4xl p-6 text-sm text-[var(--av-text-secondary)]">Loading handoffs…</div>

  return (
    <div className="mx-auto max-w-4xl space-y-5 pb-12">
      <header className="flex items-center justify-between gap-3">
        <div>
          <h1 className="text-2xl font-semibold text-[var(--av-text)]">Handoffs</h1>
          <p className="mt-1 text-sm text-[var(--av-text-secondary)]">Make ownership, the next action and the deadline clear between colleagues.</p>
        </div>
        <button onClick={() => setShowForm(value => !value)} disabled={!businessId || !activeStaff}
          className="inline-flex items-center gap-2 rounded-lg bg-[var(--av-primary)] px-4 py-2 text-sm text-white disabled:opacity-50">
          <Plus size={16} /> {showForm ? 'Cancel' : 'New handoff'}
        </button>
      </header>

      {showForm && (
        <section className="space-y-3 rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] p-4">
          <h2 className="font-medium">Send a handoff</h2>
          <label className="block text-sm">Send to
            <select value={recipient} onChange={event => setRecipient(event.target.value)} className="mt-1 w-full rounded-lg border border-[var(--av-border)] bg-[var(--av-background)] p-2">
              <option value="">Choose a colleague</option>
              {people.filter(person => person.id !== activeStaff?.id).map(person => <option key={person.id} value={person.id}>{person.full_name || person.name || 'Team member'}{person.job_title ? ` · ${person.job_title}` : ''}</option>)}
            </select>
          </label>
          <label className="block text-sm">Context
            <textarea value={context} onChange={event => setContext(event.target.value)} rows={3} maxLength={5000} placeholder="What is being handed over and what does the recipient need to know?" className="mt-1 w-full rounded-lg border border-[var(--av-border)] bg-[var(--av-background)] p-2" />
          </label>
          <label className="block text-sm">Objective (optional)
            <input value={objective} onChange={event => setObjective(event.target.value)} maxLength={1000} className="mt-1 w-full rounded-lg border border-[var(--av-border)] bg-[var(--av-background)] p-2" />
          </label>
          <div className="grid gap-3 sm:grid-cols-2">
            <label className="block text-sm">Next action (optional)
              <input value={nextAction} onChange={event => setNextAction(event.target.value)} maxLength={1000} className="mt-1 w-full rounded-lg border border-[var(--av-border)] bg-[var(--av-background)] p-2" />
            </label>
            <label className="block text-sm">Deadline (optional)
              <input type="datetime-local" value={deadline} onChange={event => setDeadline(event.target.value)} className="mt-1 w-full rounded-lg border border-[var(--av-border)] bg-[var(--av-background)] p-2" />
            </label>
          </div>
          <div className="flex justify-end">
            <button onClick={() => void createHandoff()} disabled={saving || !recipient || !context.trim() || recipient === activeStaff?.id}
              className="rounded-lg bg-[var(--av-primary)] px-4 py-2 text-sm text-white disabled:opacity-50">{saving ? 'Sending…' : 'Send handoff'}</button>
          </div>
        </section>
      )}

      {rows.length === 0 ? (
        <div className="rounded-xl border border-dashed border-[var(--av-border)] p-10 text-center">
          <ArrowRightLeft className="mx-auto mb-3 text-[var(--av-text-muted)]" size={28} />
          <p className="font-medium text-[var(--av-text)]">No handoffs yet</p>
          <p className="mt-1 text-sm text-[var(--av-text-secondary)]">Send a clear handoff to make the next owner and action visible.</p>
        </div>
      ) : rows.map(handoff => {
        const isRecipient = handoff.to_staff_id === activeStaff?.id
        const isParticipant = isRecipient || handoff.from_staff_id === activeStaff?.id
        const overdue = handoff.deadline && new Date(handoff.deadline).getTime() < Date.now() && !['completed','declined'].includes(handoff.status)
        return (
          <article key={handoff.id} className="rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] p-4">
            <div className="flex flex-wrap items-center justify-between gap-2">
              <span className="rounded-full bg-[var(--av-surface-2)] px-2.5 py-1 text-xs font-medium">{statusLabel[handoff.status]}</span>
              {overdue && <span className="text-xs font-medium text-[var(--av-danger)]">Overdue</span>}
            </div>
            <p className="mt-3 whitespace-pre-wrap text-sm text-[var(--av-text)]">{handoff.context}</p>
            {handoff.objective && <p className="mt-2 text-sm text-[var(--av-text-secondary)]"><strong>Objective:</strong> {handoff.objective}</p>}
            {handoff.next_action && <p className="mt-2 text-sm text-[var(--av-text-secondary)]"><strong>Next action:</strong> {handoff.next_action}</p>}
            <div className="mt-3 flex flex-wrap gap-x-4 gap-y-1 text-xs text-[var(--av-text-secondary)]">
              <span>From: {personName(handoff.from_staff_id)}</span><span>To: {personName(handoff.to_staff_id)}</span>
              <span className="inline-flex items-center gap-1"><Clock3 size={13} />{formatDeadline(handoff.deadline)}</span>
              {handoff.accepted_at && <span>Accepted {formatDeadline(handoff.accepted_at)}</span>}
            </div>
            {isParticipant && <div className="mt-4 flex flex-wrap gap-2">
              {isRecipient && handoff.status === 'handed_off' && <>
                <button onClick={() => void transition(handoff, 'accepted')} className="inline-flex items-center gap-1 rounded-lg bg-[var(--av-success)] px-3 py-2 text-xs text-white"><Check size={14} /> Accept</button>
                <button onClick={() => void transition(handoff, 'declined')} className="inline-flex items-center gap-1 rounded-lg border border-[var(--av-border)] px-3 py-2 text-xs"><X size={14} /> Decline</button>
              </>}
              {handoff.status === 'accepted' && <button onClick={() => void transition(handoff, 'completed')} className="inline-flex items-center gap-1 rounded-lg border border-[var(--av-border)] px-3 py-2 text-xs"><Check size={14} /> Mark complete</button>}
              {handoff.status === 'declined' && handoff.from_staff_id === activeStaff?.id && <button onClick={() => void transition(handoff, 'handed_off')} className="inline-flex items-center gap-1 rounded-lg border border-[var(--av-border)] px-3 py-2 text-xs"><RotateCcw size={14} /> Re-dispatch</button>}
            </div>}
          </article>
        )
      })}
    </div>
  )
}
