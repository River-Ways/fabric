import { useEffect, useState } from 'react'
import { formatDateTime } from '../lib/format'
import { ShieldCheck, Scale, PlayCircle, Plus, CheckCircle2 } from 'lucide-react'
import { supabase } from '../lib/supabase'
import { useAuth } from '../lib/AuthContext'
import { useToast } from './Toast'

type Policy = {
  id: string
  organization_id: string
  retention_days: number
  deletion_grace_days: number
  export_window_days: number
  processing_enabled: boolean
  policy_version: number
  notes: string | null
}

type Hold = {
  id: string
  organization_id: string
  scope_type: string
  scope_id: string | null
  data_domain: string | null
  reason: string
  status: string
  placed_at: string
}

type Run = {
  id: string
  status: string
  started_at: string
  completed_at: string | null
  candidates_count: number
  processed_count: number
  deferred_count: number
  notes: string | null
}

export default function PrivacyRetentionSection() {
  const { staff, session } = useAuth()
  const { showToast } = useToast()
  const [organizationId, setOrganizationId] = useState<string | null>(null)
  const [policy, setPolicy] = useState<Policy | null>(null)
  const [holds, setHolds] = useState<Hold[]>([])
  const [runs, setRuns] = useState<Run[]>([])
  const [loading, setLoading] = useState(true)
  const [canManageOrganization, setCanManageOrganization] = useState(false)
  const [loadError, setLoadError] = useState(false)
  const [saving, setSaving] = useState(false)
  const [showHold, setShowHold] = useState(false)
  const [form, setForm] = useState({
    retention_days: '3650',
    deletion_grace_days: '30',
    export_window_days: '30',
    processing_enabled: false,
    notes: '',
  })
  const [holdForm, setHoldForm] = useState({
    scope_type: 'organization',
    data_domain: 'account',
    reason: '',
  })

  async function load() {
    if (!staff?.business_id || !session?.user?.id) {
      setCanManageOrganization(false)
      setLoading(false)
      return
    }
    setLoading(true)
    setLoadError(false)
    setCanManageOrganization(false)
    setOrganizationId(null)
    setPolicy(null)
    setHolds([])
    setRuns([])
    try {
      const { data: business, error: businessError } = await supabase
        .from('businesses')
        .select('organization_id')
        .eq('id', staff.business_id)
        .maybeSingle()
      if (businessError) throw businessError
      const orgId = business?.organization_id ?? null
      setOrganizationId(orgId)
      if (!orgId) {
        setCanManageOrganization(false)
        setPolicy(null); setHolds([]); setRuns([])
        return
      }

      // Resolve the organization-level role from the caller's own membership
      // row. This controls presentation only; table RLS and each RPC enforce
      // authorization independently on the server.
      const { data: membership, error: membershipError } = await supabase
        .from('organization_memberships')
        .select('id')
        .eq('organization_id', orgId)
        .eq('user_id', session.user.id)
        .eq('is_active', true)
        .in('role', ['group_owner', 'group_admin'])
        .maybeSingle()
      if (membershipError) throw membershipError

      const hasManagementAccess = Boolean(membership)
      setCanManageOrganization(hasManagementAccess)
      if (!hasManagementAccess) {
        setPolicy(null); setHolds([]); setRuns([])
        return
      }

      const [{ data: p, error: pError }, { data: h, error: hError }, { data: r, error: rError }] = await Promise.all([
        supabase.from('organization_data_retention_policies').select('*').eq('organization_id', orgId).maybeSingle(),
        supabase.from('organization_legal_holds').select('id,organization_id,scope_type,scope_id,data_domain,reason,status,placed_at').eq('organization_id', orgId).eq('status', 'active').order('placed_at', { ascending: false }),
        supabase.from('privacy_processing_runs').select('id,status,started_at,completed_at,candidates_count,processed_count,deferred_count,notes').eq('organization_id', orgId).order('started_at', { ascending: false }).limit(8),
      ])
      if (pError) throw pError
      if (hError) throw hError
      if (rError) throw rError
      setPolicy(p)
      if (p) setForm({
        retention_days: String(p.retention_days),
        deletion_grace_days: String(p.deletion_grace_days),
        export_window_days: String(p.export_window_days),
        processing_enabled: p.processing_enabled,
        notes: p.notes ?? '',
      })
      setHolds(h ?? [])
      setRuns(r ?? [])
    } catch (e) {
      console.error('[PrivacyRetentionSection] Failed to load organization retention access:', e)
      setLoadError(true)
      showToast('Privacy controls could not be loaded. Please retry.', 'error')
    } finally {
      setLoading(false)
    }
  }

  useEffect(() => { void load() }, [staff?.business_id, session?.user?.id])

  async function savePolicy() {
    if (!organizationId) return
    const retentionDays = Number(form.retention_days)
    const graceDays = Number(form.deletion_grace_days)
    const exportDays = Number(form.export_window_days)
    if (![retentionDays, graceDays, exportDays].every(Number.isInteger) || retentionDays < 1 || graceDays < 0 || exportDays < 0) {
      showToast('Enter valid retention, grace-period and export-window days.', 'error')
      return
    }
    setSaving(true)
    try {
      const { error } = await supabase.rpc('upsert_organization_retention_policy', {
        p_organization_id: organizationId,
        p_retention_days: retentionDays,
        p_deletion_grace_days: graceDays,
        p_export_window_days: exportDays,
        p_processing_enabled: form.processing_enabled,
        p_notes: form.notes.trim() || null,
      })
      if (error) throw error
      showToast('Privacy retention policy saved.', 'success')
      await load()
    } catch (e) {
      showToast('Could not save retention policy: ' + (e instanceof Error ? e.message : String(e)), 'error')
    } finally { setSaving(false) }
  }

  async function addHold() {
    if (!organizationId || !holdForm.reason.trim()) {
      showToast('A legal-hold reason is required.', 'error')
      return
    }
    setSaving(true)
    try {
      const { error } = await supabase.rpc('create_organization_legal_hold', {
        p_organization_id: organizationId,
        p_scope_type: holdForm.scope_type,
        p_scope_id: null,
        p_data_domain: holdForm.data_domain || null,
        p_reason: holdForm.reason.trim(),
      })
      if (error) throw error
      setShowHold(false)
      setHoldForm({ scope_type: 'organization', data_domain: 'account', reason: '' })
      showToast('Legal hold placed.', 'success')
      await load()
    } catch (e) {
      showToast('Could not place legal hold: ' + (e instanceof Error ? e.message : String(e)), 'error')
    } finally { setSaving(false) }
  }

  async function releaseHold(id: string) {
    if (!confirm('Release this legal hold?')) return
    try {
      const { error } = await supabase.rpc('release_organization_legal_hold', { p_hold_id: id })
      if (error) throw error
      showToast('Legal hold released.', 'success')
      await load()
    } catch (e) {
      showToast('Could not release legal hold: ' + (e instanceof Error ? e.message : String(e)), 'error')
    }
  }

  async function startRun() {
    if (!organizationId) return
    try {
      const { error } = await supabase.rpc('start_privacy_processing_run', {
        p_organization_id: organizationId,
        p_notes: 'Owner/admin requested a privacy retention processing run.',
      })
      if (error) throw error
      showToast('Processing run planned. No data is deleted by this control.', 'success')
      await load()
    } catch (e) {
      showToast('Could not start privacy processing: ' + (e instanceof Error ? e.message : String(e)), 'error')
    }
  }

  if (loading) return <section className="bg-white rounded-2xl border border-black/[0.06] p-6 text-sm text-[var(--av-text-muted)]">Loading privacy controls…</section>
  if (loadError) return <section role="alert" className="bg-white rounded-2xl border border-[var(--av-danger)]/20 p-6 text-sm text-[var(--av-danger)]">Privacy controls could not be loaded. Please retry.</section>
  if (!organizationId) return <section className="bg-white rounded-2xl border border-black/[0.06] p-6 text-sm text-[var(--av-text-muted)]">This business is not attached to a global organization yet.</section>
  if (!canManageOrganization) return <section className="bg-white rounded-2xl border border-black/[0.06] p-6 text-sm text-[var(--av-text-muted)]">Organization owner or admin permission is required to manage privacy retention controls.</section>

  return (
    <section className="mt-6 bg-white rounded-2xl border border-black/[0.06] overflow-hidden">
      <div className="p-5 border-b border-black/[0.06] flex items-start justify-between gap-4">
        <div>
          <div className="flex items-center gap-2"><ShieldCheck size={20} className="text-[var(--av-primary)]"/><h2 className="font-semibold">Privacy & retention</h2></div>
          <p className="text-xs text-[var(--av-text-muted)] mt-1 max-w-2xl">Control how long organization data is retained, whether processing is enabled, and which records are protected by legal hold.</p>
        </div>
        <button type="button" onClick={()=>void startRun()} className="inline-flex items-center gap-2 px-3 py-2 rounded-xl border border-[var(--av-border)] text-sm">
          <PlayCircle size={15}/> Plan processing
        </button>
      </div>

      <div className="p-5 grid gap-5 lg:grid-cols-2">
        <div className="rounded-xl border border-[var(--av-border)] p-4">
          <div className="flex items-center gap-2 mb-4"><ShieldCheck size={16}/><h3 className="font-medium">Retention policy</h3></div>
          <div className="grid grid-cols-1 sm:grid-cols-3 gap-3">
            <NumberField label="Retention (days)" value={form.retention_days} onChange={v=>setForm({...form,retention_days:v})}/>
            <NumberField label="Deletion grace" value={form.deletion_grace_days} onChange={v=>setForm({...form,deletion_grace_days:v})}/>
            <NumberField label="Export window" value={form.export_window_days} onChange={v=>setForm({...form,export_window_days:v})}/>
          </div>
          <label className="flex items-center gap-3 mt-4 text-sm">
            <input type="checkbox" checked={form.processing_enabled} onChange={e=>setForm({...form,processing_enabled:e.target.checked})}/>
            Enable retention processing
          </label>
          <textarea value={form.notes} onChange={e=>setForm({...form,notes:e.target.value})} rows={3} placeholder="Policy notes" className="w-full mt-3 px-3 py-2 rounded-xl border border-[var(--av-border)] text-sm"/>
          <div className="flex items-center justify-between mt-3">
            <span className="text-xs text-[var(--av-text-muted)]">{policy ? `Policy v${policy.policy_version}` : 'No policy configured'}</span>
            <button type="button" onClick={()=>void savePolicy()} disabled={saving} className="px-4 py-2 rounded-xl bg-[var(--av-primary)] text-white text-sm font-medium">{saving?'Saving…':'Save policy'}</button>
          </div>
        </div>

        <div className="rounded-xl border border-[var(--av-border)] p-4">
          <div className="flex items-center justify-between mb-4"><div className="flex items-center gap-2"><Scale size={16}/><h3 className="font-medium">Active legal holds</h3></div><button type="button" onClick={()=>setShowHold(true)} className="inline-flex items-center gap-1 px-2.5 py-1.5 rounded-lg border text-xs"><Plus size={13}/> Add hold</button></div>
          {holds.length ? <div className="space-y-2">{holds.map(h=><div key={h.id} className="rounded-lg bg-[var(--av-surface)] p-3"><div className="flex justify-between gap-3"><div><div className="text-sm font-medium capitalize">{h.scope_type.replace(/_/g,' ')}</div><div className="text-xs text-[var(--av-text-muted)]">{h.data_domain || 'all data'} · {h.reason}</div></div><button type="button" onClick={()=>void releaseHold(h.id)} className="text-xs font-medium text-[var(--av-danger)]">Release</button></div></div>)}</div> : <div className="text-sm text-[var(--av-text-muted)]">No active legal holds.</div>}
        </div>

        <div className="lg:col-span-2 rounded-xl border border-[var(--av-border)] p-4">
          <div className="flex items-center gap-2 mb-3"><CheckCircle2 size={16}/><h3 className="font-medium">Processing history</h3></div>
          {runs.length ? <div className="space-y-2">{runs.map(r=><div key={r.id} className="flex flex-wrap items-center gap-3 text-sm"><span className="font-medium capitalize">{r.status}</span><span className="text-[var(--av-text-muted)]">{formatDateTime(r.started_at)}</span><span>{r.processed_count} processed</span><span>{r.deferred_count} deferred</span><span>{r.candidates_count} candidates</span></div>)}</div> : <div className="text-sm text-[var(--av-text-muted)]">No privacy processing runs recorded.</div>}
          <p className="text-xs text-[var(--av-text-muted)] mt-3">Planning a run records an auditable request. Actual destructive deletion remains server-controlled and is never performed by this browser surface.</p>
        </div>
      </div>

      {showHold && <div className="fixed inset-0 z-50 bg-black/40 flex items-center justify-center p-4" onClick={()=>setShowHold(false)}>
        <div className="bg-white rounded-2xl w-full max-w-md p-5" onClick={e=>e.stopPropagation()}>
          <h3 className="font-semibold text-lg">Place legal hold</h3>
          <p className="text-xs text-[var(--av-text-muted)] mt-1">A hold prevents eligible privacy processing for the selected scope.</p>
          <label className="block mt-4 text-sm"><span className="block text-xs font-medium mb-1">Scope</span><select value={holdForm.scope_type} onChange={e=>setHoldForm({...holdForm,scope_type:e.target.value})} className="w-full px-3 py-2 rounded-xl border"><option value="organization">Organization</option><option value="data_domain">Data domain</option></select></label>
          <label className="block mt-3 text-sm"><span className="block text-xs font-medium mb-1">Data domain</span><select value={holdForm.data_domain} onChange={e=>setHoldForm({...holdForm,data_domain:e.target.value})} className="w-full px-3 py-2 rounded-xl border"><option value="account">Account</option><option value="identity">Identity</option><option value="financial">Financial</option><option value="legal">Legal</option><option value="all">All data</option></select></label>
          <label className="block mt-3 text-sm"><span className="block text-xs font-medium mb-1">Reason</span><textarea value={holdForm.reason} onChange={e=>setHoldForm({...holdForm,reason:e.target.value})} rows={4} className="w-full px-3 py-2 rounded-xl border" placeholder="Why is the hold required?"/></label>
          <div className="flex gap-2 justify-end mt-4"><button type="button" onClick={()=>setShowHold(false)} className="px-3 py-2 rounded-xl border text-sm">Cancel</button><button type="button" onClick={()=>void addHold()} disabled={saving} className="px-3 py-2 rounded-xl bg-[var(--av-primary)] text-white text-sm">{saving?'Saving…':'Place hold'}</button></div>
        </div>
      </div>}
    </section>
  )
}

function NumberField({label,value,onChange}:{label:string;value:string;onChange:(value:string)=>void}) {
  return <label className="block"><span className="block text-xs font-medium text-[var(--av-text-muted)] mb-1">{label}</span><input type="number" min="0" value={value} onChange={e=>onChange(e.target.value)} className="w-full px-3 py-2 rounded-xl border border-[var(--av-border)] text-sm"/></label>
}
