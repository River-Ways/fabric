import { formatCurrency, formatDate } from '../lib/format'
import { useState, useEffect } from 'react'
import { Plus, Search, Edit, Trash2, Package, Truck, FileText, CheckCircle2, X, ChevronDown, ChevronRight } from 'lucide-react'
import { useActiveWorkspaceStaff } from '../lib/useActiveWorkspaceStaff'
import { supabase } from '../lib/supabase'
import { AvenizeActionFooter } from '../components/ui'
import Modal from '../components/Modal'
import EmptyState from '../components/EmptyState'
import { AvenizeState } from '../components/AvenizeState'
import { AvenizePageHeader } from '../components/AvenizePageHeader'
import { useToast } from '../components/Toast'

interface Vendor { id: string; name: string; payment_terms: string | null }
interface Product { id: string; name: string; sku: string | null; cost: number }
interface POLine {
  id?: string
  product_id: string
  description: string
  quantity: string
  unit_price: string
  received_quantity?: number
}
interface PurchaseOrder {
  id: string
  po_number: string
  vendor_id: string
  vendor_name?: string
  status: string
  total_amount: number
  currency: string
  expected_date: string | null
  notes: string | null
  created_at: string
  lines?: POLine[]
  lines_received?: number
  lines_total?: number
}

const PO_STATUSES = [
  { value: 'draft', label: 'Draft', color: 'var(--av-warning)' },
  { value: 'sent', label: 'Sent', color: 'var(--av-primary)' },
  { value: 'acknowledged', label: 'Acknowledged', color: '#3F3F46' },
  { value: 'partially_received', label: 'Partial', color: '#F97316' },
  { value: 'received', label: 'Received', color: 'var(--av-success)' },
  { value: 'closed', label: 'Closed', color: 'var(--av-success)' },
  { value: 'cancelled', label: 'Cancelled', color: 'var(--av-danger)' },
]

const fmtMoney = (n: number, currency = 'NGN') => formatCurrency(n,currency,{ maximumFractionDigits: 2 })

export default function PurchaseOrders() {
  const { businessId, activeStaffId, loading: workspaceStaffLoading, error: workspaceStaffError } = useActiveWorkspaceStaff()
  const { showToast } = useToast()
  const [orders, setOrders] = useState<PurchaseOrder[]>([])
  const [vendors, setVendors] = useState<Vendor[]>([])
  const [products, setProducts] = useState<Product[]>([])
  const [loading, setLoading] = useState(true)
  const [loadError, setLoadError] = useState<string | null>(null)
  const [searchQuery, setSearchQuery] = useState('')
  const [statusFilter, setStatusFilter] = useState('all')
  const [showModal, setShowModal] = useState(false)
  const [editing, setEditing] = useState<PurchaseOrder | null>(null)
  const [expandedId, setExpandedId] = useState<string | null>(null)
  const [showReceiveModal, setShowReceiveModal] = useState(false)
  const [receivingPO, setReceivingPO] = useState<PurchaseOrder | null>(null)
  const [receiveLines, setReceiveLines] = useState<{ id: string; product_id: string; description: string; ordered: number; received: number; receiving: string }[]>([])
  const [pendingTransition, setPendingTransition] = useState<{ po: PurchaseOrder; newStatus: string } | null>(null)
  const [pendingDelete, setPendingDelete] = useState<PurchaseOrder | null>(null)
  const [statusBusy, setStatusBusy] = useState(false)
  const [deleteBusy, setDeleteBusy] = useState(false)
  const [savingPO, setSavingPO] = useState(false)
  const [receivingBusy, setReceivingBusy] = useState(false)
  const [receiptIdempotencyKey, setReceiptIdempotencyKey] = useState<string | null>(null)

  const [form, setForm] = useState({
    vendor_id: '',
    expected_date: '',
    notes: '',
    lines: [{ product_id: '', description: '', quantity: '1', unit_price: '0' }] as POLine[],
  })

  useEffect(() => {
    setOrders([]); setVendors([]); setProducts([])
    setPendingTransition(null); setPendingDelete(null); setReceivingPO(null)
    if (workspaceStaffLoading) { setLoading(true); return }
    if (businessId) void fetchAll()
    else {
      setLoadError('Choose a business workspace to view purchase orders.')
      setLoading(false)
    }
  }, [businessId, workspaceStaffLoading])

  async function fetchAll() {
    if (!businessId) {
      setLoadError('Choose a business workspace to view purchase orders.')
      setLoading(false)
      return
    }
    setLoading(true)
    setLoadError(null)
    const [poRes, venRes, prodRes] = await Promise.all([
      supabase
        .from('purchase_orders')
        .select(`
          *,
          vendor:vendors!vendor_id (name, payment_terms),
          items:purchase_order_items (id, product_id, description, quantity, unit_price, received_quantity)
        `)
        .eq('business_id', businessId)
        .order('created_at', { ascending: false }),
      supabase.from('vendors').select('id, name, payment_terms').eq('business_id', businessId).eq('is_active', true).order('name'),
      supabase.from('products').select('id, name, sku, cost').eq('business_id', businessId).order('name'),
    ])
    const sourceErrors = [
      poRes.error && 'purchase orders',
      venRes.error && 'vendors',
      prodRes.error && 'products',
    ].filter(Boolean)
    if (sourceErrors.length) {
      console.error('Error loading purchase-order workspace:', { purchaseOrders: poRes.error, vendors: venRes.error, products: prodRes.error })
      setLoadError(`Could not load ${sourceErrors.join(', ')}. Existing purchase-order data has been preserved.`)
      setLoading(false)
      return
    }
    setOrders((poRes.data || []).map((po: any) => ({
      id: po.id,
      po_number: po.po_number,
      vendor_id: po.vendor_id,
      vendor_name: po.vendor?.name ?? 'Unknown',
      status: po.status,
      total_amount: Number(po.total_amount),
      currency: po.currency || 'NGN',
      expected_date: po.expected_date,
      notes: po.notes,
      created_at: po.created_at,
      lines: (po.items || []).map((it: any) => ({
        id: it.id,
        product_id: it.product_id ?? '',
        description: it.description,
        quantity: String(it.quantity),
        unit_price: String(it.unit_price),
        received_quantity: Number(it.received_quantity) || 0,
      })),
      lines_received: (po.items || []).filter((it: any) => Number(it.received_quantity) >= Number(it.quantity)).length,
      lines_total: (po.items || []).length,
    })))
    setVendors(venRes.data || [])
    setProducts(prodRes.data || [])
    setLoading(false)
  }

  function openCreate() {
    if (!businessId || !activeStaffId) return
    setEditing(null)
    setForm({
      vendor_id: '',
      expected_date: '',
      notes: '',
      lines: [{ product_id: '', description: '', quantity: '1', unit_price: '0' }],
    })
    setShowModal(true)
  }

  function openEdit(po: PurchaseOrder) {
    if (!businessId || !activeStaffId) return
    setEditing(po)
    setForm({
      vendor_id: po.vendor_id,
      expected_date: po.expected_date ?? '',
      notes: po.notes ?? '',
      lines: po.lines && po.lines.length > 0 ? po.lines.map(l => ({ ...l, quantity: l.quantity, unit_price: l.unit_price })) : [{ product_id: '', description: '', quantity: '1', unit_price: '0' }],
    })
    setShowModal(true)
  }

  function addLine() {
    setForm(f => ({ ...f, lines: [...f.lines, { product_id: '', description: '', quantity: '1', unit_price: '0' }] }))
  }
  function removeLine(idx: number) {
    setForm(f => ({ ...f, lines: f.lines.filter((_, i) => i !== idx) }))
  }
  function updateLine(idx: number, field: keyof POLine, value: string) {
    setForm(f => ({
      ...f,
      lines: f.lines.map((l, i) => {
        if (i !== idx) return l
        const updated = { ...l, [field]: value }
        // auto-fill description + price when a product is picked — the officer
        // shouldn't retype what's already on the product record.
        if (field === 'product_id' && value) {
          const p = products.find(p => p.id === value)
          if (p) {
            updated.description = p.name
            updated.unit_price = String(p.cost)
          }
        }
        return updated
      }),
    }))
  }

  async function handleSubmit(e: React.FormEvent) {
    e.preventDefault()
    if (!businessId || !form.vendor_id || savingPO) return
    const validLines = form.lines.filter(l => l.description.trim() && Number(l.quantity) > 0 && Number(l.unit_price) >= 0)
    if (validLines.length === 0) { showToast('Add at least one valid line item before saving.', 'error'); return }

    setSavingPO(true)
    try {
      const { data, error } = await supabase.rpc('save_purchase_order_draft', {
        p_po_id: editing?.id || null,
        p_business_id: businessId,
        p_vendor_id: form.vendor_id,
        p_expected_date: form.expected_date || null,
        p_notes: form.notes || null,
        p_lines: validLines.map(line => ({
          product_id: line.product_id || null,
          description: line.description.trim(),
          quantity: Number(line.quantity),
          unit_price: Number(line.unit_price),
        })),
      })
      if (error) throw error
      const result = Array.isArray(data) ? data[0] : data
      if (!result?.purchase_order_id) throw new Error('The purchase order was not confirmed by the server.')
      setShowModal(false)
      showToast(editing ? 'Draft purchase order updated.' : `Draft purchase order ${result.purchase_order_number} created.`, 'success')
      await fetchAll()
    } catch (error) {
      console.error('Error saving PO:', error)
      const message = (error as { message?: string })?.message
      showToast(message || 'Could not save the purchase order. No changes were confirmed.', 'error')
    } finally {
      setSavingPO(false)
    }
  }

  function advanceStatus(po: PurchaseOrder, newStatus: string) {
    if (!businessId || !activeStaffId) return
    setPendingTransition({ po, newStatus })
  }

  async function confirmAdvanceStatus() {
    if (!businessId || !activeStaffId || !pendingTransition) return
    const { po, newStatus } = pendingTransition
    setStatusBusy(true)
    try {
      const { data, error } = await supabase.rpc('transition_purchase_order', {
        p_po_id: po.id,
        p_new_status: newStatus,
      })
      if (error) throw error
      const result = Array.isArray(data) ? data[0] : data
      if (!result?.purchase_order_id || result.status !== newStatus) {
        throw new Error('The purchase-order status change was not confirmed.')
      }
      setPendingTransition(null)
      showToast(newStatus === 'sent'
        ? 'Purchase order marked as sent. Avenize did not send the vendor communication.'
        : 'Purchase order closed.', 'success')
      await fetchAll()
    } catch (error) {
      const message = (error as { message?: string })?.message
      showToast(message || 'Could not update purchase-order status.', 'error')
    } finally {
      setStatusBusy(false)
    }
  }

  async function openReceive(po: PurchaseOrder) {
    if (!businessId || !activeStaffId) return
    // Persist the key for this PO in the tab session so a page reload after a
    // committed-but-unacknowledged request can safely replay the same payload.
    const storageKey = `avenize:goods-receipt:${po.id}`
    let storedKey: string | null = null
    try {
      storedKey = window.sessionStorage.getItem(storageKey)
    } catch {
      // Fall back to an in-memory key when browser storage is unavailable.
    }

    if (storedKey && businessId) {
      const { data: priorReceipt, error: lookupError } = await supabase
        .from('goods_receipts')
        .select('id')
        .eq('business_id', businessId)
        .eq('idempotency_key', storedKey)
        .maybeSingle()
      if (!lookupError && priorReceipt) {
        try { window.sessionStorage.removeItem(storageKey) } catch { /* optional retry storage */ }
        await fetchAll()
        showToast('Your previous receipt was saved. Purchase-order quantities have been refreshed; open Receive again for another delivery.', 'success')
        return
      }
    }

    let requestKey = storedKey || crypto.randomUUID()
    try {
      window.sessionStorage.setItem(storageKey, requestKey)
    } catch {
      // The database still enforces idempotency for this in-memory request.
    }
    setReceiptIdempotencyKey(requestKey)
    setReceivingPO(po)
    setReceiveLines((po.lines || []).map(l => ({
      id: l.id!,
      product_id: l.product_id,
      description: l.description,
      ordered: Number(l.quantity),
      received: Number(l.received_quantity) || 0,
      receiving: '',
    })))
    setShowReceiveModal(true)
  }

  // Record a goods receipt: inserts goods_receipts + goods_receipt_lines rows.
  // The apply_goods_receipt trigger then bumps received_quantity, advances PO
  // status, and increments products.stock automatically.
  async function handleReceiveSubmit(e: React.FormEvent) {
    e.preventDefault()
    if (!businessId || !receivingPO || receivingBusy || !receiptIdempotencyKey) return
    const lines = receiveLines.filter(l => Number(l.receiving) > 0)
    if (lines.length === 0) { showToast('Enter a received quantity for at least one line.', 'error'); return }
    const fractionalStockLine = lines.find(line => {
      const poLine = receivingPO.lines?.find(item => item.id === line.id)
      return Boolean(poLine?.product_id) && !Number.isInteger(Number(line.receiving))
    })
    if (fractionalStockLine) {
      showToast('Stock-tracked products use whole units. Enter a whole-number quantity for this item.', 'error')
      return
    }

    setReceivingBusy(true)
    try {
      const { data, error } = await supabase.rpc('record_goods_receipt', {
        p_po_id: receivingPO.id,
        p_lines: lines.map(line => ({
          po_item_id: line.id,
          quantity_received: Number(line.receiving),
        })),
        p_notes: null,
        p_idempotency_key: receiptIdempotencyKey,
      })
      if (error) throw error
      const result = Array.isArray(data) ? data[0] : data
      if (!result?.goods_receipt_id) throw new Error('The receipt was not confirmed by the server.')
      try {
        window.sessionStorage.removeItem(`avenize:goods-receipt:${receivingPO.id}`)
      } catch {
        // The receipt is already committed; session storage is only a retry aid.
      }
      setShowReceiveModal(false)
      setReceiptIdempotencyKey(null)
      showToast(`Goods receipt recorded. Purchase order status: ${result.purchase_order_status}.`, 'success')
      await fetchAll()
    } catch (error) {
      console.error('Error recording receipt:', error)
      const message = (error as { message?: string })?.message
      showToast(message || 'Could not record the goods receipt. No receipt was confirmed.', 'error')
    } finally {
      setReceivingBusy(false)
    }
  }

  function remove(po: PurchaseOrder) {
    if (!businessId || !activeStaffId) return
    if (po.status !== 'draft') {
      showToast('Only draft purchase orders can be deleted.', 'error')
      return
    }
    setPendingDelete(po)
  }

  async function confirmDelete() {
    if (!businessId || !activeStaffId || !pendingDelete) return
    setDeleteBusy(true)
    const { error } = await supabase.from('purchase_orders').delete().eq('id', pendingDelete.id).eq('business_id', businessId)
    if (error) {
      showToast('Could not delete the purchase order. It may be referenced or your access may have changed.', 'error')
      setDeleteBusy(false)
      return
    }
    setPendingDelete(null)
    showToast('Draft purchase order deleted.', 'success')
    setDeleteBusy(false)
    await fetchAll()
  }

  const filtered = orders.filter(po =>
    (statusFilter === 'all' || po.status === statusFilter) &&
    (po.po_number.toLowerCase().includes(searchQuery.toLowerCase()) ||
     po.vendor_name?.toLowerCase().includes(searchQuery.toLowerCase()))
  )

  if (loading) return <div className="p-6"><AvenizeState kind="loading" title="Loading purchase orders" description="Checking orders, suppliers and product records." /></div>
  if (loadError && orders.length === 0) return <div className="p-6"><AvenizeState kind="error" title="Purchase orders are unavailable" description={loadError} action={{ label: 'Try again', onClick: () => void fetchAll() }} /></div>

  return (
    <div className="p-6">
      {loadError && <AvenizeState kind="partial" compact title="Purchase-order data may be out of date" description={loadError} action={{ label: 'Retry', onClick: () => void fetchAll() }} />}
      {workspaceStaffError && <p role="status" className="mb-4 rounded-xl border border-[var(--av-border)] px-4 py-3 text-sm text-[var(--av-text-secondary)]">{workspaceStaffError}</p>}
      <AvenizePageHeader title="Purchase Orders" description="Prepare purchase orders, record when they are sent externally, and track goods received.">
        <a
          href="/app/vendor-invoices"
          className="min-h-11 inline-flex items-center gap-2 rounded-xl border border-[var(--av-border)] px-4 py-2 text-sm font-medium text-[var(--av-text)] hover:bg-[var(--av-surface-2)] transition"
        >
          <FileText size={17} /> Vendor invoices
        </a>
        <button
          onClick={openCreate} disabled={workspaceStaffLoading || !activeStaffId}
          title={workspaceStaffError ?? (!activeStaffId ? 'An employee profile in this workspace is required for purchasing actions.' : undefined)}
          className="min-h-11 flex items-center gap-2 px-4 py-2 bg-[var(--av-primary)] text-[var(--av-on-primary)] rounded-xl font-medium hover:bg-[var(--av-primary-hover)] transition disabled:opacity-50 disabled:cursor-not-allowed"
        >
          <Plus size={18} />
          New PO
        </button>
      </AvenizePageHeader>

      {orders.length === 0 ? (
        <EmptyState
          icon={FileText}
          title="No purchase orders yet"
          description="Create a PO to order goods from a vendor — status and stock update automatically"
          action={activeStaffId ? { label: 'New PO', onClick: openCreate } : undefined}
          gamified
          hint="A purchase order is how you control what you buy. Your first PO kick-starts the receive → stock → pay loop."
          tip="Pick a vendor, add line items from your product catalog, and Avenize tracks the rest."
        />
      ) : (
        <>
          <div className="bg-[var(--av-surface-elevated)] rounded-xl p-4 shadow-sm mb-6 flex gap-3">
            <div className="flex-1 relative">
              <Search size={18} className="absolute left-3 top-1/2 -translate-y-1/2 text-[var(--av-text-muted)]" />
              <input
                type="text"
                placeholder="Search by PO number or vendor..."
                value={searchQuery}
                onChange={(e) => setSearchQuery(e.target.value)}
                className="w-full pl-10 pr-4 py-2 bg-[var(--av-surface-2)] rounded-xl border-0 focus:ring-2 focus:ring-[var(--av-primary)] transition"
              />
            </div>
            <select
              value={statusFilter}
              onChange={(e) => setStatusFilter(e.target.value)}
              className="px-4 py-2 bg-[var(--av-surface-2)] rounded-xl border-0 focus:ring-2 focus:ring-[var(--av-primary)] transition"
            >
              <option value="all">All statuses</option>
              {PO_STATUSES.map(s => <option key={s.value} value={s.value}>{s.label}</option>)}
            </select>
          </div>

          {filtered.length === 0 ? (
            <div className="rounded-2xl border border-[var(--av-border)] bg-[var(--av-surface-elevated)] p-8 text-center">
              <FileText size={28} className="mx-auto mb-3 text-[var(--av-text-muted)]" />
              <h3 className="font-semibold text-[var(--av-text)]">No purchase orders match these filters</h3>
              <p className="mt-1 text-sm text-[var(--av-text-secondary)]">Try another search term or show all statuses.</p>
              <button type="button" onClick={() => { setSearchQuery(''); setStatusFilter('all') }} className="mt-4 rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm font-medium text-[var(--av-primary)] hover:bg-[var(--av-surface-2)]">
                Clear filters
              </button>
            </div>
          ) : (
          <div className="space-y-3">
            {filtered.map(po => {
              const status = PO_STATUSES.find(s => s.value === po.status)
              const isExpanded = expandedId === po.id
              const canReceive = ['sent', 'acknowledged', 'partially_received'].includes(po.status)
              return (
                <div key={po.id} className="bg-[var(--av-surface-elevated)] rounded-xl shadow-sm overflow-hidden">
                  <div
                    className="flex items-center gap-4 p-4 cursor-pointer hover:bg-[var(--av-surface-2)]/50 transition"
                    onClick={() => setExpandedId(isExpanded ? null : po.id)}
                  >
                    {isExpanded ? <ChevronDown size={18} className="text-[var(--av-text-muted)]" /> : <ChevronRight size={18} className="text-[var(--av-text-muted)]" />}
                    <div className="flex-1">
                      <div className="flex items-center gap-3">
                        <span className="font-medium text-[var(--av-text)]">{po.po_number}</span>
                        <span className="px-2 py-0.5 rounded-lg text-xs font-medium" style={{ background: (status?.color || '#999') + '1A', color: status?.color }}>
                          {status?.label || po.status}
                        </span>
                      </div>
                      <p className="text-sm text-[var(--av-text-secondary)]">{po.vendor_name} · {formatDate(new Date(po.created_at))}</p>
                    </div>
                    <div className="text-right">
                      <p className="font-bold text-[var(--av-text)]">{fmtMoney(po.total_amount, po.currency)}</p>
                      {po.lines_total! > 0 && (
                        <p className="text-xs text-[var(--av-text-muted)]">{po.lines_received}/{po.lines_total} lines received</p>
                      )}
                    </div>
                  </div>

                  {isExpanded && (
                    <div className="border-t border-[var(--av-border)] p-4 bg-[var(--av-surface-2)]">
                      {po.lines && po.lines.length > 0 && (
                        <table className="w-full mb-4 text-sm">
                          <thead>
                            <tr className="text-left text-xs text-[var(--av-text-muted)] uppercase">
                              <th className="pb-2">Item</th>
                              <th className="pb-2 text-right">Qty</th>
                              <th className="pb-2 text-right">Unit Price</th>
                              <th className="pb-2 text-right">Received</th>
                              <th className="pb-2 text-right">Total</th>
                            </tr>
                          </thead>
                          <tbody>
                            {po.lines.map((l, i) => (
                              <tr key={i} className="border-t border-[var(--av-border)]">
                                <td className="py-2">{l.description}</td>
                                <td className="py-2 text-right">{l.quantity}</td>
                                <td className="py-2 text-right">{fmtMoney(Number(l.unit_price), po.currency)}</td>
                                <td className="py-2 text-right">
                                  {Number(l.received_quantity) || 0}
                                  {Number(l.received_quantity) >= Number(l.quantity) && <CheckCircle2 size={12} className="inline ml-1 text-[var(--av-success)]" />}
                                </td>
                                <td className="py-2 text-right font-medium">{fmtMoney(Number(l.quantity) * Number(l.unit_price), po.currency)}</td>
                              </tr>
                            ))}
                          </tbody>
                        </table>
                      )}
                      {po.notes && <p className="text-sm text-[var(--av-text-secondary)] mb-3">Notes: {po.notes}</p>}
                      <div className="flex gap-2">
                        {po.status === 'draft' && (
                          <button onClick={() => advanceStatus(po, 'sent')} className="flex items-center gap-1 px-3 py-1.5 bg-[var(--av-primary)] text-white rounded-lg text-sm font-medium hover:bg-[var(--av-primary-hover)] transition">
                            <Truck size={14} /> Record as sent
                          </button>
                        )}
                        {canReceive && (
                          <button onClick={() => openReceive(po)} className="flex items-center gap-1 px-3 py-1.5 bg-[var(--av-success)] text-white rounded-lg text-sm font-medium hover:opacity-90 transition">
                            <Package size={14} /> Record Receipt
                          </button>
                        )}
                        {po.status === 'received' && (
                          <button onClick={() => advanceStatus(po, 'closed')} className="flex items-center gap-1 px-3 py-1.5 border border-[var(--av-border)] rounded-lg text-sm font-medium hover:bg-[var(--av-surface-2)] transition">
                            Close PO
                          </button>
                        )}
                        {po.status === 'draft' && (
                          <>
                            <button onClick={() => openEdit(po)} className="flex items-center gap-1 px-3 py-1.5 border border-[var(--av-border)] rounded-lg text-sm font-medium hover:bg-[var(--av-surface-2)] transition">
                              <Edit size={14} /> Edit
                            </button>
                            <button onClick={() => remove(po)} className="flex items-center gap-1 px-3 py-1.5 border border-[var(--av-danger)]/30 text-[var(--av-danger)] rounded-lg text-sm font-medium hover:bg-[var(--av-danger-soft)] transition">
                              <Trash2 size={14} /> Delete
                            </button>
                          </>
                        )}
                      </div>
                    </div>
                  )}
                </div>
              )
            })}
          </div>
          )}
        </>
      )}

      {/* PO create/edit modal */}
      <Modal isOpen={showModal} onClose={() => { if (!savingPO) setShowModal(false) }} title={editing ? `Edit ${editing.po_number}` : 'New Purchase Order'} size="lg"
        footer={
          <div className="px-6 pb-5">
            <AvenizeActionFooter
              secondary={{ label: 'Cancel', onClick: () => setShowModal(false), disabled: savingPO }}
              primary={{ label: savingPO ? 'Saving…' : editing ? 'Save Changes' : 'Create Draft PO', type: 'submit', form: 'form-showModal', disabled: savingPO, loading: savingPO }}
            />
          </div>
        }
      >

        <form id="form-showModal" onSubmit={handleSubmit} className="p-6 space-y-4">
          <div className="grid grid-cols-2 gap-4">
            <div>
              <label className="block text-sm font-medium mb-1">Vendor *</label>
              <select
                required
                value={form.vendor_id}
                onChange={(e) => setForm({ ...form, vendor_id: e.target.value })}
                className="w-full px-4 py-2 rounded-xl border border-[var(--av-border)] focus:ring-2 focus:ring-[var(--av-primary)] transition bg-[var(--av-surface-elevated)]"
              >
                <option value="">Select a vendor...</option>
                {vendors.map(v => <option key={v.id} value={v.id}>{v.name}{v.payment_terms ? ` (${v.payment_terms})` : ''}</option>)}
              </select>
              {vendors.length === 0 && <p className="text-xs text-[var(--av-danger)] mt-1">No vendors yet — add one in Vendors.</p>}
            </div>
            <div>
              <label className="block text-sm font-medium mb-1">Expected Date</label>
              <input
                type="date"
                value={form.expected_date}
                onChange={(e) => setForm({ ...form, expected_date: e.target.value })}
                className="w-full px-4 py-2 rounded-xl border border-[var(--av-border)] focus:ring-2 focus:ring-[var(--av-primary)] transition"
              />
            </div>
          </div>

          <div>
            <div className="flex items-center justify-between mb-2">
              <label className="text-sm font-medium">Line Items</label>
              <button type="button" onClick={addLine} className="text-sm text-[var(--av-primary)] font-medium hover:underline flex items-center gap-1">
                <Plus size={14} /> Add Line
              </button>
            </div>
            <div className="space-y-2">
              {form.lines.map((line, idx) => (
                <div key={idx} className="flex gap-2 items-start">
                  <select
                    value={line.product_id}
                    onChange={(e) => updateLine(idx, 'product_id', e.target.value)}
                    className="w-40 px-2 py-2 rounded-lg border border-[var(--av-border)] text-sm bg-[var(--av-surface-elevated)]"
                  >
                    <option value="">Custom item</option>
                    {products.map(p => <option key={p.id} value={p.id}>{p.name}</option>)}
                  </select>
                  <input
                    type="text"
                    placeholder="Description"
                    required
                    value={line.description}
                    onChange={(e) => updateLine(idx, 'description', e.target.value)}
                    className="flex-1 px-3 py-2 rounded-lg border border-[var(--av-border)] text-sm"
                  />
                  <input
                    type="number"
                    placeholder="Qty"
                    required
                    min="0.001"
                    step="any"
                    value={line.quantity}
                    onChange={(e) => updateLine(idx, 'quantity', e.target.value)}
                    className="w-20 px-2 py-2 rounded-lg border border-[var(--av-border)] text-sm text-right"
                  />
                  <input
                    type="number"
                    placeholder="Unit price"
                    required
                    min="0"
                    step="0.01"
                    value={line.unit_price}
                    onChange={(e) => updateLine(idx, 'unit_price', e.target.value)}
                    className="w-28 px-2 py-2 rounded-lg border border-[var(--av-border)] text-sm text-right"
                  />
                  <span className="w-28 text-right text-sm font-medium py-2">
                    {fmtMoney(Number(line.quantity) * Number(line.unit_price))}
                  </span>
                  {form.lines.length > 1 && (
                    <button type="button" onClick={() => removeLine(idx)} className="p-2 hover:bg-[var(--av-danger-soft)] rounded-lg transition">
                      <X size={16} className="text-[var(--av-danger)]" />
                    </button>
                  )}
                </div>
              ))}
            </div>
            <div className="flex justify-end mt-3 text-right">
              <div>
                <p className="text-xs text-[var(--av-text-muted)]">Total</p>
                <p className="text-lg font-bold text-[var(--av-text)]">
                  {fmtMoney(form.lines.reduce((sum, l) => sum + Number(l.quantity) * Number(l.unit_price), 0))}
                </p>
              </div>
            </div>
          </div>

          <div>
            <label className="block text-sm font-medium mb-1">Notes</label>
            <textarea
              rows={2}
              value={form.notes}
              onChange={(e) => setForm({ ...form, notes: e.target.value })}
              className="w-full px-4 py-2 rounded-xl border border-[var(--av-border)] focus:ring-2 focus:ring-[var(--av-primary)] transition"
              placeholder="Delivery instructions, etc."
            />
          </div>

          
        </form>
      </Modal>

      {/* Goods receipt modal */}
      <Modal isOpen={showReceiveModal} onClose={() => { if (!receivingBusy) { setShowReceiveModal(false); setReceiptIdempotencyKey(null) } }} title={`Record Receipt — ${receivingPO?.po_number}`} size="md"
        footer={
          <div className="px-6 pb-5">
            <AvenizeActionFooter
              secondary={{ label: 'Cancel', onClick: () => { setShowReceiveModal(false); setReceiptIdempotencyKey(null) }, disabled: receivingBusy }}
              primary={{ label: receivingBusy ? 'Recording…' : 'Record Receipt', type: 'submit', form: 'form-showReceiveModal', disabled: receivingBusy, loading: receivingBusy }}
            />
          </div>
        }
      >

        <form id="form-showReceiveModal" onSubmit={handleReceiveSubmit} className="p-6 space-y-4">
          <p className="text-sm text-[var(--av-text-secondary)]">Enter the quantity received for each line. Stock and PO status update automatically.</p>
          <div className="space-y-2">
            {receiveLines.map((l, idx) => (
              <div key={l.id} className="flex items-center gap-3 p-2 rounded-lg bg-[var(--av-surface-2)]">
                <div className="flex-1">
                  <p className="text-sm font-medium text-[var(--av-text)]">{l.description}</p>
                  <p className="text-xs text-[var(--av-text-muted)]">Ordered: {l.ordered} · Already received: {l.received}</p>
                </div>
                <input
                  type="number"
                  min="0"
                  max={l.ordered - l.received > 0 ? l.ordered - l.received : undefined}
                  step="any"
                  placeholder="0"
                  value={l.receiving}
                  onChange={(e) => setReceiveLines(prev => prev.map((x, i) => i === idx ? { ...x, receiving: e.target.value } : x))}
                  className="w-24 px-2 py-2 rounded-lg border border-[var(--av-border)] text-sm text-right"
                />
              </div>
            ))}
          </div>
          
        </form>
      </Modal>

      <Modal isOpen={Boolean(pendingTransition)} onClose={() => { if (!statusBusy) setPendingTransition(null) }} title={pendingTransition?.newStatus === 'sent' ? 'Confirm external sending' : 'Close purchase order'} size="md">
        <div className="space-y-4 p-6">
          <p className="text-sm text-[var(--av-text-secondary)]">
            {pendingTransition?.newStatus === 'sent'
              ? 'Have you already sent this purchase order to the vendor outside Avenize? Confirming records the status only; Avenize will not send an email or PDF.'
              : `Close purchase order ${pendingTransition?.po.po_number || ''}? This is only allowed after all ordered quantities have been received.`}
          </p>
          <div className="flex justify-end gap-2">
            <button type="button" onClick={() => setPendingTransition(null)} disabled={statusBusy} className="rounded-lg border border-[var(--av-border)] px-4 py-2 text-sm">Cancel</button>
            <button type="button" onClick={() => void confirmAdvanceStatus()} disabled={statusBusy} className="rounded-lg bg-[var(--av-primary)] px-4 py-2 text-sm font-medium text-[var(--av-on-primary)] disabled:opacity-50">{statusBusy ? 'Saving…' : pendingTransition?.newStatus === 'sent' ? 'Record as sent' : 'Close purchase order'}</button>
          </div>
        </div>
      </Modal>

      <Modal isOpen={Boolean(pendingDelete)} onClose={() => { if (!deleteBusy) setPendingDelete(null) }} title="Delete draft purchase order" size="md">
        <div className="space-y-4 p-6">
          <p className="text-sm text-[var(--av-text-secondary)]">Delete draft {pendingDelete?.po_number || 'purchase order'}? This permanently removes the draft and its lines. Only draft orders can be deleted.</p>
          <div className="flex justify-end gap-2">
            <button type="button" onClick={() => setPendingDelete(null)} disabled={deleteBusy} className="rounded-lg border border-[var(--av-border)] px-4 py-2 text-sm">Keep draft</button>
            <button type="button" onClick={() => void confirmDelete()} disabled={deleteBusy} className="rounded-lg bg-[var(--av-danger)] px-4 py-2 text-sm font-medium text-white disabled:opacity-50">{deleteBusy ? 'Deleting…' : 'Delete draft'}</button>
          </div>
        </div>
      </Modal>
    </div>
  )
}
