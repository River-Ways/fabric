import { formatDate, formatDateTime } from '../lib/format'
import { useCallback, useEffect, useMemo, useState } from 'react'
import { HeartHandshake, Plus, Search, CalendarClock, X, Loader2 } from 'lucide-react'
import { supabase } from '../lib/supabase'
import { useAuth } from '../lib/AuthContext'
import { useToast } from '../components/Toast'

type Contact = { id: string; name: string; email: string | null }
type Account = {
  id: string; contact_id: string; owner_id: string | null; health_score: number | null; health_status: string
  health_assessment_source: 'not_assessed' | 'legacy_unverified' | 'manual' | 'evidence_derived'
  health_assessed_at: string | null; health_assessed_by: string | null; health_assessment_note: string | null
  lifecycle_stage: string; renewal_date: string | null; nps_score: number | null; success_plan: string | null
  goals: unknown[]; last_touch_at: string | null; next_touch_at: string | null; notes: string | null
}
type Action = { id: string; success_account_id: string; action_type: string; title: string; owner_id: string | null; due_at: string | null; status: string }
type Staff = { id: string; name: string }

const healthOptions = ['not_assessed', 'healthy', 'watch', 'at_risk', 'critical']
const lifecycleOptions = ['onboarding', 'adopted', 'expansion', 'renewal', 'at_risk', 'churned']

function healthTone(status: string) {
  if (status === 'healthy') return 'var(--av-success)'
  if (status === 'watch') return 'var(--av-warning)'
  return 'var(--av-danger)'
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
  const [showModal, setShowModal] = useState(false)
  const [selected, setSelected] = useState<Account | null>(null)

  const load = useCallback(async () => {
    if (!businessId) return
    setLoading(true)
    try {
      const [{ data: a, error: ae }, { data: c }, { data: s }, { data: ac }] = await Promise.all([
        supabase.from('customer_success_accounts').select('*').eq('business_id', businessId).order('health_score', { ascending: true, nullsFirst: true }),
        supabase.from('contacts').select('id,name,email').eq('business_id', businessId).order('name').limit(1000),
        supabase.from('staff').select('id,name').eq('business_id', businessId).order('name').limit(500),
        supabase.from('customer_success_actions').select('id,success_account_id,action_type,title,owner_id,due_at,status').eq('business_id', businessId).neq('status', 'done').order('due_at').limit(500),
      ])
      if (ae) throw ae
      setAccounts((a || []) as Account[])
      setContacts((c || []) as Contact[])
      setStaffList((s || []) as Staff[])
      setActions((ac || []) as Action[])
    } catch (e) {
      console.error('Customer Success load failed:', e)
      showToast('Customer Success could not be loaded.', 'error')
    } finally { setLoading(false) }
  }, [businessId, showToast])

  useEffect(() => { void load() }, [load])

  const contactMap = useMemo(() => new Map(contacts.map(c => [c.id, c])), [contacts])
  const ownerMap = useMemo(() => new Map(staffList.map(s => [s.id, s.name])), [staffList])
  const filtered = accounts.filter(a => {
    const c = contactMap.get(a.contact_id)
    const matchesSearch = !search || `${c?.name || ''} ${c?.email || ''}`.toLowerCase().includes(search.toLowerCase())
    const assessed = ['manual', 'evidence_derived'].includes(a.health_assessment_source) && a.health_score !== null
    const statusMatches = filter === 'all' || (lifecycleOptions.includes(filter) ? a.lifecycle_stage === filter : filter === 'not_assessed' ? !assessed : assessed && a.health_status === filter)
    return matchesSearch && statusMatches
  })
  const atRisk = accounts.filter(a => ['manual', 'evidence_derived'].includes(a.health_assessment_source) && ['at_risk', 'critical'].includes(a.health_status)).length
  const upcomingRenewals = accounts.filter(a => a.renewal_date && (new Date(a.renewal_date).getTime() - Date.now()) / 86400000 <= 45 && new Date(a.renewal_date).getTime() >= Date.now()).length
  const openActions = actions.length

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
    </div>

    <div className="flex flex-col md:flex-row gap-2">
      <div className="relative flex-1"><Search size={16} className="absolute left-3 top-3 text-[var(--av-text-muted)]" /><input value={search} onChange={e => setSearch(e.target.value)} placeholder="Search customers" className="w-full pl-9 pr-3 py-2.5 rounded-xl border border-[var(--av-border)] bg-white text-sm outline-none" /></div>
      <select value={filter} onChange={e => setFilter(e.target.value)} className="px-3 py-2.5 rounded-xl border border-[var(--av-border)] bg-white text-sm">
        <option value="all">All customers</option>{healthOptions.map(x => <option key={x} value={x}>{x.replace('_', ' ')}</option>)}{lifecycleOptions.map(x => <option key={x} value={x}>{x.replace('_', ' ')}</option>)}
      </select>
    </div>

    {openActions > 0 && <section className="av-card-base av-visual-card av-visual-card--relationship p-4"><div className="flex items-center gap-2 mb-3"><CalendarClock size={17} /><h2 className="font-semibold">Customer actions</h2></div><div className="space-y-2">{actions.slice(0, 8).map(a => <div key={a.id} className="flex items-center gap-3 p-3 rounded-xl bg-[var(--av-surface)]"><div className="flex-1 min-w-0"><p className="text-sm font-medium truncate">{a.title}</p><p className="text-xs text-[var(--av-text-muted)]">{contactMap.get(accounts.find(x => x.id === a.success_account_id)?.contact_id || '')?.name || 'Customer'}{a.due_at ? ` · due ${formatDate(new Date(a.due_at))}` : ''}</p></div><button onClick={() => completeAction(a.id)} className="shrink-0 text-xs px-2.5 py-1.5 rounded-lg border border-[var(--av-border)] hover:bg-white">Complete</button></div>)}</div></section>}

    {loading ? <div className="p-12 flex justify-center"><Loader2 className="animate-spin" /></div> : filtered.length === 0 ? <Empty onAdd={() => setShowModal(true)} /> : <div className="grid md:grid-cols-2 xl:grid-cols-3 gap-3">{filtered.map(a => {
      const c = contactMap.get(a.contact_id); const assessed = ['manual', 'evidence_derived'].includes(a.health_assessment_source) && a.health_score !== null; const tone = assessed ? healthTone(a.health_status) : 'var(--av-text-muted)'
      return <article key={a.id} className="av-card-base av-visual-card av-visual-card--relationship p-4 hover:shadow-[var(--av-shadow-sm)] transition-shadow">
        <div className="flex items-start gap-3"><div className="w-11 h-11 rounded-xl flex items-center justify-center font-bold text-sm" style={{ background: `${tone}15`, color: tone }}>{assessed ? Math.round(a.health_score!) : '—'}</div><div className="min-w-0 flex-1"><h3 className="font-semibold truncate">{c?.name || 'Unknown customer'}</h3><p className="text-xs text-[var(--av-text-muted)] truncate">{c?.email || 'No email'}</p></div><button onClick={() => { setSelected(a); setShowModal(true) }} className="text-xs text-[var(--av-primary)]">Edit</button></div>
        <div className="flex flex-wrap gap-1.5 mt-3"><Badge text={assessed ? a.health_status.replace('_', ' ') : (a.health_assessment_source === 'legacy_unverified' ? 'legacy · unverified' : 'not assessed')} tone={tone} /><Badge text={a.lifecycle_stage.replace('_', ' ')} /><Badge text={a.renewal_date ? `renewal ${formatDate(new Date(a.renewal_date))}` : 'no renewal date'} /></div>
        <div className="mt-3 text-xs text-[var(--av-text-secondary)] space-y-1"><p>Owner: {a.owner_id ? ownerMap.get(a.owner_id) || 'Assigned' : 'Unassigned'}</p><p>Health evidence: {a.health_assessment_source === 'manual' ? `Manual · ${a.health_assessed_at ? formatDate(new Date(a.health_assessed_at)) : 'date unavailable'}` : a.health_assessment_source === 'evidence_derived' ? 'Evidence-derived' : a.health_assessment_source === 'legacy_unverified' ? 'Legacy value · unverified' : 'No assessment'}</p><p>NPS: {a.nps_score ?? 'Not measured'}</p><p>Next touch: {a.next_touch_at ? formatDateTime(new Date(a.next_touch_at)) : 'Not scheduled'}</p></div>
      </article>
    })}</div>}

    {showModal && <SuccessModal businessId={businessId!} account={selected} contacts={contacts} staffList={staffList} onClose={() => setShowModal(false)} onSaved={() => { setShowModal(false); void load() }} />}
  </div>
}

function Metric({ label, value, tone = 'var(--av-text)' }: { label: string; value: number; tone?: string }) { return <div className="av-card-base av-visual-card av-visual-card--relationship p-4"><p className="text-xs text-[var(--av-text-muted)]">{label}</p><p className="text-2xl font-bold mt-1" style={{ color: tone }}>{value}</p></div> }
function Badge({ text, tone }: { text: string; tone?: string }) { return <span className="text-[10px] px-2 py-1 rounded-full bg-[var(--av-surface)] capitalize" style={tone ? { color: tone } : undefined}>{text}</span> }
function Empty({ onAdd }: { onAdd: () => void }) { return <div className="rounded-2xl bg-white border border-[var(--av-border)] p-12 text-center"><HeartHandshake size={32} className="mx-auto text-[var(--av-text-muted)] mb-3" /><p className="font-medium">No Customer Success accounts yet.</p><p className="text-sm text-[var(--av-text-muted)] mt-1">Create a success account for important customers and track health, renewal and outcomes.</p><button onClick={onAdd} className="mt-4 px-4 py-2 rounded-xl bg-[var(--av-primary)] text-white text-sm">Create account</button></div> }

function SuccessModal({ businessId, account, contacts, staffList, onClose, onSaved }: { businessId: string; account: Account | null; contacts: Contact[]; staffList: Staff[]; onClose: () => void; onSaved: () => void }) {
  const { staff } = useAuth(); const { showToast } = useToast(); const [contactId, setContactId] = useState(account?.contact_id || ''); const [ownerId, setOwnerId] = useState(account?.owner_id || ''); const [health, setHealth] = useState(account?.health_assessment_source === 'manual' && account.health_score !== null ? String(account.health_score) : ''); const [status, setStatus] = useState(account && ['manual', 'evidence_derived'].includes(account.health_assessment_source) ? account.health_status : 'not_assessed'); const [healthNote, setHealthNote] = useState(account?.health_assessment_source === 'manual' ? account.health_assessment_note || '' : ''); const [stage, setStage] = useState(account?.lifecycle_stage || 'onboarding'); const [renewal, setRenewal] = useState(account?.renewal_date || ''); const [nps, setNps] = useState(account?.nps_score?.toString() || ''); const [plan, setPlan] = useState(account?.success_plan || ''); const [nextTouch, setNextTouch] = useState(account?.next_touch_at ? account.next_touch_at.slice(0, 16) : ''); const [saving, setSaving] = useState(false)
  const save = async () => {
    if (!contactId) { showToast('Select a customer.', 'error'); return }
    const hasAssessment = health.trim() !== ''
    const clearAssessment = account?.health_assessment_source === 'manual' && !hasAssessment
    const parsedHealth = hasAssessment ? Number(health) : null
    const assessmentChanged = hasAssessment && (!account || account.health_assessment_source !== 'manual' || Number(account.health_score) !== parsedHealth || account.health_status !== status || account.health_assessment_note !== healthNote.trim())
    if (assessmentChanged && (!Number.isFinite(parsedHealth) || parsedHealth! < 0 || parsedHealth! > 100)) { showToast('Health score must be between 0 and 100.', 'error'); return }
    if (assessmentChanged && (!healthNote.trim() || status === 'not_assessed')) { showToast('Add an assessment reason and choose an assessed status.', 'error'); return }
    if (assessmentChanged && !staff?.id) { showToast('Your staff identity is unavailable; health assessment cannot be attributed.', 'error'); return }
    setSaving(true)
    const healthFields = assessmentChanged
      ? { health_score: parsedHealth, health_status: status, health_assessment_source: 'manual', health_assessed_at: new Date().toISOString(), health_assessed_by: staff!.id, health_assessment_note: healthNote.trim() }
      : clearAssessment
        ? { health_score: null, health_status: 'not_assessed', health_assessment_source: 'not_assessed', health_assessed_at: null, health_assessed_by: null, health_assessment_note: null }
        : account
          ? { health_score: account.health_score, health_status: account.health_status, health_assessment_source: account.health_assessment_source, health_assessed_at: account.health_assessed_at, health_assessed_by: account.health_assessed_by, health_assessment_note: account.health_assessment_note }
          : { health_score: null, health_status: 'not_assessed', health_assessment_source: 'not_assessed', health_assessed_at: null, health_assessed_by: null, health_assessment_note: null }
    const payload = { business_id: businessId, contact_id: contactId, owner_id: ownerId || null, ...healthFields, lifecycle_stage: stage, renewal_date: renewal || null, nps_score: nps === '' ? null : Number(nps), success_plan: plan.trim() || null, next_touch_at: nextTouch ? new Date(nextTouch).toISOString() : null }
    const query = account ? supabase.from('customer_success_accounts').update(payload).eq('id', account.id).eq('business_id', businessId) : supabase.from('customer_success_accounts').insert(payload)
    const { error } = await query
    setSaving(false); if (error) { showToast(error.code === '23505' ? 'This customer already has a success account.' : 'Could not save customer success account.', 'error'); return }
    showToast(account ? 'Customer success account updated.' : 'Customer success account created.'); onSaved()
  }
  return <div className="fixed inset-0 z-50 bg-black/30 flex items-end md:items-center justify-center p-0 md:p-6"><div className="bg-white w-full md:max-w-xl md:rounded-2xl rounded-t-2xl max-h-[90vh] overflow-auto"><div className="p-5 border-b border-[var(--av-border)] flex items-center justify-between"><h2 className="font-semibold">{account ? 'Edit customer success' : 'New customer success account'}</h2><button onClick={onClose}><X size={18} /></button></div><div className="p-5 grid md:grid-cols-2 gap-3"><Field label="Customer"><select value={contactId} onChange={e => setContactId(e.target.value)} disabled={!!account} className="input"><option value="">Select customer</option>{contacts.map(c => <option key={c.id} value={c.id}>{c.name}{c.email ? ` — ${c.email}` : ''}</option>)}</select></Field><Field label="Owner"><select value={ownerId} onChange={e => setOwnerId(e.target.value)} className="input"><option value="">Unassigned</option>{staffList.map(s => <option key={s.id} value={s.id}>{s.name}</option>)}</select></Field><Field label="Manual health assessment (optional)"><input className="input" type="number" min="0" max="100" value={health} onChange={e => setHealth(e.target.value)} placeholder="Leave blank if unknown" /></Field><Field label="Assessment status"><select className="input" value={status} onChange={e => setStatus(e.target.value)}>{healthOptions.map(x => <option key={x} value={x}>{x.replace('_', ' ')}</option>)}</select></Field><label className="md:col-span-2 text-xs text-[var(--av-text-secondary)]">Assessment reason (required when entering a score)<textarea className="input mt-1 min-h-20" value={healthNote} onChange={e => setHealthNote(e.target.value)} placeholder="Record observable customer evidence and the reason for this assessment" /></label><Field label="Lifecycle"><select className="input" value={stage} onChange={e => setStage(e.target.value)}>{lifecycleOptions.map(x => <option key={x} value={x}>{x.replace('_', ' ')}</option>)}</select></Field><Field label="Renewal date"><input className="input" type="date" value={renewal} onChange={e => setRenewal(e.target.value)} /></Field><Field label="NPS"><input className="input" type="number" min="-100" max="100" value={nps} onChange={e => setNps(e.target.value)} placeholder="-100 to 100" /></Field><Field label="Next touch"><input className="input" type="datetime-local" value={nextTouch} onChange={e => setNextTouch(e.target.value)} /></Field><label className="md:col-span-2 text-xs text-[var(--av-text-secondary)]">Success plan<textarea className="input mt-1 min-h-24" value={plan} onChange={e => setPlan(e.target.value)} placeholder="Desired outcomes, adoption milestones and expansion plan" /></label></div><div className="p-5 border-t border-[var(--av-border)] flex justify-end gap-2"><button onClick={onClose} className="px-4 py-2 rounded-xl border border-[var(--av-border)] text-sm">Cancel</button><button disabled={saving} onClick={() => void save()} className="px-4 py-2 rounded-xl bg-[var(--av-primary)] text-white text-sm inline-flex items-center gap-2">{saving && <Loader2 size={14} className="animate-spin" />}{account ? 'Save changes' : 'Create account'}</button></div></div></div>
}
function Field({ label, children }: { label: string; children: React.ReactNode }) { return <label className="text-xs text-[var(--av-text-secondary)]">{label}{children}</label> }
