import { useCallback, useEffect, useState } from 'react'
import { FileCheck2, Plus, RefreshCw, Scale, AlertTriangle } from 'lucide-react'
import { useAuth } from '../lib/AuthContext'
import { supabase } from '../lib/supabase'
import { useToast } from '../components/Toast'
import { formatCurrency, formatDate } from '../lib/format'
import { AvenizePageHeader } from '../components/AvenizePageHeader'
import Modal from '../components/Modal'
import AvenizeState from '../components/AvenizeState'

interface PurchaseOrderOption {
  id: string
  po_number: string
  status: string
  total_amount: number
  currency: string
  vendor_id: string
  vendor_name: string
}
interface VendorInvoice {
  id: string
  po_id: string | null
  vendor_id: string
  invoice_number: string | null
  amount: number
  currency: string
  status: 'pending_match' | 'matched' | 'disputed' | 'paid' | 'voided'
  matched_at: string | null
  dispute_reason: string | null
  invoice_date: string | null
  due_date: string | null
  created_at: string
  vendor?: { name: string } | null
  purchase_order?: { po_number: string; status: string } | null
}

const money = (amount: number, currency: string) =>
  formatCurrency(amount, currency, { maximumFractionDigits: 2 })

const statusLabel: Record<string, string> = {
  pending_match: 'Awaiting match',
  matched: 'Matched · awaiting payment workflow',
  disputed: 'Disputed',
  paid: 'Marked paid · unverified',
  voided: 'Voided',
}

export default function VendorInvoices() {
  const { staff } = useAuth()
  const { showToast } = useToast()
  const [invoices, setInvoices] = useState<VendorInvoice[]>([])
  const [purchaseOrders, setPurchaseOrders] = useState<PurchaseOrderOption[]>([])
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState<string | null>(null)
  const [showForm, setShowForm] = useState(false)
  const [saving, setSaving] = useState(false)
  const [workingId, setWorkingId] = useState<string | null>(null)
  const [disputeTarget, setDisputeTarget] = useState<VendorInvoice | null>(null)
  const [disputeReason, setDisputeReason] = useState('')
  const [form, setForm] = useState({
    po_id: '',
    invoice_number: '',
    amount: '',
    currency: 'NGN',
    invoice_date: new Date().toISOString().slice(0, 10),
    due_date: '',
    notes: '',
  })

  const canMatch = ['owner', 'admin', 'manager'].includes(staff?.role || '')
  const canManageInvoices = canMatch

  const load = useCallback(async () => {
    if (!staff?.business_id) {
      setError('Choose a business workspace to view vendor invoices.')
      setLoading(false)
      return
    }
    setLoading(true)
    setError(null)
    const [invoiceResult, poResult] = await Promise.all([
      supabase.from('vendor_invoices')
        .select('*, vendor:vendors(name), purchase_order:purchase_orders(po_number, status)')
        .eq('business_id', staff.business_id)
        .order('created_at', { ascending: false }),
      supabase.from('purchase_orders')
        .select('id, po_number, status, total_amount, currency, vendor_id, vendor:vendors(name)')
        .eq('business_id', staff.business_id)
        .in('status', ['partially_received', 'received'])
        .order('created_at', { ascending: false }),
    ])
    if (invoiceResult.error || poResult.error) {
      console.error('Vendor invoice workspace load failed:', { invoices: invoiceResult.error, purchaseOrders: poResult.error })
      setError('Vendor invoice data could not be loaded. Existing records have been preserved.')
      setLoading(false)
      return
    }
    setInvoices((invoiceResult.data || []) as unknown as VendorInvoice[])
    setPurchaseOrders((poResult.data || []).map((po: any) => ({
      id: po.id,
      po_number: po.po_number,
      status: po.status,
      total_amount: Number(po.total_amount) || 0,
      currency: po.currency || 'NGN',
      vendor_id: po.vendor_id,
      vendor_name: po.vendor?.name || 'Vendor',
    })))
    setLoading(false)
  }, [staff?.business_id])

  useEffect(() => { void load() }, [load])

  function choosePO(poId: string) {
    const po = purchaseOrders.find(item => item.id === poId)
    setForm(current => ({ ...current, po_id: poId, currency: po?.currency || current.currency }))
  }

  async function createInvoice() {
    if (!form.po_id || !form.invoice_number.trim() || !(Number(form.amount) > 0)) {
      showToast('Select a purchase order and enter an invoice number and positive amount.', 'error')
      return
    }
    setSaving(true)
    try {
      const { data, error: rpcError } = await supabase.rpc('record_vendor_invoice', {
        p_po_id: form.po_id,
        p_invoice_number: form.invoice_number.trim(),
        p_amount: Number(form.amount),
        p_currency: form.currency,
        p_invoice_date: form.invoice_date || null,
        p_due_date: form.due_date || null,
        p_notes: form.notes.trim() || null,
      })
      if (rpcError) throw rpcError
      if (!data) throw new Error('The server did not confirm the vendor invoice.')
      showToast('Vendor invoice recorded. It still needs a three-way match.', 'success')
      setShowForm(false)
      setForm({
        po_id: '', invoice_number: '', amount: '', currency: 'NGN',
        invoice_date: new Date().toISOString().slice(0, 10), due_date: '', notes: '',
      })
      await load()
    } catch (e) {
      showToast(e instanceof Error ? e.message : 'Could not record vendor invoice.', 'error')
    } finally {
      setSaving(false)
    }
  }

  async function matchInvoice(invoice: VendorInvoice) {
    setWorkingId(invoice.id)
    try {
      const { data, error: rpcError } = await supabase.rpc('match_vendor_invoice', { p_invoice_id: invoice.id })
      if (rpcError) throw rpcError
      const result = Array.isArray(data) ? data[0] : data
      if (!result || result.status !== 'matched') throw new Error('The match was not confirmed by the server.')
      showToast(`Three-way match passed. Received value: ${money(Number(result.received_value), invoice.currency)}.`, 'success')
      await load()
    } catch (e) {
      showToast(e instanceof Error ? e.message : 'Three-way match failed. The invoice remains unchanged.', 'error')
    } finally {
      setWorkingId(null)
    }
  }

  async function disputeInvoice() {
    if (!disputeTarget) return
    const reason = disputeReason.trim()
    if (reason.length < 8 || reason.length > 1000) {
      showToast('Enter a dispute reason between 8 and 1,000 characters.', 'error')
      return
    }
    setWorkingId(disputeTarget.id)
    try {
      const { data, error: rpcError } = await supabase.rpc('dispute_vendor_invoice', {
        p_invoice_id: disputeTarget.id,
        p_reason: reason,
      })
      if (rpcError) throw rpcError
      if (data !== disputeTarget.id) throw new Error('The dispute was not confirmed by the server.')
      showToast('Invoice disputed. The reason has been recorded.', 'success')
      setDisputeTarget(null)
      setDisputeReason('')
      await load()
    } catch (e) {
      showToast(e instanceof Error ? e.message : 'Could not dispute the invoice.', 'error')
    } finally {
      setWorkingId(null)
    }
  }

  return (
    <div className="p-6 space-y-5">
      {error && <AvenizeState kind="partial" compact title="Vendor invoice data unavailable" description={error} action={{ label: 'Retry', onClick: () => void load() }} />}
      <AvenizePageHeader
        title="Vendor invoices"
        description="Match vendor charges against the purchase order and goods actually received before releasing them to a payment workflow."
      >
        {canManageInvoices && <button
          onClick={() => setShowForm(value => !value)}
          disabled={purchaseOrders.length === 0}
          className="min-h-11 inline-flex items-center gap-2 rounded-xl bg-[var(--av-primary)] px-4 py-2 font-medium text-[var(--av-on-primary)] disabled:cursor-not-allowed disabled:opacity-50"
        >
          <Plus size={17} /> Record invoice
        </button>}
      </AvenizePageHeader>
      {!canManageInvoices && <p className="rounded-xl border border-[var(--av-border)] bg-[var(--av-surface-2)] px-4 py-3 text-sm text-[var(--av-text-secondary)]">Vendor invoices contain sensitive financial details. Recording, viewing and matching invoices is limited to owners, admins and managers.</p>}

      {showForm && canManageInvoices && (
        <section className="rounded-2xl border border-[var(--av-border)] bg-[var(--av-surface-elevated)] p-5 space-y-4">
          <div>
            <h2 className="font-semibold text-[var(--av-text)]">Record a vendor invoice</h2>
            <p className="mt-1 text-sm text-[var(--av-text-secondary)]">Only purchase orders with recorded goods receipts are eligible. Recording an invoice does not approve or pay it.</p>
          </div>
          <div className="grid gap-3 md:grid-cols-2">
            <label className="space-y-1 text-sm">
              <span className="text-[var(--av-text-secondary)]">Received purchase order</span>
              <select value={form.po_id} onChange={e => choosePO(e.target.value)} className="w-full rounded-lg border border-[var(--av-border)] bg-[var(--av-surface)] p-3 text-[var(--av-text)]">
                <option value="">Choose a PO</option>
                {purchaseOrders.map(po => <option key={po.id} value={po.id}>{po.po_number} · {po.vendor_name} · {po.status}</option>)}
              </select>
            </label>
            <label className="space-y-1 text-sm">
              <span className="text-[var(--av-text-secondary)]">Vendor invoice number</span>
              <input value={form.invoice_number} onChange={e => setForm(current => ({ ...current, invoice_number: e.target.value }))} placeholder="e.g. INV-2026-001" className="w-full rounded-lg border border-[var(--av-border)] bg-[var(--av-surface)] p-3 text-[var(--av-text)]" />
            </label>
            <label className="space-y-1 text-sm">
              <span className="text-[var(--av-text-secondary)]">Invoice amount</span>
              <input type="number" min="0.01" step="0.01" value={form.amount} onChange={e => setForm(current => ({ ...current, amount: e.target.value }))} placeholder="0.00" className="w-full rounded-lg border border-[var(--av-border)] bg-[var(--av-surface)] p-3 text-[var(--av-text)]" />
            </label>
            <label className="space-y-1 text-sm">
              <span className="text-[var(--av-text-secondary)]">Currency</span>
              <input value={form.currency} onChange={e => setForm(current => ({ ...current, currency: e.target.value.toUpperCase() }))} maxLength={3} className="w-full rounded-lg border border-[var(--av-border)] bg-[var(--av-surface)] p-3 text-[var(--av-text)]" />
            </label>
            <label className="space-y-1 text-sm">
              <span className="text-[var(--av-text-secondary)]">Invoice date</span>
              <input type="date" value={form.invoice_date} onChange={e => setForm(current => ({ ...current, invoice_date: e.target.value }))} className="w-full rounded-lg border border-[var(--av-border)] bg-[var(--av-surface)] p-3 text-[var(--av-text)]" />
            </label>
            <label className="space-y-1 text-sm">
              <span className="text-[var(--av-text-secondary)]">Due date (optional)</span>
              <input type="date" value={form.due_date} onChange={e => setForm(current => ({ ...current, due_date: e.target.value }))} className="w-full rounded-lg border border-[var(--av-border)] bg-[var(--av-surface)] p-3 text-[var(--av-text)]" />
            </label>
          </div>
          <textarea value={form.notes} onChange={e => setForm(current => ({ ...current, notes: e.target.value }))} placeholder="Notes or reference (optional)" rows={2} className="w-full rounded-lg border border-[var(--av-border)] bg-[var(--av-surface)] p-3 text-sm text-[var(--av-text)]" />
          <div className="flex justify-end gap-2">
            <button onClick={() => setShowForm(false)} className="rounded-lg border border-[var(--av-border)] px-4 py-2 text-sm">Cancel</button>
            <button onClick={() => void createInvoice()} disabled={saving} className="rounded-lg bg-[var(--av-primary)] px-4 py-2 text-sm font-medium text-[var(--av-on-primary)] disabled:opacity-50">{saving ? 'Saving…' : 'Record invoice'}</button>
          </div>
        </section>
      )}

      {!loading && !error && invoices.length === 0 && (
        <div className="rounded-2xl border border-dashed border-[var(--av-border)] bg-[var(--av-surface-elevated)] p-8 text-center">
          <FileCheck2 size={30} className="mx-auto text-[var(--av-primary)]" />
          <h2 className="mt-3 font-semibold text-[var(--av-text)]">{canMatch ? "No vendor invoices recorded" : "Vendor invoices are finance-restricted"}</h2>
          <p className="mt-1 text-sm text-[var(--av-text-secondary)]">{canMatch ? "Once goods arrive and a supplier sends an invoice, record it here and run the three-way match." : "Invoice amounts, supplier references and dispute details are visible only to owners, admins and managers. Ask your finance lead to review supplier invoices."}</p>
        </div>
      )}

      {loading && <div className="rounded-xl bg-[var(--av-surface-elevated)] p-8 text-center text-sm text-[var(--av-text-secondary)]"><RefreshCw className="mx-auto mb-2 animate-spin" size={18} />Loading vendor invoices…</div>}

      {!loading && invoices.length > 0 && (
        <div className="space-y-3">
          {invoices.map(invoice => (
            <article key={invoice.id} className="rounded-2xl border border-[var(--av-border)] bg-[var(--av-surface-elevated)] p-4">
              <div className="flex flex-wrap items-start justify-between gap-3">
                <div>
                  <div className="flex items-center gap-2 font-semibold text-[var(--av-text)]">
                    <FileCheck2 size={17} className="text-[var(--av-primary)]" />
                    {invoice.invoice_number || 'Unnumbered invoice'}
                  </div>
                  <p className="mt-1 text-sm text-[var(--av-text-secondary)]">{invoice.vendor?.name || 'Vendor'} · {invoice.purchase_order?.po_number || 'No PO'} · {invoice.invoice_date ? formatDate(invoice.invoice_date) : formatDate(invoice.created_at)}</p>
                </div>
                <div className="text-right">
                  <div className="font-bold tabular-nums text-[var(--av-text)]">{money(Number(invoice.amount), invoice.currency)}</div>
                  <span className="text-xs text-[var(--av-text-secondary)]">{statusLabel[invoice.status] || invoice.status}</span>
                </div>
              </div>
              {invoice.dispute_reason && <p className="mt-3 rounded-lg bg-[var(--av-danger)]/10 p-3 text-sm text-[var(--av-danger)]">Dispute: {invoice.dispute_reason}</p>}
              {invoice.status === 'pending_match' && (
                <div className="mt-4 flex flex-wrap gap-2 border-t border-[var(--av-border)] pt-3">
                  {canMatch ? (
                    <>
                      <button onClick={() => void matchInvoice(invoice)} disabled={workingId === invoice.id} className="inline-flex items-center gap-2 rounded-lg bg-[var(--av-primary)] px-3 py-2 text-sm font-medium text-[var(--av-on-primary)] disabled:opacity-50">
                        <Scale size={15} /> {workingId === invoice.id ? 'Checking…' : 'Run three-way match'}
                      </button>
                      <button onClick={() => { setDisputeTarget(invoice); setDisputeReason('') }} disabled={workingId === invoice.id} className="inline-flex items-center gap-2 rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm text-[var(--av-text)] disabled:opacity-50">
                        <AlertTriangle size={15} /> Dispute
                      </button>
                    </>
                  ) : <p className="text-xs text-[var(--av-text-secondary)]">An owner, admin or manager must perform the match or dispute decision.</p>}
                </div>
              )}
              {invoice.status === 'matched' && <p className="mt-3 text-xs text-[var(--av-success)]">The PO, received quantities and invoice amount agree. Payment has not been initiated or confirmed.</p>}
            </article>
          ))}
        </div>
      )}
      <Modal isOpen={Boolean(disputeTarget)} onClose={() => { if (!workingId) { setDisputeTarget(null); setDisputeReason('') } }} title="Dispute vendor invoice" size="md">
        <form onSubmit={e => { e.preventDefault(); void disputeInvoice() }} className="space-y-4 p-6">
          <div>
            <p className="text-sm text-[var(--av-text-secondary)]">Explain why the supplier invoice does not agree with the purchase order or recorded goods received.</p>
            {disputeTarget && <p className="mt-2 text-sm font-medium text-[var(--av-text)]">{disputeTarget.invoice_number || 'Unnumbered invoice'} · {money(Number(disputeTarget.amount), disputeTarget.currency)}</p>}
          </div>
          <label className="block space-y-1 text-sm">
            <span className="font-medium text-[var(--av-text)]">Dispute reason</span>
            <textarea value={disputeReason} onChange={e => setDisputeReason(e.target.value)} minLength={8} maxLength={1000} required rows={4} placeholder="Describe the quantity, price or document discrepancy…" className="w-full rounded-lg border border-[var(--av-border)] bg-[var(--av-surface)] p-3 text-[var(--av-text)]" />
            <span className="text-xs text-[var(--av-text-muted)]">8–1,000 characters. This reason is retained with the invoice.</span>
          </label>
          <div className="flex justify-end gap-2">
            <button type="button" onClick={() => { setDisputeTarget(null); setDisputeReason('') }} disabled={Boolean(workingId)} className="rounded-lg border border-[var(--av-border)] px-4 py-2 text-sm">Cancel</button>
            <button type="submit" disabled={Boolean(workingId) || disputeReason.trim().length < 8} className="rounded-lg bg-[var(--av-danger)] px-4 py-2 text-sm font-medium text-white disabled:opacity-50">{workingId === disputeTarget?.id ? 'Recording…' : 'Record dispute'}</button>
          </div>
        </form>
      </Modal>

    </div>
  )
}
