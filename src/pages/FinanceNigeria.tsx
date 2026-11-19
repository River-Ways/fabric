import { formatCurrency as formatCurrencyLocale, formatDate } from '../lib/format'
// ============================================
// FINANCE PAGE - NIGERIAN CONSTRUCTION/REAL ESTATE
// Naira (₦), VAT, WHT, Multi-bank, Nigerian payment methods
// ============================================

import { useState, useEffect, useCallback, useLayoutEffect, useRef } from 'react'
import { useAuth } from '../lib/AuthContext'
import { supabase } from '../lib/supabase'
import { AvenizeActionFooter, AvenizeOverlay } from '../components/ui'
import { useToast } from '../components/Toast'
import { generateInvoicePDF } from '../lib/PDFGenerator'
import FeatureSuggestions from '../components/FeatureSuggestions'
import {
  Plus, Search, Receipt, FileText, CheckCircle2, Download,
  CreditCard, Building2, Smartphone, Banknote, X
} from 'lucide-react'

type InvoiceStatus = 'draft' | 'sent' | 'partially_paid' | 'paid' | 'overdue' | 'cancelled'
type PaymentMethod = 'bank_transfer' | 'cash' | 'mobile_money' | 'pos' | 'cheque'
type PaymentBank = 'access' | 'gtbank' | 'uba' | 'first_bank' | 'other'

type InvoiceContact = { id: string; name: string; email: string | null }

export interface Invoice {
  id: string
  contact_id?: string | null
  invoice_number: string
  client_name: string
  client_email?: string
  client_address?: string
  job_reference?: string
  items: InvoiceItem[]
  subtotal: number // Naira
  vat_rate: number // 7.5%
  vat_amount: number
  wht_rate: number // 5% or 10%
  wht_amount: number
  total: number
  amount_paid: number
  balance: number
  status: InvoiceStatus
  issue_date: string
  due_date: string
  notes?: string
  is_proforma: boolean
  created_at: string
  staff_id: string
  business_id: string
}

export interface InvoiceItem {
  description: string
  quantity: number
  unit_price: number
  total: number
}

interface Payment {
  id: string
  invoice_id?: string
  invoice_number?: string
  amount: number
  method: PaymentMethod
  bank?: PaymentBank
  reference?: string
  date: string
  notes?: string
  created_at: string
  staff_id: string
  business_id: string
}

const STATUS_LABELS: Record<InvoiceStatus, { label: string; color: string }> = {
  draft: { label: 'Draft', color: 'blue' },
  sent: { label: 'Sent', color: 'blue' },
  partially_paid: { label: 'Partially Paid', color: 'yellow' },
  paid: { label: 'Paid', color: 'green' },
  overdue: { label: 'Overdue', color: 'red' },
  cancelled: { label: 'Cancelled', color: 'blue' },
}

const METHOD_LABELS: Record<PaymentMethod, { label: string; icon: React.ReactNode }> = {
  bank_transfer: { label: 'Bank Transfer', icon: <Building2 size={14} /> },
  cash: { label: 'Cash', icon: <Banknote size={14} /> },
  mobile_money: { label: 'Mobile Money', icon: <Smartphone size={14} /> },
  pos: { label: 'POS', icon: <CreditCard size={14} /> },
  cheque: { label: 'Cheque', icon: <FileText size={14} /> },
}

const VAT_RATE = 0.075 // 7.5%
const WHT_RATE_RESIDENT = 0.05 // 5% for resident companies
 // 10% for non-resident

const formatCurrency = (amount: number) => formatCurrencyLocale(amount,'NGN')

export default function FinanceNigeria() {
  const { staff } = useAuth()
  const { showToast } = useToast()
  
  const [invoices, setInvoices] = useState<Invoice[]>([])
  const [payments, setPayments] = useState<Payment[]>([])
  const [invoiceContacts, setInvoiceContacts] = useState<InvoiceContact[]>([])
  const [loading, setLoading] = useState(true)
  const [loadedBusinessId, setLoadedBusinessId] = useState<string | null>(null)
  const businessId = staff?.business_id
  const businessIdRef = useRef(businessId)
  const loadGenerationRef = useRef(0)
  useLayoutEffect(() => {
    businessIdRef.current = businessId
    loadGenerationRef.current += 1
    // Clear the previous tenant before the browser paints the new tenant view.
    setInvoices([])
    setPayments([])
    setInvoiceContacts([])
    setLoadedBusinessId(null)
    setLoading(Boolean(businessId))
    setShowNewInvoice(false)
    setShowRecordPayment(false)
    setSelectedInvoice(null)
  }, [businessId])
  const [searchQuery, setSearchQuery] = useState('')
  const [statusFilter, setStatusFilter] = useState<InvoiceStatus | 'all'>('all')
  const [showNewInvoice, setShowNewInvoice] = useState(false)
  const [showRecordPayment, setShowRecordPayment] = useState(false)
  const [selectedInvoice, setSelectedInvoice] = useState<Invoice | null>(null)
  const [activeTab, setActiveTab] = useState<'invoices' | 'payments'>('invoices')
  
  // New invoice form
  const [newInvoice, setNewInvoice] = useState({
    contact_id: '',
    client_name: '',
    client_email: '',
    client_address: '',
    job_reference: '',
    is_proforma: false,
    items: [{ description: '', quantity: 1, unit_price: 0, total: 0 }] as InvoiceItem[],
    vat_rate: VAT_RATE,
    apply_wht: false,
    notes: '',
  })

  // Payment form
  const [newPayment, setNewPayment] = useState({
    amount: 0,
    method: 'bank_transfer' as PaymentMethod,
    bank: 'access' as PaymentBank,
    reference: '',
    notes: '',
  })

  const loadFinance = useCallback(async () => {
    const requestedBusinessId = businessId
    const generation = ++loadGenerationRef.current
    if (!requestedBusinessId) {
      setInvoices([]); setPayments([]); setInvoiceContacts([])
      setLoadedBusinessId(null); setLoading(false)
      return
    }
    setLoading(true)
    setLoadedBusinessId(null)
    setInvoices([]); setPayments([]); setInvoiceContacts([])
    try {
      const { data: invData, error: invError } = await supabase
        .from('invoices')
        .select('*')
        .eq('business_id', requestedBusinessId)
        .order('created_at', { ascending: false })

      const { data: contactData, error: contactError } = await supabase
        .from('contacts')
        .select('id,name,email')
        .eq('business_id', requestedBusinessId)
        .order('name')
        .limit(1000)

      const { data: payData, error: payError } = await supabase
        .from('payments')
        .select('*')
        .eq('business_id', requestedBusinessId)
        .order('created_at', { ascending: false })
        .limit(50)

      if (invError) throw invError
      if (payError) throw payError
      if (contactError) throw contactError
      if (generation !== loadGenerationRef.current || businessIdRef.current !== requestedBusinessId) return

      setInvoices((invData as Invoice[]) ?? [])
      setPayments((payData as Payment[]) ?? [])
      setInvoiceContacts((contactData as InvoiceContact[]) ?? [])
      setLoadedBusinessId(requestedBusinessId)
    } catch (err) {
      if (generation === loadGenerationRef.current && businessIdRef.current === requestedBusinessId) {
        console.error('Failed to load finance:', err)
        showToast('Failed to load finance data', 'error')
      }
    } finally {
      if (generation === loadGenerationRef.current && businessIdRef.current === requestedBusinessId) setLoading(false)
    }
  }, [businessId, showToast])

  useEffect(() => {
    setShowNewInvoice(false)
    setShowRecordPayment(false)
    setSelectedInvoice(null)
    setNewInvoice({
      contact_id: '', client_name: '', client_email: '', client_address: '', job_reference: '',
      is_proforma: false, items: [{ description: '', quantity: 1, unit_price: 0, total: 0 }],
      vat_rate: VAT_RATE, apply_wht: false, notes: '',
    })
    setNewPayment({ amount: 0, method: 'bank_transfer', bank: 'access', reference: '', notes: '' })
    loadFinance()
  }, [loadFinance])

  const calculateTotals = (items: InvoiceItem[], vatRate: number, applyWht: boolean) => {
    const subtotal = items.reduce((sum, item) => sum + item.total, 0)
    const vatAmount = subtotal * vatRate
    const whtAmount = applyWht ? subtotal * WHT_RATE_RESIDENT : 0
    const total = subtotal + vatAmount
    return { subtotal, vatAmount, whtAmount, total }
  }

  const createInvoice = async () => {
    const requestedBusinessId = staff?.business_id
    const requestedStaffId = staff?.id
    const generation = loadGenerationRef.current
    if (!requestedBusinessId || !requestedStaffId || businessIdRef.current !== requestedBusinessId) return
    if (!newInvoice.client_name || newInvoice.items.length === 0) {
      showToast('Client and items required', 'error')
      return
    }

    try {
      // §0.4: the server RECOMPUTES every money total from the raw line items.
      // The client supplies item data + tax config; it never trusts a
      // browser-summed total (the prior bug — calculateTotals ran in the
      // browser and the insert trusted those numbers).
      const dueDate = new Date()
      dueDate.setDate(dueDate.getDate() + 30) // 30 days payment terms

      const { data: rpcResult, error: rpcError } = await supabase.rpc('create_invoice_for_contact', {
        p_client_name: newInvoice.client_name,
        p_items: newInvoice.items,
        p_vat_rate: newInvoice.vat_rate,
        p_apply_wht: newInvoice.apply_wht,
        p_wht_rate: WHT_RATE_RESIDENT,
        p_client_email: newInvoice.client_email || null,
        p_client_address: newInvoice.client_address || null,
        p_job_reference: newInvoice.job_reference || null,
        p_invoice_number: null,
        p_due_date: dueDate.toISOString(),
        p_is_proforma: newInvoice.is_proforma,
        p_notes: newInvoice.notes || null,
        p_currency: null,
        p_staff_id: requestedStaffId,
        p_business_id: requestedBusinessId,
        p_contact_id: newInvoice.contact_id || null,
      })

      if (rpcError) throw rpcError
      // The server may complete the write for the original tenant. Never
      // display its result after the user has switched to another business.
      if (businessIdRef.current !== requestedBusinessId || loadGenerationRef.current !== generation) return
      const result = rpcResult as { ok: boolean; error?: string; invoice_id?: string; invoice_number?: string; subtotal?: number; vat_amount?: number; wht_amount?: number; total?: number; balance?: number } | null
      if (!result?.ok) throw new Error(result?.error || 'Failed to create invoice')

      // Fetch the created invoice so the list shows the server-derived totals.
      const { data: created, error: fetchErr } = await supabase
        .from('invoices')
        .select('*')
        .eq('id', result.invoice_id!)
        .eq('business_id', requestedBusinessId)
        .single()
      if (fetchErr) throw fetchErr
      if (businessIdRef.current !== requestedBusinessId || loadGenerationRef.current !== generation) return

      setInvoices(prev => [created as Invoice, ...prev])
      setShowNewInvoice(false)
      setNewInvoice({
        contact_id: '', client_name: '', client_email: '', client_address: '', job_reference: '',
        is_proforma: false, items: [{ description: '', quantity: 1, unit_price: 0, total: 0 }],
        vat_rate: VAT_RATE, apply_wht: false, notes: '',
      })
      showToast('Invoice created!', 'success')
    } catch (err) {
      if (businessIdRef.current === requestedBusinessId && loadGenerationRef.current === generation) {
        console.error('Failed to create invoice:', err)
        showToast('Failed to create invoice', 'error')
      }
    }
  }

  const recordPayment = async () => {
    const requestedBusinessId = staff?.business_id
    const requestedInvoice = selectedInvoice
    const generation = loadGenerationRef.current
    if (!requestedBusinessId || !staff?.id || !requestedInvoice || requestedInvoice.business_id !== requestedBusinessId || businessIdRef.current !== requestedBusinessId) return
    if (newPayment.amount <= 0) {
      showToast('Enter valid amount', 'error')
      return
    }

    try {
      // §0.4: the server RECOMPUTES amount_paid + balance from the
      // authoritative stored total (never trusts a client-supplied balance)
      // and inserts the payment row atomically. The prior code computed
      // newBalance in the browser and trusted it.
      const { data: payResult, error: payError } = await supabase.rpc('record_invoice_payment', {
        p_invoice_id: requestedInvoice.id,
        p_amount: newPayment.amount,
        p_payment_method: newPayment.method,
        p_reference: newPayment.reference,
        p_business_id: requestedBusinessId,
      })

      if (payError) throw payError
      if (businessIdRef.current !== requestedBusinessId || loadGenerationRef.current !== generation) return
      const result = payResult as { ok: boolean; error?: string; payment_id?: string; amount_paid?: number; balance?: number; status?: string } | null
      if (!result?.ok) throw new Error(result?.error || 'Failed to record payment')

      // Optimistic UI update gated on the server-derived result.
      setInvoices(prev => prev.map(inv =>
        inv.id === requestedInvoice.id
          ? { ...inv, amount_paid: result.amount_paid!, balance: result.balance!, status: result.status as InvoiceStatus }
          : inv
      ))
      // Refresh the finance list (the RPC inserted the payment row server-side).
      loadFinance()

      setShowRecordPayment(false)
      setNewPayment({ amount: 0, method: 'bank_transfer', bank: 'access', reference: '', notes: '' })

      showToast('Payment recorded!', 'success')
    } catch (err) {
      if (businessIdRef.current === requestedBusinessId && loadGenerationRef.current === generation) {
        console.error('Failed to record payment:', err)
        showToast('Failed to record payment', 'error')
      }
    }
  }

  const addInvoiceItem = () => {
    setNewInvoice(prev => ({
      ...prev,
      items: [...prev.items, { description: '', quantity: 1, unit_price: 0, total: 0 }],
    }))
  }

  const updateInvoiceItem = (index: number, field: keyof InvoiceItem, value: string | number) => {
    setNewInvoice(prev => {
      const items = prev.items.map((item, i) => {
        if (i !== index) return item
        const updated = { ...item, [field]: value }
        if (field === 'quantity' || field === 'unit_price') {
          updated.total = updated.quantity * updated.unit_price
        }
        return updated as InvoiceItem
      })
      return { ...prev, items }
    })
  }

  const removeInvoiceItem = (index: number) => {
    if (newInvoice.items.length === 1) return
    setNewInvoice(prev => ({
      ...prev,
      items: prev.items.filter((_, i) => i !== index),
    }))
  }

  const filteredInvoices = invoices.filter(inv => {
    if (statusFilter !== 'all' && inv.status !== statusFilter) return false
    if (searchQuery) {
      const query = searchQuery.toLowerCase()
      return (
        inv.invoice_number.toLowerCase().includes(query) ||
        inv.client_name.toLowerCase().includes(query) ||
        inv.job_reference?.toLowerCase().includes(query)
      )
    }
    return true
  })

  // Stats
  const stats = {
    totalReceivable: invoices.reduce((sum, i) => sum + i.balance, 0),
    overdueAmount: invoices.filter(i => i.status === 'overdue').reduce((sum, i) => sum + i.balance, 0),
    totalPaid: invoices.reduce((sum, i) => sum + i.amount_paid, 0),
    thisMonth: payments
      .filter(p => new Date(p.date).getMonth() === new Date().getMonth())
      .reduce((sum, p) => sum + p.amount, 0),
  }

  const totals = calculateTotals(newInvoice.items, newInvoice.vat_rate, newInvoice.apply_wht)

  return (
    <div className="pb-20">
      {/* Header */}
      <div className="flex items-center justify-between mb-6">
        <div>
          <h1 className="text-xl font-medium">Finance & Invoicing</h1>
          <p className="text-sm text-black">Track invoices, payments, and cash flow</p>
        </div>
        <button
          onClick={() => setShowNewInvoice(true)}
          className="flex items-center gap-2 px-4 py-2 rounded-lg avenize-gradient text-white text-sm font-medium"
        >
          <Plus size={16} />
          New Invoice
        </button>
      </div>

      {/* Stats */}
      <div className="grid grid-cols-2 md:grid-cols-4 gap-3 mb-6">
        <div className="bg-white rounded-xl border border-black/[0.06] p-4">
          <p className="text-xs text-black mb-1">Total Receivable</p>
          <p className="text-xl font-bold text-[var(--av-primary)]">{formatCurrency(stats.totalReceivable)}</p>
        </div>
        <div className="bg-white rounded-xl border border-black/[0.06] p-4">
          <p className="text-xs text-black mb-1">Overdue</p>
          <p className="text-xl font-bold text-[var(--av-danger)]">{formatCurrency(stats.overdueAmount)}</p>
        </div>
        <div className="bg-white rounded-xl border border-black/[0.06] p-4">
          <p className="text-xs text-black mb-1">Total Collected</p>
          <p className="text-xl font-bold text-[var(--av-success)]">{formatCurrency(stats.totalPaid)}</p>
        </div>
        <div className="bg-white rounded-xl border border-black/[0.06] p-4">
          <p className="text-xs text-black mb-1">This Month</p>
          <p className="text-xl font-bold">{formatCurrency(stats.thisMonth)}</p>
        </div>
      </div>

      {/* Tabs */}
      <div className="flex gap-2 mb-4">
        <button
          onClick={() => setActiveTab('invoices')}
          className={`px-4 py-2 rounded-lg text-sm font-medium ${
            activeTab === 'invoices' ? 'avenize-gradient text-white' : 'bg-white border border-black/10'
          }`}
        >
          Invoices ({invoices.length})
        </button>
        <button
          onClick={() => setActiveTab('payments')}
          className={`px-4 py-2 rounded-lg text-sm font-medium ${
            activeTab === 'payments' ? 'avenize-gradient text-white' : 'bg-white border border-black/10'
          }`}
        >
          Payments ({payments.length})
        </button>
      </div>

      {/* Filters */}
      {activeTab === 'invoices' && (
        <div className="flex flex-wrap gap-3 mb-4">
          <div className="flex-1 min-w-[200px] relative">
            <Search size={16} className="absolute left-3 top-1/2 -translate-y-1/2 text-black" />
            <input
              type="text"
              value={searchQuery}
              onChange={(e) => setSearchQuery(e.target.value)}
              placeholder="Search invoices..."
              className="w-full pl-9 pr-4 py-2.5 rounded-xl border border-black/10 text-sm bg-white"
            />
          </div>
          <select
            value={statusFilter}
            onChange={(e) => setStatusFilter(e.target.value as InvoiceStatus | 'all')}
            className="px-4 py-2.5 rounded-xl border border-black/10 text-sm bg-white"
          >
            <option value="all">All Status</option>
            {Object.entries(STATUS_LABELS).map(([key, { label }]) => (
              <option key={key} value={key}>{label}</option>
            ))}
          </select>
        </div>
      )}

      {/* Invoices List */}
      {activeTab === 'invoices' && (
        loading || loadedBusinessId !== businessId ? (
          <div className="space-y-3">
            {[1, 2, 3].map((i) => (
              <div key={i} className="bg-white rounded-xl border border-black/[0.06] p-4 animate-pulse">
                <div className="h-5 bg-black/10 rounded w-1/3 mb-2" />
                <div className="h-4 bg-black/10 rounded w-1/2" />
              </div>
            ))}
          </div>
        ) : filteredInvoices.length === 0 ? (
          <div className="text-center py-12">
            <div className="w-16 h-16 rounded-2xl bg-[var(--av-primary)]/10 flex items-center justify-center mx-auto mb-4">
              <Receipt size={24} className="text-[var(--av-primary)]" />
            </div>
            <h3 className="font-semibold mb-2">No invoices found</h3>
            <p className="text-sm text-black mb-4">Create your first invoice to get started</p>
            <button
              onClick={() => setShowNewInvoice(true)}
              className="inline-flex items-center gap-2 px-6 py-3 rounded-xl avenize-gradient text-white font-medium"
            >
              <Plus size={16} />
              Create Invoice
            </button>
          </div>
        ) : (
          <div className="space-y-3">
            {filteredInvoices.map((inv) => {
              const isOverdue = inv.status === 'overdue' || 
                (inv.status !== 'paid' && new Date(inv.due_date) < new Date())
              
              return (
                <div
                  key={inv.id}
                  onClick={() => setSelectedInvoice(inv)}
                  className="bg-white rounded-xl border border-black/[0.06] p-4 hover:border-[var(--av-primary)]/20 cursor-pointer transition-colors"
                >
                  <div className="flex items-start justify-between mb-2">
                    <div>
                      <div className="flex items-center gap-2 mb-1">
                        <span className="text-xs font-mono text-black">{inv.invoice_number}</span>
                        {inv.is_proforma && (
                          <span className="px-2 py-0.5 rounded text-xs bg-[var(--av-warning-soft)] text-[var(--av-warning)]">
                            Proforma
                          </span>
                        )}
                      </div>
                      <h3 className="font-medium">{inv.client_name}</h3>
                      {inv.job_reference && (
                        <p className="text-xs text-black">{inv.job_reference}</p>
                      )}
                    </div>
                    <span className={`px-2 py-0.5 rounded text-xs font-medium ${
                      inv.status === 'paid' ? 'bg-[var(--av-success-soft)] text-[var(--av-success)]' :
                      inv.status === 'overdue' || isOverdue ? 'bg-[var(--av-danger-soft)] text-[var(--av-danger)]' :
                      inv.status === 'partially_paid' ? 'bg-[var(--av-warning-soft)] text-[var(--av-warning)]' :
                      inv.status === 'sent' ? 'bg-[var(--av-primary-soft)] text-[var(--av-primary)]' :
                      'bg-white text-black'
                    }`}>
                      {isOverdue && inv.status !== 'paid' ? 'Overdue' : STATUS_LABELS[inv.status].label}
                    </span>
                  </div>
                  
                  <div className="flex items-center justify-between pt-3 border-t border-black/5">
                    <div className="flex items-center gap-4">
                      <div className="text-sm">
                        <span className="text-black">Due: </span>
                        <span className={isOverdue ? 'text-[var(--av-danger)] font-medium' : ''}>
                          {formatDate(new Date(inv.due_date))}
                        </span>
                      </div>
                      <button
                        onClick={async (e) => {
                          e.stopPropagation()
                          await generateInvoicePDF({ ...inv, business_id: staff?.business_id })
                        }}
                        className="flex items-center gap-1 px-2 py-1 text-xs bg-white hover:bg-white rounded transition"
                      >
                        <Download size={12} />
                        PDF
                      </button>
                    </div>
                    <div className="text-right">
                      <p className="font-semibold">{formatCurrency(inv.total)}</p>
                      {inv.amount_paid > 0 && (
                        <p className="text-xs text-black">
                          Paid: {formatCurrency(inv.amount_paid)} | Balance: {formatCurrency(inv.balance)}
                        </p>
                      )}
                    </div>
                  </div>
                </div>
              )
            })}
          </div>
        )
      )}

      {/* Payments List */}
      {activeTab === 'payments' && (
        <div className="bg-white rounded-xl border border-black/[0.06] divide-y divide-black/5">
          {payments.length === 0 ? (
            <div className="p-8 text-center">
              <p className="text-black">No payments recorded yet</p>
            </div>
          ) : (
            payments.map((pay) => (
              <div key={pay.id} className="p-4 flex items-center gap-3">
                <span className="w-8 h-8 rounded-full bg-green-100 flex items-center justify-center">
                  <CheckCircle2 size={14} className="text-[var(--av-success)]" />
                </span>
                <div className="flex-1">
                  <p className="font-medium">{formatCurrency(pay.amount)}</p>
                  <p className="text-xs text-black flex items-center gap-1">
                    {METHOD_LABELS[pay.method].icon}
                    {METHOD_LABELS[pay.method].label}
                    {pay.reference && ` • ${pay.reference}`}
                  </p>
                </div>
                <div className="text-right">
                  {pay.invoice_number && (
                    <p className="text-xs text-black">{pay.invoice_number}</p>
                  )}
                  <p className="text-xs text-black">
                    {formatDate(new Date(pay.date))}
                  </p>
                </div>
              </div>
            ))
          )}
        </div>
      )}

      {/* New Invoice Modal */}
      {showNewInvoice && (
        <AvenizeOverlay open onOpenChange={(open) => { if (!open) setShowNewInvoice(false) }} kind="modal" side="center" ariaLabel="New Invoice">
          <div className="av-modal-panel flex w-full flex-col">
            <div className="flex items-center justify-between gap-4 border-b border-[var(--av-border)] px-4 py-4">
              <h2 className="text-lg font-semibold text-[var(--av-text)]">New Invoice</h2>
              <button type="button" onClick={() => setShowNewInvoice(false)} aria-label="Close" className="inline-flex min-h-[44px] min-w-[44px] shrink-0 items-center justify-center rounded-[var(--av-radius-sm)] text-[var(--av-text-secondary)] transition-colors hover:bg-[var(--av-surface-2)] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)]"><X size={18} /></button>
            </div>
            <div className="min-h-0 flex-1 overflow-y-auto">
            <div className="p-4 space-y-4">
              {/* Client Info */}
              <div className="grid grid-cols-2 gap-3">
                <div className="col-span-2">
                  <label className="block text-sm font-medium mb-1">CRM Contact (optional)</label>
                  <select
                    value={newInvoice.contact_id}
                    onChange={(e) => {
                      const contactId = e.target.value
                      const contact = invoiceContacts.find(item => item.id === contactId)
                      setNewInvoice(prev => ({
                        ...prev,
                        contact_id: contactId,
                        client_name: contact ? contact.name : prev.client_name,
                        client_email: contact?.email || (contactId ? '' : prev.client_email),
                      }))
                    }}
                    className="w-full px-4 py-2.5 rounded-xl border border-black/10 text-sm"
                  >
                    <option value="">No CRM contact linked</option>
                    {invoiceContacts.map(contact => <option key={contact.id} value={contact.id}>{contact.name}{contact.email ? ` — ${contact.email}` : ''}</option>)}
                  </select>
                  <p className="text-xs text-black/60 mt-1">Link an existing CRM contact to connect invoice history and customer outcomes.</p>
                </div>
                <div className="col-span-2">
                  <label className="block text-sm font-medium mb-1">Client Name *</label>
                  <input
                    type="text"
                    value={newInvoice.client_name}
                    onChange={(e) => setNewInvoice(prev => ({ ...prev, client_name: e.target.value }))}
                    placeholder="Client or company name"
                    className="w-full px-4 py-2.5 rounded-xl border border-black/10 text-sm"
                  />
                </div>
                <div>
                  <label className="block text-sm font-medium mb-1">Email</label>
                  <input
                    type="email"
                    value={newInvoice.client_email}
                    onChange={(e) => setNewInvoice(prev => ({ ...prev, client_email: e.target.value }))}
                    className="w-full px-4 py-2.5 rounded-xl border border-black/10 text-sm"
                  />
                </div>
                <div>
                  <label className="block text-sm font-medium mb-1">Job Reference</label>
                  <input
                    type="text"
                    value={newInvoice.job_reference}
                    onChange={(e) => setNewInvoice(prev => ({ ...prev, job_reference: e.target.value }))}
                    placeholder="e.g., JOB-123456"
                    className="w-full px-4 py-2.5 rounded-xl border border-black/10 text-sm"
                  />
                </div>
              </div>

              <div className="flex items-center gap-4">
                <label className="flex items-center gap-2">
                  <input
                    type="checkbox"
                    checked={newInvoice.is_proforma}
                    onChange={(e) => setNewInvoice(prev => ({ ...prev, is_proforma: e.target.checked }))}
                    className="rounded"
                  />
                  <span className="text-sm">Proforma Invoice</span>
                </label>
                <label className="flex items-center gap-2">
                  <input
                    type="checkbox"
                    checked={newInvoice.apply_wht}
                    onChange={(e) => setNewInvoice(prev => ({ ...prev, apply_wht: e.target.checked }))}
                    className="rounded"
                  />
                  <span className="text-sm">Apply Withholding Tax (5%)</span>
                </label>
              </div>

              {/* Items */}
              <div>
                <div className="flex items-center justify-between mb-2">
                  <label className="text-sm font-medium">Items</label>
                  <button
                    type="button"
                    onClick={addInvoiceItem}
                    className="text-xs text-[var(--av-primary)] font-medium"
                  >
                    + Add Item
                  </button>
                </div>
                {newInvoice.items.map((item, index) => (
                  <div key={index} className="flex gap-2 mb-2">
                    <input
                      type="text"
                      value={item.description}
                      onChange={(e) => updateInvoiceItem(index, 'description', e.target.value)}
                      placeholder="Description"
                      className="flex-1 px-3 py-2 rounded-lg border border-black/10 text-sm"
                    />
                    <input
                      type="number"
                      value={item.quantity || ''}
                      onChange={(e) => updateInvoiceItem(index, 'quantity', Number(e.target.value))}
                      placeholder="Qty"
                      className="w-20 px-3 py-2 rounded-lg border border-black/10 text-sm"
                    />
                    <input
                      type="number"
                      value={item.unit_price || ''}
                      onChange={(e) => updateInvoiceItem(index, 'unit_price', Number(e.target.value))}
                      placeholder="₦0"
                      className="w-28 px-3 py-2 rounded-lg border border-black/10 text-sm"
                    />
                    {newInvoice.items.length > 1 && (
                      <button
                        type="button"
                        onClick={() => removeInvoiceItem(index)}
                        className="p-2 text-[var(--av-danger)]"
                      >
                        <X size={14} />
                      </button>
                    )}
                  </div>
                ))}
              </div>

              {/* Totals */}
              <div className="bg-white rounded-xl p-4 space-y-2">
                <div className="flex justify-between text-sm">
                  <span>Subtotal</span>
                  <span>{formatCurrency(totals.subtotal)}</span>
                </div>
                <div className="flex justify-between text-sm">
                  <span>VAT (7.5%)</span>
                  <span>{formatCurrency(totals.vatAmount)}</span>
                </div>
                {totals.whtAmount > 0 && (
                  <div className="flex justify-between text-sm text-[var(--av-danger)]">
                    <span>WHT (-5%)</span>
                    <span>-{formatCurrency(totals.whtAmount)}</span>
                  </div>
                )}
                <div className="flex justify-between font-semibold text-lg pt-2 border-t border-black/10">
                  <span>Total</span>
                  <span className="text-[var(--av-primary)]">{formatCurrency(totals.total)}</span>
                </div>
              </div>

              </div>
            </div>
            <div className="px-4 pb-4">
              <AvenizeActionFooter
                secondary={{ label: 'Cancel', onClick: () => setShowNewInvoice(false) }}
                primary={{ label: 'Create Invoice', onClick: createInvoice }}
              />
            </div>
          </div>
        </AvenizeOverlay>
      )}

      {/* Record Payment Modal */}
      {showRecordPayment && selectedInvoice && (
        <AvenizeOverlay open onOpenChange={(open) => { if (!open) setShowRecordPayment(false) }} kind="modal" side="center" ariaLabel="Record Payment">
          <div className="av-modal-panel flex w-full flex-col">
            <div className="flex items-center justify-between gap-4 border-b border-[var(--av-border)] px-4 py-4">
              <h2 className="text-lg font-semibold text-[var(--av-text)]">Record Payment</h2>
              <button type="button" onClick={() => setShowRecordPayment(false)} aria-label="Close" className="inline-flex min-h-[44px] min-w-[44px] shrink-0 items-center justify-center rounded-[var(--av-radius-sm)] text-[var(--av-text-secondary)] transition-colors hover:bg-[var(--av-surface-2)] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)]"><X size={18} /></button>
            </div>
            <div className="min-h-0 flex-1 overflow-y-auto">
            <div className="p-4 space-y-4">
              <div className="bg-white rounded-xl p-4">
                <p className="font-medium">{selectedInvoice.client_name}</p>
                <p className="text-sm text-black">{selectedInvoice.invoice_number}</p>
                <p className="text-sm mt-2">
                  Balance Due: <span className="font-semibold text-[var(--av-primary)]">{formatCurrency(selectedInvoice.balance)}</span>
                </p>
              </div>
              
              <div>
                <label className="block text-sm font-medium mb-1">Amount (₦)</label>
                <input
                  type="number"
                  value={newPayment.amount || ''}
                  onChange={(e) => setNewPayment(prev => ({ ...prev, amount: Number(e.target.value) }))}
                  placeholder="0"
                  className="w-full px-4 py-2.5 rounded-xl border border-black/10 text-sm"
                />
              </div>
              
              <div>
                <label className="block text-sm font-medium mb-1">Payment Method</label>
                <select
                  value={newPayment.method}
                  onChange={(e) => setNewPayment(prev => ({ ...prev, method: e.target.value as PaymentMethod }))}
                  className="w-full px-4 py-2.5 rounded-xl border border-black/10 text-sm"
                >
                  {Object.entries(METHOD_LABELS).map(([key, { label }]) => (
                    <option key={key} value={key}>{label}</option>
                  ))}
                </select>
              </div>

              {newPayment.method === 'bank_transfer' && (
                <div>
                  <label className="block text-sm font-medium mb-1">Bank</label>
                  <select
                    value={newPayment.bank}
                    onChange={(e) => setNewPayment(prev => ({ ...prev, bank: e.target.value as PaymentBank }))}
                    className="w-full px-4 py-2.5 rounded-xl border border-black/10 text-sm"
                  >
                    <option value="access">Access Bank</option>
                    <option value="gtbank">GTBank</option>
                    <option value="uba">UBA</option>
                    <option value="first_bank">First Bank</option>
                    <option value="other">Other</option>
                  </select>
                </div>
              )}
              
              <div>
                <label className="block text-sm font-medium mb-1">Reference / Receipt No.</label>
                <input
                  type="text"
                  value={newPayment.reference}
                  onChange={(e) => setNewPayment(prev => ({ ...prev, reference: e.target.value }))}
                  placeholder="e.g., Receipt # or Transfer reference"
                  className="w-full px-4 py-2.5 rounded-xl border border-black/10 text-sm"
                />
              </div>
              
              </div>
            </div>
            <div className="px-4 pb-4">
              <AvenizeActionFooter
                secondary={{ label: 'Cancel', onClick: () => setShowRecordPayment(false) }}
                primary={{ label: 'Record Payment', onClick: recordPayment }}
              />
            </div>
          </div>
        </AvenizeOverlay>
      )}

      {/* Invoice Detail Modal */}
      {selectedInvoice && !showRecordPayment && (
        <div className="fixed inset-0 bg-black/50 flex items-start justify-center z-50 p-4 pt-12 overflow-y-auto">
          <div className="bg-white rounded-2xl w-full max-w-2xl mb-8">
            <div className="flex items-center justify-between p-4 border-b border-black/5">
              <div>
                <span className="text-xs font-mono text-black">{selectedInvoice.invoice_number}</span>
                <h2 className="font-semibold text-lg">{selectedInvoice.client_name}</h2>
              </div>
              <button aria-label="Close"
                onClick={() => setSelectedInvoice(null)}
                className="p-2 hover:bg-black/[0.05] rounded-lg"
              >
                ×
              </button>
            </div>

            <div className="p-4">
              {/* Items */}
              <div className="mb-4">
                <h3 className="font-medium mb-2">Items</h3>
                <div className="border rounded-xl overflow-hidden">
                  <table className="w-full text-sm">
                    <thead className="bg-white">
                      <tr>
                        <th className="text-left p-3">Description</th>
                        <th className="text-right p-3">Qty</th>
                        <th className="text-right p-3">Price</th>
                        <th className="text-right p-3">Total</th>
                      </tr>
                    </thead>
                    <tbody>
                      {selectedInvoice.items.map((item, i) => (
                        <tr key={i} className="border-t">
                          <td className="p-3">{item.description}</td>
                          <td className="p-3 text-right">{item.quantity}</td>
                          <td className="p-3 text-right">{formatCurrency(item.unit_price)}</td>
                          <td className="p-3 text-right">{formatCurrency(item.total)}</td>
                        </tr>
                      ))}
                    </tbody>
                  </table>
                </div>
              </div>

              {/* Totals */}
              <div className="bg-white rounded-xl p-4 mb-4 space-y-2">
                <div className="flex justify-between text-sm">
                  <span>Subtotal</span>
                  <span>{formatCurrency(selectedInvoice.subtotal)}</span>
                </div>
                <div className="flex justify-between text-sm">
                  <span>VAT ({selectedInvoice.vat_rate * 100}%)</span>
                  <span>{formatCurrency(selectedInvoice.vat_amount)}</span>
                </div>
                {selectedInvoice.wht_amount > 0 && (
                  <div className="flex justify-between text-sm text-[var(--av-danger)]">
                    <span>WHT ({(selectedInvoice.wht_rate || 0) * 100}%)</span>
                    <span>-{formatCurrency(selectedInvoice.wht_amount)}</span>
                  </div>
                )}
                <div className="flex justify-between font-semibold text-lg pt-2 border-t border-black/10">
                  <span>Total</span>
                  <span>{formatCurrency(selectedInvoice.total)}</span>
                </div>
                <div className="flex justify-between text-sm text-[var(--av-success)]">
                  <span>Paid</span>
                  <span>{formatCurrency(selectedInvoice.amount_paid)}</span>
                </div>
                <div className="flex justify-between font-semibold text-[var(--av-danger)]">
                  <span>Balance</span>
                  <span>{formatCurrency(selectedInvoice.balance)}</span>
                </div>
              </div>

              {/* Actions */}
              {selectedInvoice.balance > 0 && (
                <button
                  onClick={() => setShowRecordPayment(true)}
                  className="w-full px-4 py-3 rounded-xl avenize-gradient text-white font-medium"
                >
                  Record Payment
                </button>
              )}
            </div>
          </div>
        </div>
      )}

      {/* Contextual Feature Suggestions */}
      <FeatureSuggestions suggestions={[
        { label: 'Reports', path: '/app/reports', description: 'Financial analytics' },
        { label: 'CRM', path: '/app/crm', description: 'Track deal payments' },
        { label: 'Inventory', path: '/app/inventory', description: 'Track inventory' },
      ]} />
    </div>
  )
}
