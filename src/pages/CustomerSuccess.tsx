import { formatDate, formatDateTime } from '../lib/format'
import { useCallback, useEffect, useLayoutEffect, useMemo, useRef, useState } from 'react'
import { HeartHandshake, Plus, Search, CalendarClock, X, Loader2 } from 'lucide-react'
import { supabase } from '../lib/supabase'
import { useAuth } from '../lib/AuthContext'
import { useToast } from '../components/Toast'
import { countOverdueFollowUps, daysUntilRenewal, getUpcomingRenewals } from '../lib/customerSuccess'

type Contact = { id: string; name: string; email: string | null }
type Account = {
  id: string; contact_id: string; owner_id: string | null; health_score: number; health_status: string
  lifecycle_stage: string; renewal_date: string | null; nps_score: number | null; success_plan: string | null
  goals: unknown[]; last_touch_at: string | null; next_touch_at: string | null; notes: string | null
}
type Action = { id: string; success_account_id: string; action_type: string; title: string; owner_id: string | null; due_at: string | null; status: string }
type Staff = { id: string; name: string }

const healthOptions = ['healthy', 'watch', 'at_risk', 'critical']
const lifecycleOptions = ['onboarding', 'adopted', 'expansion', 'renewal', 'at_risk', 'churned']

function healthTone(status: string) {
  if (status === 'healthy') return 'var(--av-success)'
  if (status === 'watch') return 'var(--av-warning)'
  return 'var(--av-danger)'
}

function derivedHealth(account: Account) {
  let score = Number(account.health_score || 50)
  if (account.next_touch_at && new Date(account.next_touch_at).getTime() < Date.now()) score -= 10
  if (account.renewal_date) {
    const days = (new Date(account.renewal_date).getTime() - Date.now()) / 86400000
    if (days < 30 && account.lifecycle_stage !== 'renewal') score -= 8
  }
  if (account.nps_score !== null && account.nps_score < 0) score -= 12
  return Math.max(0, Math.min(100, score))
}

export default function CustomerSuccess() {
  const { staff } = useAuth()
  const { showToast } = useToast()
  const businessId = staff?.business_id
  const [accounts, setAccounts] = useState<Account[]>([])
  const [contacts, setContacts] = useState<Contact[]>([])
  const [staffList, setStaffList] = useState<Staff[]>([])
  const [actions, setActions] = useState<Action[]>([])
  const [search, setSearch] = useState('')
  const [filter, setFilter] = useState('all')
  const [loading, setLoading] = useState(true)
  const [loadedBusinessId, setLoadedBusinessId] = useState<string | null>(null)
  const loadGenerationRef = useRef(0)
  const businessIdRef = useRef(businessId)
  useLayoutEffect(() => { businessIdRef.current = businessId }, [businessId])
  const [showModal, setShowModal] = useState(false)
  const [selected, setSelected] = useState<Account | null>(null)

  const load = useCallback(async () => {
    const generation = ++loadGenerationRef.current
    const requestedBusinessId = businessId
    if (!requestedBusinessId) {
      setAccounts([]); setContacts([]); setStaffList([]); setActions([])
      setLoadedBusinessId(null); setLoading(false)
      return
    }
    setLoading(true)
    setLoadedBusinessId(null)
    setAccounts([]); setContacts([]); setStaffList([]); setActions([])
    try {
      const [accountsResult, contactsResult, staffResult, actionsResult] = await Promise.all([
        supabase.from('customer_success_accounts').select('*').eq('business_id', businessId).order('health_score', { ascending: true }),
        supabase.from('contacts').select('id,name,email').eq('business_id', businessId).order('name').limit(1000),
        supabase.from('staff').select('id,name').eq('business_id', businessId).order('name').limit(500),
        supabase.from('customer_success_actions').select('id,success_account_id,action_type,title,owner_id,due_at,status').eq('business_id', businessId).neq('status', 'done').order('due_at').limit(500),
      ])
      const queryError = accountsResult.error || contactsResult.error || staffResult.error || actionsResult.error
      if (queryError) throw queryError
      if (generation !== loadGenerationRef.current || businessIdRef.current !== requestedBusinessId) return
      setAccounts((accountsResult.data || []) as Account[])
      setContacts((contactsResult.data || []) as Contact[])
      setStaffList((staffResult.data || []) as Staff[])
      setActions((actionsResult.data || []) as Action[])
      setLoadedBusinessId(requestedBusinessId)
    } catch (e) {
      if (generation !== loadGenerationRef.current || businessIdRef.current !== requestedBusinessId) return
      console.error('Customer Success load failed:', e)
      showToast('Customer Success could not be loaded.', 'error')
    } finally {
      if (generation === loadGenerationRef.current && businessIdRef.current === requestedBusinessId) setLoading(false)
    }
  }, [businessId, showToast])

  useEffect(() => { void load() }, [load])

  const businessDataReady = loadedBusinessId === businessId
  const contactMap = useMemo(() => new Map(contacts.map(c => [c.id, c])), [contacts])
  const ownerMap = useMemo(() => new Map(staffList.map(s => [s.id, s.name])), [staffList])
  const filtered = accounts.filter(a => {
    const c = contactMap.get(a.contact_id)
    const matchesSearch = !search || `${c?.name || ''} ${c?.email || ''}`.toLowerCase().includes(search.toLowerCase())
    return matchesSearch && (filter === 'all' || a.health_status === filter || a.lifecycle_stage === filter)
  })
  const atRisk = accounts.filter(a => ['at_risk', 'critical'].includes(a.health_status)).length
  const renewalQueue = useMemo(() => getUpcomingRenewals(accounts), [accounts])
  const upcomingRenewals = renewalQueue.length
  const overdueFollowUps = countOverdueFollowUps(accounts)
  const openActions = actions.length

  if (!businessId || loading || !businessDataReady) {
    return <div className="p-12 flex justify-center"><Loader2 className="animate-spin" /></div>
  }

  const completeAction = async (id: string) => {
    const { error } = await supabase.from('customer_success_actions').update({ status: 'done', completed_at: new Date().toISOString() }).eq('id', id).eq('business_id', businessId)
    if (error) { showToast('Could not complete action.', 'error'); return }
    showToast('Customer action completed.')
    void load()
  }

  return <div className="p-4 md:p-6 max-w-7xl mx-auto space-y-5">
    <header className="flex flex-col md:flex-row md:items-center justify-between gap-3">
      <div>
        <h1 className="text-2xl font-bold text-[var(--av-text)] flex items-center gap-2"><HeartHandshake size={24} /> Customer Success</h1>
        <p className="text-sm text-[var(--av-text-secondary)] mt-1">Turn customer relationships into retention, expansion and measurable outcomes.</p>
      </div>
      <button onClick={() => { setSelected(null); setShowModal(true) }} className="inline-flex items-center justify-center gap-2 px-4 py-2.5 rounded-xl bg-[var(--av-primary)] text-white text-sm font-semibold"><Plus size={16} /> Add customer</button>
    </header>

    <div className="grid grid-cols-2 lg:grid-cols-4 gap-3">
      <Metric label="Customer success accounts" value={accounts.length} />
      <Metric label="At risk" value={atRisk} tone={atRisk ? 'var(--av-danger)' : 'var(--av-success)'} />
      <Metric label="Renewals ≤45 days" value={upcomingRenewals} tone={upcomingRenewals ? 'var(--av-warning)' : 'var(--av-success)'} />
      <Metric label="Open success actions" value={openActions} />
      <Metric label="Overdue follow-ups" value={overdueFollowUps} tone={overdueFollowUps ? 'var(--av-danger)' : 'var(--av-success)'} />
    </div>

    <div className="flex flex-col md:flex-row gap-2">
      <div className="relative flex-1"><Search size={16} className="absolute left-3 top-3 text-[var(--av-text-muted)]" /><input value={search} onChange={e => setSearch(e.target.value)} placeholder="Search customers" className="w-full pl-9 pr-3 py-2.5 rounded-xl border border-[var(--av-border)] bg-white text-sm outline-none" /></div>
      <select value={filter} onChange={e => setFilter(e.target.value)} className="px-3 py-2.5 rounded-xl border border-[var(--av-border)] bg-white text-sm">
        <option value="all">All customers</option>{healthOptions.map(x => <option key={x} value={x}>{x.replace('_', ' ')}</option>)}{lifecycleOptions.map(x => <option key={x} value={x}>{x.replace('_', ' ')}</option>)}
      </select>
    </div>

    {openActions > 0 && <section className="av-card-base av-visual-card av-visual-card--relationship p-4"><div className="flex items-center gap-2 mb-3"><CalendarClock size={17} /><h2 className="font-semibold">Customer actions</h2></div><div className="space-y-2">{actions.slice(0, 8).map(a => <div key={a.id} className="flex items-center gap-3 p-3 rounded-xl bg-[var(--av-surface)]"><div className="flex-1 min-w-0"><p className="text-sm font-medium truncate">{a.title}</p><p className="text-xs text-[var(--av-text-muted)]">{contactMap.get(accounts.find(x => x.id === a.success_account_id)?.contact_id || '')?.name || 'Customer'}{a.due_at ? ` · due ${formatDate(new Date(a.due_at))}` : ''}</p></div><button onClick={() => completeAction(a.id)} className="shrink-0 text-xs px-2.5 py-1.5 rounded-lg border border-[var(--av-border)] hover:bg-white">Complete</button></div>)}</div></section>}

    {renewalQueue.length > 0 && <section className="av-card-base av-visual-card av-visual-card--relationship p-4"><div className="flex items-center gap-2 mb-3"><CalendarClock size={17} /><h2 className="font-semibold">Renewal queue</h2><span className="text-xs text-[var(--av-text-muted)]">Next 45 days</span></div><div className="grid md:grid-cols-2 xl:grid-cols-3 gap-2">{renewalQueue.map(a => { const c = contactMap.get(a.contact_id); const days = daysUntilRenewal(a.renewal_date!) ?? 0; return <article key={a.id} className="rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] p-3"><div className="flex items-start justify-between gap-2"><div className="min-w-0"><p className="text-sm font-semibold truncate">{c?.name || 'Unknown customer'}</p><p className="text-xs text-[var(--av-text-muted)]">{formatDate(new Date(a.renewal_date!))} · {days === 0 ? 'Due today' : `${days} days left`}</p></div><Badge text={a.health_status.replace('_', ' ')} tone={healthTone(a.health_status)} /></div><p className="mt-2 text-xs text-[var(--av-text-secondary)]">Owner: {a.owner_id ? ownerMap.get(a.owner_id) || 'Assigned' : 'Unassigned'}</p><button onClick={() => { setSelected(a); setShowModal(true) }} className="mt-3 text-xs font-semibold text-[var(--av-primary)]">Review renewal</button></article> })}</div></section>}

    {loading ? <div className="p-12 flex justify-center"><Loader2 className="animate-spin" /></div> : filtered.length === 0 ? <Empty onAdd={() => setShowModal(true)} /> : <div className="grid md:grid-cols-2 xl:grid-cols-3 gap-3">{filtered.map(a => {
      const c = contactMap.get(a.contact_id); const score = derivedHealth(a); const tone = healthTone(a.health_status)
      return <article key={a.id} className="av-card-base av-visual-card av-visual-card--relationship p-4 hover:shadow-[var(--av-shadow-sm)] transition-shadow">
        <div className="flex items-start gap-3"><div className="w-11 h-11 rounded-xl flex items-center justify-center font-bold text-sm" style={{ background: `${tone}15`, color: tone }}>{Math.round(score)}</div><div className="min-w-0 flex-1"><h3 className="font-semibold truncate">{c?.name || 'Unknown customer'}</h3><p className="text-xs text-[var(--av-text-muted)] truncate">{c?.email || 'No email'}</p></div><button onClick={() => { setSelected(a); setShowModal(true) }} className="text-xs text-[var(--av-primary)]">Edit</button></div>
        <div className="flex flex-wrap gap-1.5 mt-3"><Badge text={a.health_status.replace('_', ' ')} tone={tone} /><Badge text={a.lifecycle_stage.replace('_', ' ')} /><Badge text={a.renewal_date ? `renewal ${formatDate(new Date(a.renewal_date))}` : 'no renewal date'} /></div>
        <div className="mt-3 text-xs text-[var(--av-text-secondary)] space-y-1"><p>Owner: {a.owner_id ? ownerMap.get(a.owner_id) || 'Assigned' : 'Unassigned'}</p><p>NPS: {a.nps_score ?? 'Not measured'}</p><p>Next touch: {a.next_touch_at ? formatDateTime(new Date(a.next_touch_at)) : 'Not scheduled'}</p></div>
      </article>
    })}</div>}

    {showModal && <SuccessModal businessId={businessId!} account={selected} contacts={contacts} staffList={staffList} onClose={() => setShowModal(false)} onSaved={() => { setShowModal(false); void load() }} />}
  </div>
}

function Metric({ label, value, tone = 'var(--av-text)' }: { label: string; value: number; tone?: string }) { return <div className="av-card-base av-visual-card av-visual-card--relationship p-4"><p className="text-xs text-[var(--av-text-muted)]">{label}</p><p className="text-2xl font-bold mt-1" style={{ color: tone }}>{value}</p></div> }
function Badge({ text, tone }: { text: string; tone?: string }) { return <span className="text-[10px] px-2 py-1 rounded-full bg-[var(--av-surface)] capitalize" style={tone ? { color: tone } : undefined}>{text}</span> }
function Empty({ onAdd }: { onAdd: () => void }) { return <div className="rounded-2xl bg-white border border-[var(--av-border)] p-12 text-center"><HeartHandshake size={32} className="mx-auto text-[var(--av-text-muted)] mb-3" /><p className="font-medium">No Customer Success accounts yet.</p><p className="text-sm text-[var(--av-text-muted)] mt-1">Create a success account for important customers and track health, renewal and outcomes.</p><button onClick={onAdd} className="mt-4 px-4 py-2 rounded-xl bg-[var(--av-primary)] text-white text-sm">Create account</button></div> }

function SuccessModal({ businessId, account, contacts, staffList, onClose, onSaved }: { businessId: string; account: Account | null; contacts: Contact[]; staffList: Staff[]; onClose: () => void; onSaved: () => void }) {
  const { showToast } = useToast(); const [contactId, setContactId] = useState(account?.contact_id || ''); const [ownerId, setOwnerId] = useState(account?.owner_id || ''); const [health, setHealth] = useState(String(account?.health_score ?? 50)); const [status, setStatus] = useState(account?.health_status || 'watch'); const [stage, setStage] = useState(account?.lifecycle_stage || 'onboarding'); const [renewal, setRenewal] = useState(account?.renewal_date || ''); const [nps, setNps] = useState(account?.nps_score?.toString() || ''); const [plan, setPlan] = useState(account?.success_plan || ''); const [nextTouch, setNextTouch] = useState(account?.next_touch_at ? account.next_touch_at.slice(0, 16) : ''); const [saving, setSaving] = useState(false)
  const save = async () => {
    if (!contactId) { showToast('Select a customer.', 'error'); return }
    setSaving(true)
    const payload = { business_id: businessId, contact_id: contactId, owner_id: ownerId || null, health_score: Number(health), health_status: status, lifecycle_stage: stage, renewal_date: renewal || null, nps_score: nps === '' ? null : Number(nps), success_plan: plan.trim() || null, next_touch_at: nextTouch ? new Date(nextTouch).toISOString() : null }
    const query = account ? supabase.from('customer_success_accounts').update(payload).eq('id', account.id).eq('business_id', businessId) : supabase.from('customer_success_accounts').insert(payload)
    const { error } = await query
    setSaving(false); if (error) { showToast(error.code === '23505' ? 'This customer already has a success account.' : 'Could not save customer success account.', 'error'); return }
    showToast(account ? 'Customer success account updated.' : 'Customer success account created.'); onSaved()
  }
  return <div className="fixed inset-0 z-50 bg-black/30 flex items-end md:items-center justify-center p-0 md:p-6"><div className="bg-white w-full md:max-w-xl md:rounded-2xl rounded-t-2xl max-h-[90vh] overflow-auto"><div className="p-5 border-b border-[var(--av-border)] flex items-center justify-between"><h2 className="font-semibold">{account ? 'Edit customer success' : 'New customer success account'}</h2><button onClick={onClose}><X size={18} /></button></div><div className="p-5 grid md:grid-cols-2 gap-3"><Field label="Customer"><select value={contactId} onChange={e => setContactId(e.target.value)} disabled={!!account} className="input"><option value="">Select customer</option>{contacts.map(c => <option key={c.id} value={c.id}>{c.name}{c.email ? ` — ${c.email}` : ''}</option>)}</select></Field><Field label="Owner"><select value={ownerId} onChange={e => setOwnerId(e.target.value)} className="input"><option value="">Unassigned</option>{staffList.map(s => <option key={s.id} value={s.id}>{s.name}</option>)}</select></Field><Field label="Health score"><input className="input" type="number" min="0" max="100" value={health} onChange={e => setHealth(e.target.value)} /></Field><Field label="Health status"><select className="input" value={status} onChange={e => setStatus(e.target.value)}>{healthOptions.map(x => <option key={x} value={x}>{x.replace('_', ' ')}</option>)}</select></Field><Field label="Lifecycle"><select className="input" value={stage} onChange={e => setStage(e.target.value)}>{lifecycleOptions.map(x => <option key={x} value={x}>{x.replace('_', ' ')}</option>)}</select></Field><Field label="Renewal date"><input className="input" type="date" value={renewal} onChange={e => setRenewal(e.target.value)} /></Field><Field label="NPS"><input className="input" type="number" min="-100" max="100" value={nps} onChange={e => setNps(e.target.value)} placeholder="-100 to 100" /></Field><Field label="Next touch"><input className="input" type="datetime-local" value={nextTouch} onChange={e => setNextTouch(e.target.value)} /></Field><label className="md:col-span-2 text-xs text-[var(--av-text-secondary)]">Success plan<textarea className="input mt-1 min-h-24" value={plan} onChange={e => setPlan(e.target.value)} placeholder="Desired outcomes, adoption milestones and expansion plan" /></label></div><div className="p-5 border-t border-[var(--av-border)] flex justify-end gap-2"><button onClick={onClose} className="px-4 py-2 rounded-xl border border-[var(--av-border)] text-sm">Cancel</button><button disabled={saving} onClick={() => void save()} className="px-4 py-2 rounded-xl bg-[var(--av-primary)] text-white text-sm inline-flex items-center gap-2">{saving && <Loader2 size={14} className="animate-spin" />}{account ? 'Save changes' : 'Create account'}</button></div></div></div>
}
function Field({ label, children }: { label: string; children: React.ReactNode }) { return <label className="text-xs text-[var(--av-text-secondary)]">{label}{children}</label> }
