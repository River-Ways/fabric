// Vendor Portal — admin side of external vendor/partner workspaces
// Vendors get controlled access to their POs, invoices, delivery and payment status.

import { formatDate } from '../lib/format'
import { useEffect, useRef, useState } from 'react'
import { supabase } from '../lib/supabase'
import { useAuth } from '../lib/AuthContext'
import { useBusiness } from '../lib/BusinessContext'
import { useToast } from '../components/Toast'
import { Truck, Loader2, Plus, UserCheck, Mail } from 'lucide-react'

const PORTAL_TYPES = ['vendor', 'partner', 'contractor'] as const
type PortalType = (typeof PORTAL_TYPES)[number]

type PortalAccount = {
  id: string
  name: string
  email: string
  portal_type: PortalType
  last_login_at: string | null
  is_active: boolean
}

type Contact = { id: string; name: string }

export default function VendorPortal() {
  const { staff } = useAuth()
  const { activeBusinessId } = useBusiness()
  const { showToast } = useToast()
  const bid = activeBusinessId ?? staff?.business_id ?? null
  const [accounts, setAccounts] = useState<PortalAccount[]>([])
  const [vendors, setVendors] = useState<Contact[]>([])
  const [loading, setLoading] = useState(true)
  const [loadError, setLoadError] = useState<string | null>(null)
  const requestId = useRef(0)
  const activeBusinessRef = useRef(bid ?? null)
  activeBusinessRef.current = bid ?? null
  const [showForm, setShowForm] = useState(false)
  const [form, setForm] = useState({ name: '', email: '', contact_id: '', portal_type: 'vendor' as PortalType })

  async function load() {
    const request = ++requestId.current
    const businessId = bid ?? null
    if (!businessId) {
      setAccounts([]); setVendors([])
      setLoadError('Choose a business workspace to manage vendor portal accounts.')
      setLoading(false)
      return
    }
    setLoading(true); setLoadError(null)
    setAccounts([]); setVendors([])
    try {
      const [a, v] = await Promise.all([
        supabase.from('portal_accounts').select('*').eq('business_id', businessId).order('created_at', { ascending: false }),
        supabase.from('contacts').select('id, name').eq('business_id', businessId).limit(200),
      ])
      if (a.error) throw a.error
      if (v.error) throw v.error
      if (request !== requestId.current || activeBusinessRef.current !== businessId) return
      setAccounts((a.data || []) as PortalAccount[])
      setVendors((v.data || []) as Contact[])
    } catch (error) {
      if (request !== requestId.current || activeBusinessRef.current !== businessId) return
      console.error('Failed to load vendor portal:', error)
      setAccounts([]); setVendors([])
      setLoadError('Vendor portal data could not be loaded. Please try again.')
    } finally {
      if (request === requestId.current && activeBusinessRef.current === businessId) setLoading(false)
    }
  }

  useEffect(() => {
    void load()
    return () => { requestId.current += 1 }
  }, [bid])

  async function invite() {
    const businessId = bid
    if (!businessId || activeBusinessRef.current !== businessId) return

    const name = form.name.trim()
    const email = form.email.trim().toLowerCase()
    const contactId = form.contact_id.trim()
    const portalType = form.portal_type

    if (!name || !email || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
      showToast('Enter a valid vendor name and email', 'error')
      return
    }
    if (!PORTAL_TYPES.includes(portalType)) {
      showToast('Invalid portal type', 'error')
      return
    }

    try {
      if (contactId) {
        const { data: contact, error: contactError } = await supabase
          .from('contacts')
          .select('id')
          .eq('id', contactId)
          .eq('business_id', businessId)
          .maybeSingle()
        if (contactError || !contact) {
          showToast('Selected contact is not available in this business', 'error')
          return
        }
      }

      // A workspace switch while the contact lookup was in flight must not
      // submit a portal account into the previously selected business.
      if (activeBusinessRef.current !== businessId) return

      const { error } = await supabase.from('portal_accounts').insert({
        business_id: businessId,
        portal_type: portalType,
        name,
        email,
        contact_id: contactId || null,
        scope: contactId ? { contact_id: contactId } : {},
      })
      if (error) throw error
      if (activeBusinessRef.current !== businessId) return

      showToast('Vendor portal account created', 'success')
      setForm({ name: '', email: '', contact_id: '', portal_type: 'vendor' })
      setShowForm(false)
      await load()
    } catch {
      showToast('Could not create account', 'error')
    }
  }

  if (loading) {
    return <div className="p-10 flex justify-center"><Loader2 className="animate-spin text-[var(--av-primary)]" /></div>
  }

  return (
    <div className="p-6 max-w-4xl mx-auto">
      <div className="flex items-center justify-between mb-6">
        <div>
          <h1 className="text-2xl font-bold text-[var(--av-text)] flex items-center gap-2">
            <Truck size={24} className="text-[var(--av-primary)]" /> Vendor Portal
          </h1>
          <p className="text-sm text-[var(--av-text-secondary)] mt-1">
            Give vendors and partners controlled access — their POs, invoices, delivery and payment status — without exposing internal data.
          </p>
        </div>
        <button
          onClick={() => setShowForm(value => !value)}
          className="flex items-center gap-2 px-4 py-2 bg-[var(--av-primary)] text-white rounded-lg text-sm font-medium"
        >
          <Plus size={16} /> {showForm ? 'Cancel' : 'Invite vendor'}
        </button>
      </div>

      {showForm && (
        <div className="rounded-xl bg-white p-4 shadow-[var(--av-elevation-1)] mb-5 space-y-3">
          <div className="grid grid-cols-2 gap-3">
            <input placeholder="Vendor / company name" value={form.name} onChange={e => setForm({ ...form, name: e.target.value })} className="rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm" />
            <input placeholder="Email" value={form.email} onChange={e => setForm({ ...form, email: e.target.value })} className="rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm" />
            <select value={form.contact_id} onChange={e => setForm({ ...form, contact_id: e.target.value })} className="rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm bg-white">
              <option value="">Link to contact (optional)</option>
              {vendors.map(v => <option key={v.id} value={v.id}>{v.name}</option>)}
            </select>
            <select value={form.portal_type} onChange={e => setForm({ ...form, portal_type: e.target.value as PortalType })} className="rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm bg-white">
              <option value="vendor">Vendor</option>
              <option value="partner">Partner</option>
              <option value="contractor">Contractor</option>
            </select>
          </div>
          <div className="flex justify-end">
            <button onClick={() => void invite()} disabled={!form.name || !form.email} className="flex items-center gap-2 px-4 py-2 bg-[var(--av-primary)] text-white rounded-lg text-sm font-medium disabled:opacity-50">
              <Mail size={16} /> Create & invite
            </button>
          </div>
        </div>
      )}

      {loadError ? (
        <div role="alert" className="rounded-xl border border-[var(--av-danger)]/30 bg-white p-6 text-center">
          <p className="text-sm text-[var(--av-danger)] mb-3">{loadError}</p>
          <button onClick={() => void load()} className="rounded-lg border border-black/10 px-4 py-2 text-sm font-medium">Try again</button>
        </div>
      ) : accounts.length === 0 ? (
        <div className="rounded-xl bg-white p-6 text-center text-sm text-[var(--av-text-tertiary)] shadow-[var(--av-elevation-1)]">
          No vendor portal accounts yet. Invite a vendor to give them scoped access to their POs and payment status.
        </div>
      ) : (
        <div className="rounded-xl bg-white shadow-[var(--av-elevation-1)] divide-y divide-[var(--av-border)]">
          {accounts.map(account => {
            const statusClass = account.is_active
              ? 'bg-[var(--av-success)]/15 text-[var(--av-success)]'
              : 'bg-[var(--av-surface-2)] text-[var(--av-text-tertiary)]'
            const statusLabel = account.is_active ? 'active' : 'inactive'

            return (
              <div key={account.id} className="px-4 py-3 flex items-center justify-between">
                <div>
                  <div className="font-medium text-[var(--av-text)]">{account.name}</div>
                  <div className="text-xs text-[var(--av-text-secondary)]">{account.email} · {account.portal_type}</div>
                </div>
                <div className="flex items-center gap-2">
                  {account.last_login_at ? (
                    <span className="text-xs text-[var(--av-text-tertiary)]">last in {formatDate(account.last_login_at)}</span>
                  ) : (
                    <span className="text-xs text-[var(--av-warning)] flex items-center gap-1"><UserCheck size={12} /> pending</span>
                  )}
                  <span className={`text-[10px] px-2 py-0.5 rounded-full ${statusClass}`}>{statusLabel}</span>
                </div>
              </div>
            )
          })}
        </div>
      )}
    </div>
  )
}
