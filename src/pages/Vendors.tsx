import { useState, useEffect } from 'react'
import { Plus, Search, Edit, Trash2, Mail, Phone, MapPin, Building2, CreditCard } from 'lucide-react'
import { useAuth } from '../lib/AuthContext'
import { supabase } from '../lib/supabase'
import Modal from '../components/Modal'
import EmptyState from '../components/EmptyState'
import { AvenizePageHeader } from '../components/AvenizePageHeader'
import { AvenizeState } from '../components/AvenizeState'

interface Vendor {
  id: string
  name: string
  email: string | null
  phone: string | null
  address: string | null
  payment_terms: string | null
  is_active: boolean
}

export default function Vendors() {
  const { staff } = useAuth()
  const [vendors, setVendors] = useState<Vendor[]>([])
  const [loading, setLoading] = useState(true)
  const [loadError, setLoadError] = useState<string | null>(null)
  const [actionError, setActionError] = useState<string | null>(null)
  const canManageVendors = ['owner', 'admin', 'manager'].includes(staff?.role || '')
  const [searchQuery, setSearchQuery] = useState('')
  const [showModal, setShowModal] = useState(false)
  const [editing, setEditing] = useState<Vendor | null>(null)

  const [form, setForm] = useState({
    name: '',
    email: '',
    phone: '',
    address: '',
    payment_terms: '',
    is_active: true,
  })

  useEffect(() => { fetchVendors() }, [staff])

  async function fetchVendors() {
    if (!staff?.business_id) {
      setLoadError('Choose a business workspace to view its vendors.')
      setLoading(false)
      return
    }
    setLoading(true)
    setLoadError(null)
    const { data, error } = await supabase
      .from('vendors')
      .select('*')
      .eq('business_id', staff.business_id)
      .order('name')
    if (error) {
      console.error('Error loading vendors:', error)
      setLoadError('Vendor records could not be loaded. Your existing records have not been changed.')
    } else {
      setVendors(data || [])
    }
    setLoading(false)
  }

  function openCreate() {
    if (!canManageVendors) return
    setActionError(null)
    setEditing(null)
    setForm({ name: '', email: '', phone: '', address: '', payment_terms: 'Net 30', is_active: true })
    setShowModal(true)
  }

  function openEdit(v: Vendor) {
    if (!canManageVendors) return
    setActionError(null)
    setEditing(v)
    setForm({
      name: v.name,
      email: v.email ?? '',
      phone: v.phone ?? '',
      address: v.address ?? '',
      payment_terms: v.payment_terms ?? '',
      is_active: v.is_active,
    })
    setShowModal(true)
  }

  async function handleSubmit(e: React.FormEvent) {
    e.preventDefault()
    if (!staff?.business_id || !canManageVendors) return
    setActionError(null)
    const payload = {
      business_id: staff.business_id,
      name: form.name,
      email: form.email || null,
      phone: form.phone || null,
      address: form.address || null,
      payment_terms: form.payment_terms || null,
      is_active: form.is_active,
    }
    try {
      if (editing) {
        const { error } = await supabase.from('vendors').update(payload).eq('id', editing.id)
        if (error) throw error
      } else {
        const { error } = await supabase.from('vendors').insert(payload)
        if (error) throw error
      }
      setShowModal(false)
      void fetchVendors()
    } catch (error) {
      console.error('Error saving vendor:', error)
      setActionError('The vendor could not be saved. Your existing supplier record has not been changed. Check your access and try again.')
    }
  }

  async function remove(v: Vendor) {
    if (!canManageVendors) return
    setActionError(null)
    if (!confirm(`Remove ${v.name}? Existing POs keep their vendor link.`)) return
    const { error } = await supabase.from('vendors').delete().eq('id', v.id)
    if (error) { setActionError('The vendor could not be removed. It may be referenced by a purchase order, or your role may not allow vendor changes.'); return }
    void fetchVendors()
  }

  const filtered = vendors.filter(v =>
    v.name.toLowerCase().includes(searchQuery.toLowerCase()) ||
    (v.email ?? '').toLowerCase().includes(searchQuery.toLowerCase())
  )

  if (loading) return <div className="p-6"><AvenizeState kind="loading" title="Loading vendors" description="Getting your supplier records ready." /></div>

  if (loadError && vendors.length === 0) {
    return <div className="p-6"><AvenizeState kind="error" title="Vendors are unavailable" description={loadError} action={{ label: 'Try again', onClick: () => void fetchVendors() }} /></div>
  }

  return (
    <div className="p-6">
      {loadError && <AvenizeState kind="partial" compact title="Vendor list may be out of date" description={loadError} action={{ label: 'Retry', onClick: () => void fetchVendors() }} />}
      <AvenizePageHeader title="Vendors" description="Suppliers you purchase goods from">
        {canManageVendors && <button
          onClick={openCreate}
          className="flex items-center gap-2 px-4 py-2 bg-[var(--av-primary)] text-[var(--av-on-primary)] rounded-xl font-medium hover:bg-[var(--av-primary-hover)] transition"
        >
          <Plus size={18} />
          New Vendor
        </button>}
      </AvenizePageHeader>
      {!canManageVendors && <p className="mb-4 rounded-xl border border-[var(--av-border)] bg-[var(--av-surface-2)] px-4 py-3 text-sm text-[var(--av-text-secondary)]">You can view supplier details. Vendor creation, edits and removal are limited to owners, admins and managers.</p>}
      {actionError && <div role="alert" className="mb-4 rounded-xl border border-[var(--av-danger)]/30 bg-[var(--av-danger-soft)] px-4 py-3 text-sm text-[var(--av-text)]">{actionError}</div>}

      {vendors.length === 0 ? (
        <EmptyState
          icon={Building2}
          title="No vendors yet"
          description={canManageVendors ? "Add a supplier so you can create purchase orders against them." : "No suppliers have been added to this workspace yet. Ask an owner, admin or manager to add the first vendor."}
          action={canManageVendors ? { label: 'New Vendor', onClick: openCreate } : undefined}
          gamified
          hint={canManageVendors ? "Every order you receive starts with a vendor. Add your first supplier and the rest of your procurement flow unlocks." : "Once a vendor is added, it will appear here and in the purchase-order workspace."}
          tip={canManageVendors ? "Add the vendor's name, contact, and payment terms — you can fill the rest later." : "Vendor records are managed by owners, admins and managers."}
        />
      ) : (
        <>
          <div className="bg-[var(--av-surface-elevated)] rounded-xl p-4 shadow-sm mb-6">
            <div className="flex-1 relative">
              <Search size={18} className="absolute left-3 top-1/2 -translate-y-1/2 text-[var(--av-text-muted)]" />
              <input
                type="text"
                placeholder="Search vendors..."
                value={searchQuery}
                onChange={(e) => setSearchQuery(e.target.value)}
                className="w-full pl-10 pr-4 py-2 bg-[var(--av-surface-2)] rounded-xl border-0 focus:ring-2 focus:ring-[var(--av-primary)] transition"
              />
            </div>
          </div>

          {filtered.length === 0 ? (
            <AvenizeState kind="no-results" title="No matching vendors" description="Try another name or email address, or clear your search." />
          ) : (
          <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-4">
            {filtered.map(v => (
              <div key={v.id} className="bg-[var(--av-surface-elevated)] rounded-xl shadow-sm p-5 hover:shadow-md transition">
                <div className="flex items-start justify-between mb-3">
                  <div className="w-10 h-10 rounded-lg bg-[var(--av-primary)]/10 flex items-center justify-center">
                    <Building2 size={20} className="text-[var(--av-primary)]" />
                  </div>
                  {canManageVendors && <div className="flex gap-1">
                    <button onClick={() => openEdit(v)} className="p-2 hover:bg-[var(--av-surface-2)] rounded-lg transition" title="Edit">
                      <Edit size={16} className="text-[var(--av-text-secondary)]" />
                    </button>
                    <button onClick={() => remove(v)} className="p-2 hover:bg-[var(--av-danger-soft)] rounded-lg transition" title="Remove">
                      <Trash2 size={16} className="text-[var(--av-danger)]" />
                    </button>
                  </div>}
                </div>
                <h3 className="font-semibold text-[var(--av-text)] mb-2">{v.name}</h3>
                <div className="space-y-1 text-sm text-[var(--av-text-secondary)]">
                  {v.email && <div className="flex items-center gap-2"><Mail size={14} /> {v.email}</div>}
                  {v.phone && <div className="flex items-center gap-2"><Phone size={14} /> {v.phone}</div>}
                  {v.address && <div className="flex items-center gap-2"><MapPin size={14} /> {v.address}</div>}
                  {v.payment_terms && <div className="flex items-center gap-2"><CreditCard size={14} /> {v.payment_terms}</div>}
                </div>
                <div className="mt-4 pt-4 border-t border-[var(--av-border)]">
                  <span className={`px-3 py-1 rounded-lg text-xs font-medium ${v.is_active ? 'bg-[var(--av-success)]/10 text-[var(--av-success)]' : 'bg-[var(--av-surface-2)] text-[var(--av-text-muted)]'}`}>
                    {v.is_active ? 'Active' : 'Inactive'}
                  </span>
                </div>
              </div>
            ))}
          </div>
          )}
        </>
      )}

      <Modal isOpen={showModal && canManageVendors} onClose={() => setShowModal(false)} title={editing ? 'Edit Vendor' : 'New Vendor'} size="md">
        <form onSubmit={handleSubmit} className="p-6 space-y-4">
          <div>
            <label className="block text-sm font-medium mb-1">Vendor Name *</label>
            <input type="text" required value={form.name} onChange={(e) => setForm({ ...form, name: e.target.value })}
              className="w-full px-4 py-2 rounded-xl border border-[var(--av-border)] focus:ring-2 focus:ring-[var(--av-primary)] transition" placeholder="e.g., ABC Supplies Ltd" />
          </div>
          <div className="grid grid-cols-2 gap-4">
            <div>
              <label className="block text-sm font-medium mb-1">Email</label>
              <input type="email" value={form.email} onChange={(e) => setForm({ ...form, email: e.target.value })}
                className="w-full px-4 py-2 rounded-xl border border-[var(--av-border)] focus:ring-2 focus:ring-[var(--av-primary)] transition" placeholder="vendor@email.com" />
            </div>
            <div>
              <label className="block text-sm font-medium mb-1">Phone</label>
              <input type="tel" value={form.phone} onChange={(e) => setForm({ ...form, phone: e.target.value })}
                className="w-full px-4 py-2 rounded-xl border border-[var(--av-border)] focus:ring-2 focus:ring-[var(--av-primary)] transition" placeholder="+234..." />
            </div>
          </div>
          <div>
            <label className="block text-sm font-medium mb-1">Address</label>
            <input type="text" value={form.address} onChange={(e) => setForm({ ...form, address: e.target.value })}
              className="w-full px-4 py-2 rounded-xl border border-[var(--av-border)] focus:ring-2 focus:ring-[var(--av-primary)] transition" placeholder="Street, City" />
          </div>
          <div>
            <label className="block text-sm font-medium mb-1">Payment Terms</label>
            <input type="text" value={form.payment_terms} onChange={(e) => setForm({ ...form, payment_terms: e.target.value })}
              className="w-full px-4 py-2 rounded-xl border border-[var(--av-border)] focus:ring-2 focus:ring-[var(--av-primary)] transition" placeholder="Net 30, COD, etc." />
          </div>
          <label className="flex items-center gap-2 text-sm font-medium">
            <input type="checkbox" checked={form.is_active} onChange={(e) => setForm({ ...form, is_active: e.target.checked })} className="rounded" />
            Active vendor
          </label>
          {actionError && <p role="alert" className="text-sm text-[var(--av-danger)]">{actionError}</p>}
          <div className="flex gap-3 pt-4">
            <button type="button" onClick={() => setShowModal(false)} className="flex-1 px-4 py-2 border border-[var(--av-border)] rounded-xl font-medium hover:bg-[var(--av-surface-2)] transition">Cancel</button>
            <button type="submit" className="flex-1 px-4 py-2 bg-[var(--av-primary)] text-white rounded-xl font-medium hover:bg-[var(--av-primary-hover)] transition">{editing ? 'Save Changes' : 'Create Vendor'}</button>
          </div>
        </form>
      </Modal>
    </div>
  )
}
