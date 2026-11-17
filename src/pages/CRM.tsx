import { formatDate, formatNumber, formatCurrency, formatCompactCurrency } from '../lib/format'
import { AvenizePageHeader } from '../components/AvenizePageHeader'
import { useEffect, useRef, useState } from 'react'
import { Plus, Search, Users, X, Sparkles } from 'lucide-react'
import { AvenizeIcon } from '../components/ui/avenize-icon'
import type { AvenizeCardKind } from '../components/ui/avenize-visual-cards'
import { supabase } from '../lib/supabase'
import { useAuth } from '../lib/AuthContext'
import { useBusiness } from '../lib/BusinessContext'
import { useToast } from '../components/Toast'
import { canCreate, canEdit, canDelete } from '../lib/permissions'
import FeatureSuggestions from '../components/FeatureSuggestions'
import { Avatar } from '../components/ImageComponents'
import CRMIntelligenceSurface from '../components/CRMIntelligenceSurface'
import CRMSalesOSPanel from '../components/CRMSalesOSPanel'
import AvenizeState from '../components/AvenizeState'

const isBusinessContextCurrent = (context: { current: { businessId: string | null; generation: number } }, id: string | null, generation: number) =>
  context.current.businessId === id && context.current.generation === generation

type Deal = {
  id: string
  business_id: string
  title: string
  contact_name: string
  contact_email?: string
  contact_phone?: string
  stage: 'hot' | 'active' | 'proposal' | 'negotiation' | 'won' | 'lost'
  value: number
  probability: number
  notes?: string
  created_at: string
  assignee_id?: string | null
  owner_id?: string | null
}

type Contact = {
  id: string
  business_id: string
  full_name: string
  email: string
  phone?: string
  company?: string
  created_at: string
}

type ViewMode = 'deals' | 'contacts' | 'pipeline'

const STAGES = [
  { key: 'hot', label: 'Hot', color: 'bg-[var(--av-danger-soft)]', textColor: 'text-[var(--av-on-primary)]', probability: 80 },
  { key: 'active', label: 'Active', color: 'bg-[var(--av-primary-soft)]', textColor: 'text-[var(--av-on-primary)]', probability: 50 },
  { key: 'proposal', label: 'Proposal', color: 'bg-[var(--av-primary)]', textColor: 'text-[var(--av-on-primary)]', probability: 60 },
  { key: 'negotiation', label: 'Negotiating', color: 'bg-[var(--av-warning-soft)]', textColor: 'text-[var(--av-on-primary)]', probability: 75 },
  { key: 'won', label: 'Won', color: 'bg-[var(--av-success-soft)]', textColor: 'text-[var(--av-on-primary)]', probability: 100 },
  { key: 'lost', label: 'Lost', color: 'bg-black', textColor: 'text-[var(--av-on-primary)]', probability: 0 },
]

export default function CRM() {
  const { staff } = useAuth()
  const { activeBusinessId, loading: businessLoading } = useBusiness()
  const { showToast } = useToast()

  // Role-aware permissions (UX only — RLS is the authority). A staff member
  // sees the pipeline but can't create/delete deals; a salesperson sees their
  // own deals emphasized. owner/admin/manager get the full CRM.
  const role = staff?.active_role ?? staff?.role ?? 'staff'
  const canCreateDeal = canCreate(role, 'deals')
  const canDeleteDeal = canDelete(role, 'deals')
  
  const canCreateContact = canCreate(role, 'clients')
  
  const isSalesIndividual = role === 'staff' || role === 'team_lead'
  const [mineOnly, setMineOnly] = useState(isSalesIndividual)

  const [viewMode, setViewMode] = useState<ViewMode>('deals')
  const [searchQuery, setSearchQuery] = useState('')
  const [deals, setDeals] = useState<Deal[]>([])
  const [contacts, setContacts] = useState<Contact[]>([])
  const [loading, setLoading] = useState(true)
  const [loadError, setLoadError] = useState<string | null>(null)
  const loadRequestId = useRef(0)
  const [editingDeal, setEditingDeal] = useState<Deal | null>(null)
  const [editingContact, setEditingContact] = useState<Contact | null>(null)
  const [showAddDeal, setShowAddDeal] = useState(false)
  const [showAddContact, setShowAddContact] = useState(false)
  const [newDealForm, setNewDealForm] = useState({ title: '', contact_name: '', contact_email: '', contact_phone: '', value: '', stage: 'active' as Deal['stage'], notes: '' })
  const [newContactForm, setNewContactForm] = useState({ full_name: '', email: '', phone: '', company: '' })

  const bid = activeBusinessId ?? staff?.business_id ?? null
  // Async CRM mutations must not publish results into a different workspace.
  const activeBusinessRef = useRef(bid)
  activeBusinessRef.current = bid
  const businessContextRef = useRef({ businessId: bid, generation: 0 })
  if (businessContextRef.current.businessId !== bid) {
    businessContextRef.current = { businessId: bid, generation: businessContextRef.current.generation + 1 }
  }

  useEffect(() => { setMineOnly(isSalesIndividual) }, [isSalesIndividual])

  // Deals are scoped to the active business, but `staff` is the ambient
  // identity. After a subsidiary switch those disagree, so resolve the staff
  // row for the ACTIVE business: the server drops a cross-business owner_id
  // (bridge_deal_owner), which would leave the deal unattributed and invisible
  // to the owner's own "My deals" filter.
  const [ownerStaffId, setOwnerStaffId] = useState<string | null>(staff?.id && staff.business_id === bid ? staff.id : null)
  useEffect(() => {
    let cancelled = false
    const contextGeneration = businessContextRef.current.generation
    // Clear the previous workspace owner immediately. Otherwise a fast create
    // after switching subsidiaries can submit the prior tenant's staff id.
    setOwnerStaffId(null)
    const resolve = async () => {
      if (!bid) { return }
      if (staff?.id && staff.business_id === bid) { setOwnerStaffId(staff.id); return }
      const { data } = await supabase
        .from('staff')
        .select('id')
        .eq('business_id', bid)
        .eq('user_id', staff?.user_id ?? '')
        .limit(1)
        .maybeSingle()
      if (!cancelled && isBusinessContextCurrent(businessContextRef,bid, contextGeneration)) setOwnerStaffId((data as { id?: string } | null)?.id ?? null)
    }
    void resolve()
    return () => { cancelled = true }
  }, [bid, staff?.id, staff?.user_id, staff?.business_id])

  useEffect(() => {
    // Never leave another workspace's records or edit form visible while the
    // new tenant's CRM is loading.
    setDeals([])
    setContacts([])
    setEditingDeal(null)
    setEditingContact(null)
    setShowAddDeal(false)
    setShowAddContact(false)
    setNewDealForm({ title: '', contact_name: '', contact_email: '', contact_phone: '', value: '', stage: 'active', notes: '' })
    setNewContactForm({ full_name: '', email: '', phone: '', company: '' })
    if (bid) {
      void loadData()
    } else if (!businessLoading) {
      // Invalidate in-flight reads when the active workspace is cleared.
      loadRequestId.current += 1
      setLoading(false)
      setLoadError('Choose a business workspace to use CRM.')
    }
  }, [bid, businessLoading])

  const loadData = async () => {
    const requestId = ++loadRequestId.current
    const contextGeneration = businessContextRef.current.generation
    const requestedBusinessId = bid
    if (!bid) {
      setLoading(false)
      setLoadError('Choose a business workspace to use CRM.')
      return
    }
    setLoading(true)
    setLoadError(null)
    try {
      const [dealsResult, contactsResult] = await Promise.all([
        supabase.from('deals').select('*').eq('business_id', requestedBusinessId).order('created_at', { ascending: false }),
        supabase.from('contacts').select('*').eq('business_id', requestedBusinessId).order('created_at', { ascending: false })
      ])
      // Supabase resolves query failures as { error } instead of throwing.
      // Treat either failed query as a failed load rather than showing an empty CRM.
      if (dealsResult.error) throw new Error(`Could not load deals: ${dealsResult.error.message}`)
      if (contactsResult.error) throw new Error(`Could not load contacts: ${contactsResult.error.message}`)
      // Ignore results from an earlier workspace if the user switched while the
      // request was in flight; never let old-tenant data replace the active view.
      if (requestId !== loadRequestId.current || !isBusinessContextCurrent(businessContextRef,requestedBusinessId, contextGeneration)) return
      setDeals(dealsResult.data ?? [])
      setContacts(contactsResult.data ?? [])
    } catch (error) {
      if (requestId !== loadRequestId.current || !isBusinessContextCurrent(businessContextRef,requestedBusinessId, contextGeneration)) return
      console.error('Error loading CRM data:', error)
      setLoadError('We could not load your CRM data. Please try again.')
      showToast('Failed to load data', 'error')
    } finally {
      if (requestId === loadRequestId.current && isBusinessContextCurrent(businessContextRef,requestedBusinessId, contextGeneration)) setLoading(false)
    }
  }

  const addDeal = async () => {
    const contextGeneration = businessContextRef.current.generation
    const mutationBusinessId = bid
    if (isSalesIndividual && !ownerStaffId) {
      showToast('Your CRM workspace is still being prepared. Please try again.', 'error')
      return
    }
    if (!mutationBusinessId) {
      showToast('Choose a business workspace before creating a deal.', 'error')
      return
    }
    const dealTitle = newDealForm.title.trim()
    const contactName = newDealForm.contact_name.trim()
    if (!dealTitle || !contactName) {
      showToast('Enter a deal title and contact name.', 'error')
      return
    }
    const dealValue = newDealForm.value.trim() === '' ? 0 : Number(newDealForm.value)
    if (!Number.isFinite(dealValue) || dealValue < 0) {
      showToast('Enter a valid non-negative deal value', 'error')
      return
    }
    const stageInfo = STAGES.find(s => s.key === newDealForm.stage)
    try {
      const { data, error } = await supabase.from('deals').insert({
        business_id: mutationBusinessId,
        title: dealTitle,
        contact_name: contactName,
        contact_email: newDealForm.contact_email.trim() || null,
        contact_phone: newDealForm.contact_phone.trim() || null,
        stage: newDealForm.stage,
        value: dealValue,
        probability: stageInfo?.probability ?? 50,
        notes: newDealForm.notes || null,
        // Record ownership so the deal is attributed to whoever created it.
        // Without this the default "My deals" view for sales roles was empty.
        owner_id: ownerStaffId,
      }).select().single()
      if (error) throw error
      if (!isBusinessContextCurrent(businessContextRef,mutationBusinessId, contextGeneration)) return
      setDeals(prev => [data, ...prev])
      setNewDealForm({ title: '', contact_name: '', contact_email: '', contact_phone: '', value: '', stage: 'active', notes: '' })
      setShowAddDeal(false)
      showToast('Deal created!', 'success')
    } catch (error) {
      if (!isBusinessContextCurrent(businessContextRef,mutationBusinessId, contextGeneration)) return
      console.error('Error creating deal:', error)
      showToast('Failed to create deal', 'error')
    }
  }

  const updateDeal = async (deal: Deal) => {
    const contextGeneration = businessContextRef.current.generation
    const mutationBusinessId = bid
    if (!mutationBusinessId) {
      showToast('Choose a business workspace before updating a deal.', 'error')
      return
    }
    if (!deal.title.trim() || !deal.contact_name.trim()) {
      showToast('Enter a deal title and contact name.', 'error')
      return
    }
    if (!Number.isFinite(deal.value) || deal.value < 0) {
      showToast('Enter a valid non-negative deal value', 'error')
      return
    }
    try {
      const { data, error } = await supabase.from('deals').update({
        title: deal.title.trim(),
        contact_name: deal.contact_name.trim(),
        contact_email: deal.contact_email?.trim() || null,
        contact_phone: deal.contact_phone?.trim() || null,
        stage: deal.stage,
        probability: STAGES.find(s => s.key === deal.stage)?.probability ?? deal.probability ?? 50,
        value: deal.value,
        notes: deal.notes,
      }).eq('id', deal.id).eq('business_id', mutationBusinessId).select('id').maybeSingle()
      if (error) throw error
      if (!data) throw new Error('Deal was not updated in the active business. Check your access and try again.')
      if (!isBusinessContextCurrent(businessContextRef,mutationBusinessId, contextGeneration)) return
      setDeals(prev => prev.map(d => d.id === deal.id ? deal : d))
      setEditingDeal(null)
      showToast('Deal updated!', 'success')
    } catch (error) {
      if (!isBusinessContextCurrent(businessContextRef,mutationBusinessId, contextGeneration)) return
      console.error('Error updating deal:', error)
      showToast('Failed to update deal', 'error')
    }
  }

  const deleteDeal = async (id: string) => {
    const contextGeneration = businessContextRef.current.generation
    const mutationBusinessId = bid
    if (!confirm('Delete this deal?')) return
    try {
      const { data, error } = await supabase.from('deals').delete().eq('id', id).eq('business_id', mutationBusinessId).select('id').maybeSingle()
      if (error) throw error
      if (!data) throw new Error('Deal was not deleted in the active business. Check your access and try again.')
      if (!isBusinessContextCurrent(businessContextRef,mutationBusinessId, contextGeneration)) return
      setDeals(prev => prev.filter(d => d.id !== id))
      setEditingDeal(null)
      showToast('Deal deleted', 'info')
    } catch (error) {
      if (!isBusinessContextCurrent(businessContextRef,mutationBusinessId, contextGeneration)) return
      console.error('Error deleting deal:', error)
      showToast('Failed to delete deal', 'error')
    }
  }

  const addContact = async () => {
    const contextGeneration = businessContextRef.current.generation
    const mutationBusinessId = bid
    if (!newContactForm.full_name.trim() || !newContactForm.email.trim() || !mutationBusinessId) {
      showToast('Please fill required fields', 'error')
      return
    }
    try {
      const values = {
        full_name: newContactForm.full_name.trim(),
        email: newContactForm.email.trim(),
        phone: newContactForm.phone.trim() || null,
        company: newContactForm.company.trim() || null,
      }
      if (editingContact) {
        const { data, error } = await supabase.from('contacts').update(values)
          .eq('id', editingContact.id).eq('business_id', mutationBusinessId).select().maybeSingle()
        if (error) throw error
        if (!data) throw new Error('Contact was not updated in the active business. Check your access and try again.')
        if (!isBusinessContextCurrent(businessContextRef,mutationBusinessId, contextGeneration)) return
        setContacts(prev => prev.map(contact => contact.id === editingContact.id ? data : contact))
        showToast('Contact updated', 'success')
      } else {
        const { data, error } = await supabase.from('contacts').insert({ business_id: mutationBusinessId, ...values }).select().single()
        if (error) throw error
        if (!isBusinessContextCurrent(businessContextRef,mutationBusinessId, contextGeneration)) return
        setContacts(prev => [data, ...prev])
        showToast('Contact created!', 'success')
      }
      setNewContactForm({ full_name: '', email: '', phone: '', company: '' })
      setEditingContact(null)
      setShowAddContact(false)
    } catch (error) {
      console.error('Error saving contact:', error)
      if (isBusinessContextCurrent(businessContextRef,mutationBusinessId, contextGeneration)) showToast(editingContact ? 'Failed to update contact' : 'Failed to create contact', 'error')
    }
  }

  const deleteContact = async (contact: Contact) => {
    const contextGeneration = businessContextRef.current.generation
    const mutationBusinessId = bid
    if (!mutationBusinessId || !confirm(`Delete ${contact.full_name}? This cannot be undone.`)) return
    try {
      const { data, error } = await supabase.from('contacts').delete()
        .eq('id', contact.id).eq('business_id', mutationBusinessId).select('id').maybeSingle()
      if (error) throw error
      if (!data) throw new Error('Contact was not deleted in the active business. Check your access and try again.')
      if (!isBusinessContextCurrent(businessContextRef,mutationBusinessId, contextGeneration)) return
      setContacts(prev => prev.filter(item => item.id !== contact.id))
      showToast('Contact deleted', 'success')
    } catch (error) {
      console.error('Error deleting contact:', error)
      if (isBusinessContextCurrent(businessContextRef,mutationBusinessId, contextGeneration)) showToast('Failed to delete contact', 'error')
    }
  }

  const filteredDeals = deals.filter(d =>
    (d.title?.toLowerCase().includes(searchQuery.toLowerCase()) || d.contact_name?.toLowerCase().includes(searchQuery.toLowerCase())) &&
    // deals has no assignee_id column, so only owner_id can ever match. A
    // brand-new deal previously matched neither and disappeared from the
    // salesperson's own default view; new deals now record owner_id.
    (!mineOnly || d.owner_id === ownerStaffId)
  )

  const filteredContacts = contacts.filter(c =>
    c.full_name?.toLowerCase().includes(searchQuery.toLowerCase()) ||
    c.email?.toLowerCase().includes(searchQuery.toLowerCase()) ||
    c.company?.toLowerCase().includes(searchQuery.toLowerCase())
  )

  const dealsByStage = STAGES.reduce((acc, stage) => {
    acc[stage.key] = filteredDeals.filter(d => d.stage === stage.key)
    return acc
  }, {} as Record<string, Deal[]>)

  const stats = {
    totalDeals: deals.length,
    totalValue: deals.reduce((sum, d) => sum + (d.value || 0), 0),
    hotDeals: deals.filter(d => d.stage === 'hot').length,
    wonDeals: deals.filter(d => d.stage === 'won').length,
    conversionRate: deals.filter(d => d.stage !== 'lost').length > 0 ? Math.round((deals.filter(d => d.stage === 'won').length / deals.filter(d => d.stage !== 'lost').length) * 100) : 0
  }

  if (loading) return <AvenizeState kind="loading" title="Preparing your CRM" description="Bringing your pipeline and contacts into one clear view." />
  if (loadError) return <AvenizeState kind="error" title="Your CRM is unavailable" description={loadError} action={{ label: 'Try again', onClick: loadData }} />

  return (
    <div className="max-w-7xl mx-auto" data-avenize-surface="crm" data-avenize-perspective="see-understand-decide-act-learn-improve">
      <AvenizePageHeader title="CRM" description={`${deals.length} deals · ${contacts.length} contacts`}>
        <div className="flex flex-wrap gap-2">
          {canCreateDeal && <button onClick={() => setShowAddDeal(true)} className="flex items-center gap-2 px-4 py-2.5 rounded-xl bg-[var(--av-text)] text-[var(--av-on-primary)] text-sm font-medium"><Plus size={18} /> Add Deal</button>}
          {canCreateContact && <button onClick={() => setShowAddContact(true)} className="flex items-center gap-2 px-4 py-2.5 rounded-xl border border-black/10 text-sm font-medium hover:bg-[var(--av-surface-2)]"><Users size={18} /> Add Contact</button>}
        </div>
      </AvenizePageHeader>

      <div className="grid grid-cols-2 md:grid-cols-5 gap-4 mb-6">
        {[
          ['Total Deals', stats.totalDeals, 'signal', 'briefcase'],
          ['Pipeline Value', formatCompactCurrency(stats.totalValue), 'signal', 'trending-up'],
          ['Hot Deals', stats.hotDeals, 'action', 'fire'],
          ['Won', stats.wonDeals, 'signal', 'check'],
          ['Conversion', stats.conversionRate + '%', 'signal', 'chart'],
        ].map(([label, value, kind, icon]) => (
          <div key={label} data-avenize-object="card" data-avenize-card-kind={kind} className={`av-card-base av-visual-card av-visual-card--${kind as AvenizeCardKind} p-5`}>
            <div className="flex items-center justify-between gap-3">
              <div>
                <div className="text-2xl font-bold mb-1 text-[var(--av-text)]">{value}</div>
                <div className="text-xs text-[var(--av-text-secondary)]">{label}</div>
              </div>
              <AvenizeIcon name={icon as any} size="md" aria-hidden="true" />
            </div>
          </div>
        ))}
      </div>

      <CRMIntelligenceSurface />
      <CRMSalesOSPanel />

      <div className="flex gap-1 mb-6 bg-[var(--av-surface-2)] p-1 rounded-xl w-fit">
        {[{ key: 'deals', label: 'Deals' }, { key: 'contacts', label: 'Contacts' }, { key: 'pipeline', label: 'Pipeline' }].map(tab => (
          <button key={tab.key} onClick={() => setViewMode(tab.key as ViewMode)} className={`px-4 py-2 rounded-lg text-sm font-medium transition ${viewMode === tab.key ? 'bg-[var(--av-surface-elevated)] shadow-sm text-[var(--av-text)]' : 'text-[var(--av-text)] hover:text-[var(--av-text)]/70'}`}>{tab.label}</button>
        ))}
      </div>

      <div className="relative mb-6">
        <Search className="absolute left-4 top-1/2 -translate-y-1/2 text-[var(--av-text)]" size={18} />
        <input value={searchQuery} onChange={e => setSearchQuery(e.target.value)} placeholder={`Search ${viewMode}...`} className="w-full pl-11 pr-4 py-3 rounded-xl border border-black/10 bg-[var(--av-surface-elevated)] text-sm" />
        {isSalesIndividual && viewMode === 'deals' && <button onClick={() => setMineOnly(m => !m)} className="absolute right-3 top-1/2 -translate-y-1/2 text-xs font-medium px-3 py-1.5 rounded-lg transition" style={mineOnly ? { background: 'var(--av-primary)', color: 'white' } : { background: 'var(--av-surface-2)', color: 'var(--av-text-secondary)' }}>{mineOnly ? 'My deals' : 'All deals'}</button>}
      </div>

      {viewMode === 'deals' && <div className="space-y-3">
        {filteredDeals.length === 0 ? (
          <AvenizeState
            kind={searchQuery || mineOnly ? 'no-results' : 'first-use'}
            title={searchQuery || mineOnly ? 'No matching deals' : 'No deals yet'}
            description={searchQuery || mineOnly ? 'Try a different search or view all deals.' : 'Create your first deal to start tracking opportunities.'}
            action={!searchQuery && !mineOnly && canCreateDeal ? { label: 'Add deal', onClick: () => setShowAddDeal(true) } : undefined}
          />
        ) : filteredDeals.map(deal => {
          const stage = STAGES.find(s => s.key === deal.stage)
          return (
            <div key={deal.id} data-avenize-object="card" data-avenize-card-kind="workspace" className="av-card-base av-visual-card av-visual-card--workspace p-5 transition-all hover:-translate-y-0.5 cursor-pointer" onClick={() => setEditingDeal(deal)}>
              <div className="flex items-start justify-between gap-4">
                <div className="flex items-center gap-4 flex-1 min-w-0">
                  <Avatar name={deal.contact_name} size={44} style="adventurer" />
                  <div className="flex-1 min-w-0">
                    <div className="flex items-center gap-2 mb-1">
                      <h3 className="font-semibold truncate" style={{ color: 'var(--av-text)' }}>{deal.title}</h3>
                      <span className={`px-2 py-0.5 rounded text-xs font-medium ${stage?.color} ${stage?.textColor}`}>{stage?.label}</span>
                    </div>
                    <p className="text-sm" style={{ color: 'var(--av-text-secondary)' }}>{deal.contact_name}</p>
                    {deal.notes && <p className="text-sm mt-1 line-clamp-1" style={{ color: 'var(--av-text-muted)' }}>{deal.notes}</p>}
                  </div>
                </div>
                <div className="text-right shrink-0">
                  <div className="font-bold text-lg" style={{ color: 'var(--av-text)' }}>{formatCurrency(deal.value || 0)}</div>
                  <div className="text-xs text-[var(--av-text)]">{deal.probability ?? 50}% likely</div>
                </div>
              </div>
            </div>
          )
        })}
      </div>}

      {viewMode === 'contacts' && <div className="av-visual-card av-visual-card--workspace rounded-2xl overflow-hidden">{filteredContacts.length === 0 ? <div className="p-12 text-center"><div className="w-16 h-16 rounded-2xl mx-auto mb-4 flex items-center justify-center" style={{ backgroundColor: 'var(--av-primary-soft)' }}><Users size={28} style={{ color: 'var(--av-primary)' }} /></div><div className="inline-flex items-center gap-1.5 px-3 py-1 rounded-full text-xs font-medium mb-3" style={{ backgroundColor: 'var(--av-success-soft)', color: 'var(--av-success)' }}><Sparkles size={12} /> Your first contact</div><h3 className="font-semibold mb-2" style={{ color: 'var(--av-text)' }}>No contacts yet</h3><p className="text-sm mb-1" style={{ color: 'var(--av-text-secondary)' }}>Add your first contact to get started</p><p className="text-sm mb-4 max-w-sm mx-auto" style={{ color: 'var(--av-text-muted)' }}>Contacts are the people behind every deal, invoice, and conversation.</p><button onClick={() => setShowAddContact(true)} className="inline-flex items-center gap-2 px-4 py-2 rounded-xl text-[var(--av-on-primary)] text-sm font-medium" style={{ backgroundColor: 'var(--av-primary)' }}><Plus size={16} /> Add Contact</button></div> : <table className="w-full"><thead><tr className="border-b" style={{ borderColor: 'var(--av-border)' }}><th className="text-left px-6 py-4 text-sm font-medium" style={{ color: 'var(--av-text-secondary)' }}>Contact</th><th className="text-left px-6 py-4 text-sm font-medium" style={{ color: 'var(--av-text-secondary)' }}>Company</th><th className="text-left px-6 py-4 text-sm font-medium" style={{ color: 'var(--av-text-secondary)' }}>Phone</th><th className="text-right px-6 py-4 text-sm font-medium" style={{ color: 'var(--av-text-secondary)' }}>Added</th><th className="text-right px-6 py-4 text-sm font-medium" style={{ color: 'var(--av-text-secondary)' }}>Actions</th></tr></thead><tbody>{filteredContacts.map(contact => <tr key={contact.id} className="border-b transition-colors hover:bg-[var(--av-surface)]" style={{ borderColor: 'var(--av-border)' }}><td className="px-6 py-4"><div className="flex items-center gap-3"><Avatar name={contact.full_name} size={40} style="adventurer" /><div><div className="font-medium text-sm" style={{ color: 'var(--av-text)' }}>{contact.full_name}</div><div className="text-xs" style={{ color: 'var(--av-text-secondary)' }}>{contact.email}</div></div></div></td><td className="px-6 py-4 text-sm" style={{ color: 'var(--av-text-secondary)' }}>{contact.company || '-'}</td><td className="px-6 py-4 text-sm" style={{ color: 'var(--av-text-secondary)' }}>{contact.phone || '-'}</td><td className="px-6 py-4 text-right text-sm" style={{ color: 'var(--av-text-muted)' }}>{formatDate(contact.created_at)}</td><td className="px-6 py-4 text-right whitespace-nowrap"><button disabled={!canEdit(role, 'clients')} onClick={() => { setEditingContact(contact); setNewContactForm({ full_name: contact.full_name, email: contact.email, phone: contact.phone || '', company: contact.company || '' }); setShowAddContact(true) }} className="text-sm px-2 py-1 rounded-lg disabled:opacity-40">Edit</button><button disabled={!canDelete(role, 'clients')} onClick={() => void deleteContact(contact)} className="text-sm px-2 py-1 rounded-lg text-red-600 disabled:opacity-40">Delete</button></td></tr>)}</tbody></table>}</div>}

      {viewMode === 'pipeline' && <div className="flex gap-4 overflow-x-auto pb-4">{STAGES.filter(s => s.key !== 'lost').map(stage => <div key={stage.key} className="min-w-[280px] flex-1"><div className={`px-4 py-3 rounded-xl ${stage.color} ${stage.textColor} font-semibold text-sm mb-4 flex items-center justify-between`}><span>{stage.label}</span><span className="opacity-80">{formatCurrency((dealsByStage[stage.key] || []).reduce((sum, d) => sum + (d.value || 0), 0))}</span></div><div className="space-y-3">{(dealsByStage[stage.key] || []).map(deal => <div key={deal.id} data-avenize-object="card" data-avenize-card-kind="workspace" className="av-card-base av-visual-card av-visual-card--workspace p-4 cursor-pointer transition-all hover:-translate-y-0.5" onClick={() => setEditingDeal(deal)}><Avatar name={deal.contact_name} size={32} style="bottts" className="mb-2" /><div className="font-medium text-sm mb-1" style={{ color: 'var(--av-text)' }}>{deal.title}</div><div className="text-xs mb-2" style={{ color: 'var(--av-text-secondary)' }}>{deal.contact_name}</div><div className="text-sm font-bold" style={{ color: 'var(--av-text)' }}>{formatCurrency(deal.value || 0)}</div></div>)}{(dealsByStage[stage.key] || []).length === 0 && <div className="text-center py-8 text-sm rounded-xl border-2 border-dashed" style={{ borderColor: 'var(--av-border)', color: 'var(--av-text-muted)' }}>No deals</div>}</div></div>)}</div>}

      {showAddDeal && <div className="fixed inset-0 bg-[var(--av-surface-1)]0 z-50 flex items-center justify-center p-4" onClick={() => setShowAddDeal(false)}><div className="bg-[var(--av-surface-elevated)] rounded-2xl w-full max-w-lg max-h-[90vh] overflow-y-auto" onClick={e => e.stopPropagation()}><div className="p-4 border-b border-black/10 flex items-center justify-between"><h3 className="font-bold text-lg">Add New Deal</h3><button onClick={() => setShowAddDeal(false)} className="p-2 hover:bg-[var(--av-surface-2)] rounded-lg"><X size={20} /></button></div><div className="p-4 space-y-4"><div><label className="block text-sm font-medium mb-1">Deal Title *</label><input value={newDealForm.title} onChange={e => setNewDealForm(prev => ({ ...prev, title: e.target.value }))} placeholder="e.g. Enterprise License" className="w-full px-4 py-2.5 rounded-xl border border-black/10" /></div><div className="grid grid-cols-2 gap-3"><div><label className="block text-sm font-medium mb-1">Contact Name *</label><input value={newDealForm.contact_name} onChange={e => setNewDealForm(prev => ({ ...prev, contact_name: e.target.value }))} placeholder="John Doe" className="w-full px-4 py-2.5 rounded-xl border border-black/10" /></div><div><label className="block text-sm font-medium mb-1">Email</label><input value={newDealForm.contact_email} onChange={e => setNewDealForm(prev => ({ ...prev, contact_email: e.target.value }))} placeholder="john@example.com" className="w-full px-4 py-2.5 rounded-xl border border-black/10" /></div></div><div className="grid grid-cols-2 gap-3"><div><label className="block text-sm font-medium mb-1">Phone</label><input value={newDealForm.contact_phone} onChange={e => setNewDealForm(prev => ({ ...prev, contact_phone: e.target.value }))} placeholder="08012345678" className="w-full px-4 py-2.5 rounded-xl border border-black/10" /></div><div><label className="block text-sm font-medium mb-1">Value (₦)</label><input type="number" value={newDealForm.value} onChange={e => setNewDealForm(prev => ({ ...prev, value: e.target.value }))} placeholder="100000" className="w-full px-4 py-2.5 rounded-xl border border-black/10" /></div></div><div><label className="block text-sm font-medium mb-1">Stage</label><select value={newDealForm.stage} onChange={e => setNewDealForm(prev => ({ ...prev, stage: e.target.value as Deal['stage'] }))} className="w-full px-4 py-2.5 rounded-xl border border-black/10">{STAGES.map(s => <option key={s.key} value={s.key}>{s.label}</option>)}</select></div><div><label className="block text-sm font-medium mb-1">Notes</label><textarea value={newDealForm.notes} onChange={e => setNewDealForm(prev => ({ ...prev, notes: e.target.value }))} rows={3} placeholder="Add any notes..." className="w-full px-4 py-2.5 rounded-xl border border-black/10" /></div></div><div className="p-4 border-t border-black/10 flex gap-3"><button onClick={() => setShowAddDeal(false)} className="flex-1 px-4 py-3 rounded-xl border border-black/10 font-medium">Cancel</button><button onClick={addDeal} className="av-direct-manipulation flex-1 px-4 py-3 rounded-xl bg-[var(--av-text)] text-[var(--av-on-primary)] font-medium">Create Deal</button></div></div></div>}

      {showAddContact && <div className="fixed inset-0 bg-[var(--av-surface-1)]0 z-50 flex items-center justify-center p-4" onClick={() => setShowAddContact(false)}><div className="bg-[var(--av-surface-elevated)] rounded-2xl w-full max-w-lg" onClick={e => e.stopPropagation()}><div className="p-4 border-b border-black/10 flex items-center justify-between"><h3 className="font-bold text-lg">{editingContact ? 'Edit Contact' : 'Add New Contact'}</h3><button onClick={() => { setShowAddContact(false); setEditingContact(null) }} className="p-2 hover:bg-[var(--av-surface-2)] rounded-lg"><X size={20} /></button></div><div className="p-4 space-y-4"><div><label className="block text-sm font-medium mb-1">Full Name *</label><input value={newContactForm.full_name} onChange={e => setNewContactForm(prev => ({ ...prev, full_name: e.target.value }))} placeholder="John Doe" className="w-full px-4 py-2.5 rounded-xl border border-black/10" /></div><div><label className="block text-sm font-medium mb-1">Email *</label><input type="email" value={newContactForm.email} onChange={e => setNewContactForm(prev => ({ ...prev, email: e.target.value }))} placeholder="john@example.com" className="w-full px-4 py-2.5 rounded-xl border border-black/10" /></div><div><label className="block text-sm font-medium mb-1">Phone</label><input value={newContactForm.phone} onChange={e => setNewContactForm(prev => ({ ...prev, phone: e.target.value }))} placeholder="08012345678" className="w-full px-4 py-2.5 rounded-xl border border-black/10" /></div><div><label className="block text-sm font-medium mb-1">Company</label><input value={newContactForm.company} onChange={e => setNewContactForm(prev => ({ ...prev, company: e.target.value }))} placeholder="Company Name" className="w-full px-4 py-2.5 rounded-xl border border-black/10" /></div></div><div className="p-4 border-t border-black/10 flex gap-3"><button onClick={() => { setShowAddContact(false); setEditingContact(null) }} className="flex-1 px-4 py-3 rounded-xl border border-black/10 font-medium">Cancel</button><button onClick={addContact} className="av-direct-manipulation flex-1 px-4 py-3 rounded-xl bg-[var(--av-text)] text-[var(--av-on-primary)] font-medium">{editingContact ? 'Save Contact' : 'Create Contact'}</button></div></div></div>}

      {editingDeal && <div className="fixed inset-0 bg-[var(--av-surface-1)]0 z-50 flex items-center justify-center p-4" onClick={() => setEditingDeal(null)}><div className="bg-[var(--av-surface-elevated)] rounded-2xl w-full max-w-lg max-h-[90vh] overflow-y-auto" onClick={e => e.stopPropagation()}><div className="p-4 border-b border-black/10 flex items-center justify-between"><h3 className="font-bold text-lg">Edit Deal</h3><button onClick={() => setEditingDeal(null)} className="p-2 hover:bg-[var(--av-surface-2)] rounded-lg"><X size={20} /></button></div><div className="p-4 space-y-4"><div><label className="block text-sm font-medium mb-1">Deal Title</label><input value={editingDeal.title} onChange={e => setEditingDeal(prev => prev ? { ...prev, title: e.target.value } : null)} className="w-full px-4 py-2.5 rounded-xl border border-black/10" /></div><div className="grid grid-cols-2 gap-3"><div><label className="block text-sm font-medium mb-1">Contact Name</label><input value={editingDeal.contact_name} onChange={e => setEditingDeal(prev => prev ? { ...prev, contact_name: e.target.value } : null)} className="w-full px-4 py-2.5 rounded-xl border border-black/10" /></div><div><label className="block text-sm font-medium mb-1">Value (₦)</label><input type="number" value={editingDeal.value} onChange={e => setEditingDeal(prev => prev ? { ...prev, value: e.target.value === '' ? 0 : Number(e.target.value) } : null)} className="w-full px-4 py-2.5 rounded-xl border border-black/10" /></div></div><div><label className="block text-sm font-medium mb-1">Stage</label><select value={editingDeal.stage} onChange={e => setEditingDeal(prev => prev ? { ...prev, stage: e.target.value as Deal['stage'], probability: STAGES.find(s => s.key === e.target.value)?.probability ?? 50 } : null)} className="w-full px-4 py-2.5 rounded-xl border border-black/10">{STAGES.map(s => <option key={s.key} value={s.key}>{s.label}</option>)}</select></div><div><label className="block text-sm font-medium mb-1">Notes</label><textarea value={editingDeal.notes || ''} onChange={e => setEditingDeal(prev => prev ? { ...prev, notes: e.target.value } : null)} rows={3} className="w-full px-4 py-2.5 rounded-xl border border-black/10" /></div></div><div className="p-4 border-t border-black/10 flex gap-3">{canDeleteDeal && <button onClick={() => deleteDeal(editingDeal.id)} className="px-4 py-3 rounded-xl border border-red-500 text-[var(--av-danger)] font-medium">Delete</button>}<button onClick={() => updateDeal(editingDeal)} className="flex-1 px-4 py-3 rounded-xl bg-[var(--av-text)] text-[var(--av-on-primary)] font-medium">Save Changes</button></div></div></div>}

      <FeatureSuggestions suggestions={[{ label: 'Tasks', path: '/app/tasks', description: 'Create tasks from deals' }, { label: 'Finance', path: '/app/finance', description: 'Create invoices' }, { label: 'Reports', path: '/app/reports', description: 'Sales analytics' }]} />
    </div>
  )
}
