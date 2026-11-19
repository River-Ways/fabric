import { useCallback, useEffect, useMemo, useState } from 'react'
import { ArrowRightLeft, Check, Clock3, Plus, RefreshCw, Search, X } from 'lucide-react'
import { useAuth } from '../lib/AuthContext'
import { useBusiness } from '../lib/BusinessContext'
import { useToast } from '../components/Toast'
import { supabase } from '../lib/supabase'
import { STAFF_DIRECTORY_COLUMNS } from '../lib/staffColumns'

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
  entity_type: string | null
  entity_id: string | null
  created_at: string
  accepted_at: string | null
  decline_reason: string | null
}
type StaffOption = { id: string; full_name: string | null; name: string | null; email: string | null }
type LinkedRecord = { id: string; type: 'task' | 'job' | 'deal' | 'contact'; label: string }

const STATUS_LABEL: Record<HandoffStatus, string> = {
  handed_off: 'Awaiting response',
  accepted: 'Accepted',
  declined: 'Declined',
  completed: 'Completed',
}

export default function Handoffs() {
  const { staff } = useAuth()
  const { activeBusinessId } = useBusiness()
  const { showToast } = useToast()
  const businessId = activeBusinessId ?? staff?.business_id ?? null
  const [items, setItems] = useState<Handoff[]>([])
  const [people, setPeople] = useState<StaffOption[]>([])
  const [linkedRecords, setLinkedRecords] = useState<LinkedRecord[]>([])
  const [loading, setLoading] = useState(true)
  const [saving, setSaving] = useState(false)
  const [showCreate, setShowCreate] = useState(false)
  const [filter, setFilter] = useState<'all' | 'incoming' | 'outgoing' | 'overdue'>('all')
  const [query, setQuery] = useState('')
  const [declineTarget, setDeclineTarget] = useState<string | null>(null)
  const [declineReason, setDeclineReason] = useState('')
  const [form, setForm] = useState({ to_staff_id: '', context: '', objective: '', next_action: '', deadline: '', entity_type: '', entity_id: '' })

  const load = useCallback(async () => {
    if (!businessId) { setItems([]); setLoading(false); return }
    setLoading(true)
    const [handoffs, members, tasks, jobs, deals, contacts] = await Promise.all([
      supabase.from('handoffs')
        .select('id,business_id,from_staff_id,to_staff_id,context,objective,status,next_action,deadline,entity_type,entity_id,created_at,accepted_at,decline_reason')
        .eq('business_id', businessId)
        .order('created_at', { ascending: false })
        .limit(200),
      supabase.from('staff')
        .select(STAFF_DIRECTORY_COLUMNS)
        .eq('business_id', businessId)
        .eq('active', true)
        .order('full_name', { ascending: true })
        .limit(500),
      supabase.from('tasks').select('id,title').eq('business_id', businessId).order('created_at', { ascending: false }).limit(100),
      supabase.from('jobs').select('id,title,job_number').eq('business_id', businessId).order('created_at', { ascending: false }).limit(100),
      supabase.from('deals').select('id,title').eq('business_id', businessId).order('created_at', { ascending: false }).limit(100),
      supabase.from('contacts').select('id,full_name,company').eq('business_id', businessId).order('created_at', { ascending: false }).limit(100),
    ])
    if (handoffs.error) showToast('Handoffs could not be loaded. Check access and retry.', 'error')
    else setItems((handoffs.data ?? []) as Handoff[])
    if (members.error) showToast('Team directory could not be loaded.', 'error')
    else setPeople((members.data ?? []) as StaffOption[])
    const records: LinkedRecord[] = [
      ...((tasks.data ?? []).map(row => ({ id: row.id, type: 'task' as const, label: row.title || 'Untitled task' }))),
      ...((jobs.data ?? []).map(row => ({ id: row.id, type: 'job' as const, label: [row.job_number, row.title].filter(Boolean).join(' — ') || 'Untitled project' }))),
      ...((deals.data ?? []).map(row => ({ id: row.id, type: 'deal' as const, label: row.title || 'Untitled deal' }))),
      ...((contacts.data ?? []).map(row => ({ id: row.id, type: 'contact' as const, label: [row.full_name, row.company].filter(Boolean).join(' — ') || 'Unnamed contact' }))),
    ]
    setLinkedRecords(records)
    setLoading(false)
  }, [businessId, showToast])

  useEffect(() => { void load() }, [load])

  const visible = useMemo(() => {
    const now = Date.now()
    return items.filter(item => {
      const incoming = item.to_staff_id === staff?.id
      const outgoing = item.from_staff_id === staff?.id
      if (filter === 'incoming' && !incoming) return false
      if (filter === 'outgoing' && !outgoing) return false
      if (filter === 'overdue' && (!item.deadline || new Date(item.deadline).getTime() >= now || ['completed', 'declined'].includes(item.status))) return false
      const haystack = [item.context, item.objective, item.next_action].filter(Boolean).join(' ').toLowerCase()
      return haystack.includes(query.toLowerCase())
    })
  }, [items, filter, query, staff?.id])

  const create = async () => {
    if (!businessId || !staff?.id || !form.to_staff_id || !form.context.trim()) {
      showToast('Choose a recipient and describe the handoff.', 'error')
      return
    }
    if (form.to_staff_id === staff.id) {
      showToast('Choose another team member as the recipient.', 'error')
      return
    }
    setSaving(true)
    const { error } = await supabase.from('handoffs').insert({
      business_id: businessId,
      from_staff_id: staff.id,
      to_staff_id: form.to_staff_id,
      context: form.context.trim(),
      objective: form.objective.trim() || null,
      next_action: form.next_action.trim() || null,
      deadline: form.deadline ? new Date(form.deadline).toISOString() : null,
      status: 'handed_off',
      entity_type: form.entity_type || null,
      entity_id: form.entity_type && form.entity_id ? form.entity_id : null,
    })
    setSaving(false)
    if (error) {
      showToast('Handoff could not be dispatched. Check your permissions and try again.', 'error')
      return
    }
    setForm({ to_staff_id: '', context: '', objective: '', next_action: '', deadline: '', entity_type: '', entity_id: '' })
    setShowCreate(false)
    showToast('Handoff dispatched.', 'success')
    await load()
  }

  // Keep the declined handoff as audit history. A follow-up is a new
  // handoff, so the original sender can correct the assignment without
  // rewriting the recipient's decline or its reason.
  const startFollowUp = (item: Handoff) => {
    setForm({
      to_staff_id: '',
      context: item.context,
      objective: item.objective || '',
      next_action: item.next_action || '',
      deadline: '',
      entity_type: item.entity_type || '',
      entity_id: item.entity_id || '',
    })
    setDeclineTarget(null)
    setDeclineReason('')
    setShowCreate(true)
    window.scrollTo({ top: 0, behavior: 'smooth' })
  }

  const transition = async (item: Handoff, status: HandoffStatus, reason?: string) => {
    if (saving) return
    if (status === 'declined' && (!reason || reason.trim().length < 10)) {
      showToast('Explain why you are declining. Use at least 10 characters.', 'error')
      return
    }
    setSaving(true)
    const { error } = await supabase.from('handoffs')
      .update({ status, ...(status === 'declined' ? { decline_reason: reason?.trim() } : {}) })
      .eq('id', item.id)
      .eq('business_id', businessId)
      .select('id')
      .single()
    setSaving(false)
    if (error) {
      showToast('That handoff could not be updated. The action may not be permitted.', 'error')
      return
    }
    showToast(`Handoff ${STATUS_LABEL[status].toLowerCase()}.`, 'success')
    if (status === 'declined') { setDeclineTarget(null); setDeclineReason('') }
    await load()
  }

  const personName = (id: string | null) => people.find(person => person.id === id)?.full_name || people.find(person => person.id === id)?.name || 'Team member'
  const linkedRecord = (item: Handoff) => linkedRecords.find(record => record.id === item.entity_id && record.type === item.entity_type)
  const overdue = (item: Handoff) => !!item.deadline && new Date(item.deadline).getTime() < Date.now() && !['completed', 'declined'].includes(item.status)

  if (loading) return <div className="av-loading-structure rounded-2xl p-6" aria-busy="true">Loading handoffs…</div>

  return (
    <div className="pb-20" data-avenize-surface="handoffs">
      <div className="mb-6 flex flex-col gap-3 sm:flex-row sm:items-center sm:justify-between">
        <div>
          <h1 className="text-2xl font-semibold text-[var(--av-text)]">Handoffs</h1>
          <p className="mt-1 text-sm text-[var(--av-text-muted)]">Make ownership, the next action and the deadline clear between teammates.</p>
        </div>
        <div className="flex gap-2">
          <button type="button" onClick={() => void load()} className="inline-flex items-center gap-2 rounded-xl border border-[var(--av-border)] px-3 py-2 text-sm"><RefreshCw size={15}/> Refresh</button>
          <button type="button" onClick={() => setShowCreate(value => !value)} className="inline-flex items-center gap-2 rounded-xl bg-[var(--av-primary)] px-4 py-2 text-sm font-semibold text-[var(--av-on-primary)]"><Plus size={16}/> New handoff</button>
        </div>
      </div>

      {showCreate && <section className="mb-6 rounded-2xl border border-[var(--av-border)] bg-[var(--av-surface)] p-5">
        <h2 className="mb-4 font-semibold">Dispatch work</h2>
        <div className="grid gap-3 md:grid-cols-2">
          <label className="text-sm">Recipient
            <select value={form.to_staff_id} onChange={event => setForm(value => ({ ...value, to_staff_id: event.target.value }))} className="mt-1 w-full rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] p-3">
              <option value="">Select a teammate</option>
              {people.filter(person => person.id !== staff?.id).map(person => <option key={person.id} value={person.id}>{person.full_name || person.name || 'Team member'}{person.email ? ` · ${person.email}` : ''}</option>)}
            </select>
          </label>
          <label className="text-sm">Deadline (optional)
            <input type="datetime-local" value={form.deadline} onChange={event => setForm(value => ({ ...value, deadline: event.target.value }))} className="mt-1 w-full rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] p-3"/>
          </label>
          <label className="text-sm">Link to a business record (optional)
            <select value={form.entity_type} onChange={event => setForm(value => ({ ...value, entity_type: event.target.value, entity_id: '' }))} className="mt-1 w-full rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] p-3">
              <option value="">No linked record</option>
              <option value="task">Task</option>
              <option value="job">Project / job</option>
              <option value="deal">CRM deal</option>
              <option value="contact">CRM contact</option>
            </select>
          </label>
          <label className="text-sm">Select record
            <select value={form.entity_id} disabled={!form.entity_type} onChange={event => setForm(value => ({ ...value, entity_id: event.target.value }))} className="mt-1 w-full rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] p-3 disabled:opacity-50">
              <option value="">{form.entity_type ? 'Select a record' : 'Choose a record type first'}</option>
              {linkedRecords.filter(record => record.type === form.entity_type).map(record => <option key={record.id} value={record.id}>{record.label}</option>)}
            </select>
          </label>
          <label className="text-sm md:col-span-2">Context
            <textarea rows={3} value={form.context} onChange={event => setForm(value => ({ ...value, context: event.target.value }))} placeholder="What does the recipient need to know?" className="mt-1 w-full rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] p-3"/>
          </label>
          <label className="text-sm">Objective
            <textarea rows={2} value={form.objective} onChange={event => setForm(value => ({ ...value, objective: event.target.value }))} placeholder="What outcome is required?" className="mt-1 w-full rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] p-3"/>
          </label>
          <label className="text-sm">Next action
            <textarea rows={2} value={form.next_action} onChange={event => setForm(value => ({ ...value, next_action: event.target.value }))} placeholder="What should happen next?" className="mt-1 w-full rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] p-3"/>
          </label>
        </div>
        <div className="mt-4 flex justify-end gap-2">
          <button type="button" onClick={() => setShowCreate(false)} className="rounded-xl border border-[var(--av-border)] px-4 py-2 text-sm">Cancel</button>
          <button type="button" disabled={saving} onClick={() => void create()} className="rounded-xl bg-[var(--av-primary)] px-4 py-2 text-sm font-semibold text-[var(--av-on-primary)] disabled:opacity-50">{saving ? 'Dispatching…' : 'Dispatch handoff'}</button>
        </div>
      </section>}

      <div className="mb-4 flex flex-col gap-3 sm:flex-row">
        <div className="relative flex-1"><Search size={16} className="absolute left-3 top-1/2 -translate-y-1/2 text-[var(--av-text-muted)]"/><input value={query} onChange={event => setQuery(event.target.value)} placeholder="Search handoffs" className="w-full rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] py-2.5 pl-9 pr-3 text-sm"/></div>
        <div className="flex flex-wrap gap-2">
          {(['all', 'incoming', 'outgoing', 'overdue'] as const).map(value => <button key={value} type="button" onClick={() => setFilter(value)} className={`rounded-xl px-3 py-2 text-sm capitalize ${filter === value ? 'bg-[var(--av-primary)] text-[var(--av-on-primary)]' : 'border border-[var(--av-border)]'}`}>{value}</button>)}
        </div>
      </div>

      {visible.length === 0 ? <div className="rounded-2xl border border-dashed border-[var(--av-border)] p-12 text-center"><ArrowRightLeft size={30} className="mx-auto mb-3 text-[var(--av-text-muted)]"/><p className="font-medium">No handoffs found</p><p className="mt-1 text-sm text-[var(--av-text-muted)]">Dispatch work to a teammate or change the filter.</p></div> :
        <div className="space-y-3">{visible.map(item => {
          const incoming = item.to_staff_id === staff?.id
          const canRespond = incoming && item.status === 'handed_off'
          const canComplete = incoming && item.status === 'accepted'
          return <article key={item.id} className="rounded-2xl border border-[var(--av-border)] bg-[var(--av-surface)] p-5">
            <div className="flex flex-col gap-3 sm:flex-row sm:items-start sm:justify-between">
              <div className="min-w-0">
                <div className="mb-2 flex flex-wrap items-center gap-2">
                  <span className="rounded-full bg-[var(--av-surface-2)] px-2.5 py-1 text-xs font-medium">{STATUS_LABEL[item.status]}</span>
                  {overdue(item) && <span className="rounded-full bg-red-50 px-2.5 py-1 text-xs font-medium text-red-700">Overdue</span>}
                  <span className="text-xs text-[var(--av-text-muted)]">{new Date(item.created_at).toLocaleDateString()}</span>
                </div>
                <h3 className="font-semibold">{item.context}</h3>
                {item.objective && <p className="mt-1 text-sm text-[var(--av-text-muted)]">{item.objective}</p>}
                <p className="mt-3 text-xs text-[var(--av-text-muted)]">From {personName(item.from_staff_id)} <span aria-hidden="true">→</span> To {personName(item.to_staff_id)}</p>
                {item.next_action && <p className="mt-2 text-sm"><strong>Next action:</strong> {item.next_action}</p>}
                {item.entity_type && item.entity_id && <p className="mt-2 text-xs text-[var(--av-text-muted)]"><strong>Linked record:</strong> {linkedRecord(item)?.label || (item.entity_type + ' · ' + item.entity_id.slice(0, 8))}</p>}
                {item.status === 'declined' && item.decline_reason && <p className="mt-2 rounded-xl bg-[var(--av-surface-2)] p-3 text-sm"><strong>Decline reason:</strong> {item.decline_reason}</p>}
                {item.deadline && <p className="mt-2 inline-flex items-center gap-1 text-xs text-[var(--av-text-muted)]"><Clock3 size={13}/> Due {new Date(item.deadline).toLocaleString()}</p>}
              </div>
              <div className="flex shrink-0 flex-wrap gap-2">
                {canRespond && <><button type="button" disabled={saving} onClick={() => void transition(item, 'accepted')} className="inline-flex items-center gap-1 rounded-xl bg-[var(--av-primary)] px-3 py-2 text-xs font-semibold text-[var(--av-on-primary)]"><Check size={14}/> Accept</button><button type="button" disabled={saving} onClick={() => { setDeclineTarget(item.id); setDeclineReason('') }} className="inline-flex items-center gap-1 rounded-xl border border-[var(--av-border)] px-3 py-2 text-xs"><X size={14}/> Decline</button></>}
                {item.status === 'declined' && item.from_staff_id === staff?.id && <button type="button" disabled={saving} onClick={() => startFollowUp(item)} className="inline-flex items-center gap-1 rounded-xl border border-[var(--av-border)] px-3 py-2 text-xs">Create follow-up</button>}
                {canComplete && <button type="button" disabled={saving} onClick={() => void transition(item, 'completed')} className="inline-flex items-center gap-1 rounded-xl bg-[var(--av-success)] px-3 py-2 text-xs font-semibold text-white"><Check size={14}/> Complete</button>}
              </div>
            </div>
            {canRespond && declineTarget === item.id && <div className="mt-4 rounded-xl border border-[var(--av-border)] p-4">
              <label className="block text-sm font-medium" htmlFor={`decline-reason-${item.id}`}>Why are you declining this handoff?</label>
              <textarea id={`decline-reason-${item.id}`} rows={3} maxLength={1000} value={declineReason} onChange={event => setDeclineReason(event.target.value)} placeholder="Explain what is missing or what must change (10–1,000 characters)." className="mt-2 w-full rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] p-3 text-sm"/>
              <div className="mt-3 flex justify-end gap-2">
                <button type="button" disabled={saving} onClick={() => { setDeclineTarget(null); setDeclineReason('') }} className="rounded-xl border border-[var(--av-border)] px-3 py-2 text-xs">Cancel</button>
                <button type="button" disabled={saving || declineReason.trim().length < 10} onClick={() => void transition(item, 'declined', declineReason)} className="rounded-xl bg-[var(--av-primary)] px-3 py-2 text-xs font-semibold text-[var(--av-on-primary)] disabled:opacity-50">Confirm decline</button>
              </div>
            </div>}
          </article>
        })}</div>
      }
    </div>
  )
}
