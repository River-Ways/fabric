import { formatDate, formatNumber, formatCurrency } from '../lib/format'
import { AvenizePageHeader } from '../components/AvenizePageHeader'
import { formatCurrency as formatCurrencyLocale } from '../lib/format'
import { useState, useEffect, useRef } from 'react'
import { FileText, Send, Check, X, Plus, Trash2, Download } from 'lucide-react'
import { useToast } from '../components/Toast'
import { useAuth } from '../lib/AuthContext'
import { useBusiness } from '../lib/BusinessContext'
import { supabase } from '../lib/supabase'
import { logUsageEvent } from '../lib/useUsageTracking'
import { generateQuotePDF } from '../lib/PDFGenerator'
import { AvenizeVisualCard } from '../components/ui/avenize-visual-cards'
import { AvenizeIcon } from '../components/ui/avenize-icon'

type Quote = {
  id: string
  quote_number: string
  deal_id?: string
  client_name: string
  client_email?: string
  client_address?: string
  title: string
  items: { description: string; quantity: number; unit_price: number; total: number }[]
  subtotal: number
  vat_amount: number
  total: number
  valid_until: string
  status: 'draft' | 'sent' | 'accepted' | 'rejected' | 'converted'
  created_at: string
}

export default function Quotes() {
  const { success, error } = useToast()
  const { staff } = useAuth()
  const { activeBusinessId } = useBusiness()
  const businessId = activeBusinessId ?? null
  const activeBusinessRef = useRef(businessId)
  activeBusinessRef.current = businessId
  const loadRequestId = useRef(0)
  const [activeStaffId, setActiveStaffId] = useState<string | null>(null)
  const [loading, setLoading] = useState(true)
  const [loadError, setLoadError] = useState<string | null>(null)
  const [quotes, setQuotes] = useState<Quote[]>([])
  const [deals, setDeals] = useState<any[]>([])
  const [showNewQuote, setShowNewQuote] = useState(false)
  const [convertingDeal, setConvertingDeal] = useState<string | null>(null)

  const [newQuote, setNewQuote] = useState({
    client_name: '',
    client_email: '',
    client_address: '',
    title: '',
    items: [{ description: '', quantity: 1, unit_price: 0, total: 0 }],
    valid_days: 30,
  })

  useEffect(() => {
    const requestId = ++loadRequestId.current
    setQuotes([]); setDeals([]); setActiveStaffId(null)
    setShowNewQuote(false); setConvertingDeal(null); setLoadError(null)
    if (!businessId) { setLoading(false); return }
    void loadData(businessId, requestId)
  }, [businessId])

  const loadData = async (targetBusinessId = businessId, requestId = loadRequestId.current) => {
    if (!targetBusinessId) return
    setLoading(true); setLoadError(null)
    try {
      const [{ data: dealsData, error: dealsError }, { data: quotesData, error: quotesError }, { data: staffData, error: staffError }] = await Promise.all([
        supabase.from('deals').select('*').eq('business_id', targetBusinessId).order('created_at', { ascending: false }),
        supabase.from('quotes').select('*').eq('business_id', targetBusinessId).order('created_at', { ascending: false }),
        supabase.from('staff').select('id, user_id').eq('business_id', targetBusinessId).eq('active', true),
      ])
      if (dealsError) throw dealsError
      if (quotesError) throw quotesError
      if (staffError) throw staffError
      if (requestId === loadRequestId.current && activeBusinessRef.current === targetBusinessId) {
        setDeals(dealsData || []); setQuotes((quotesData || []) as Quote[])
        setActiveStaffId(staffData?.find(member => member.user_id === staff?.user_id)?.id ?? null)
      }
    } catch (err) {
      console.error('Failed to load quotes:', err)
      if (requestId === loadRequestId.current && activeBusinessRef.current === targetBusinessId) {
        setLoadError('Could not load quotes. Please try again.')
        error('Could not load quotes. Please try again.')
      }
    } finally {
      if (requestId === loadRequestId.current && activeBusinessRef.current === targetBusinessId) setLoading(false)
    }
  }

  const persistQuote = async (id: string, updates: Partial<Quote>, targetBusinessId = businessId) => {
    if (!targetBusinessId || !quotes.some(quote => quote.id === id)) return false
    const { error: updErr, data } = await supabase.from('quotes').update(updates).eq('id', id).eq('business_id', targetBusinessId).select('id').maybeSingle()
    if (updErr) { console.error('Failed to update quote:', updErr); return false }
    return Boolean(data?.id)
  }

  const convertToInvoice = async (quote: Quote) => {
    const targetBusinessId = businessId
    const targetStaffId = activeStaffId
    if (!targetBusinessId || !targetStaffId || !quotes.some(item => item.id === quote.id)) {
      error('Choose a workspace with an active staff profile before converting this quote.')
      return
    }
    const invoiceNumber = `INV-${Date.now().toString().slice(-6)}`
    const { data: invoice, error: invErr } = await supabase
      .from('invoices')
      .insert({
        business_id: targetBusinessId,
        invoice_number: invoiceNumber,
        client_name: quote.client_name,
        client_email: quote.client_email,
        subtotal: quote.subtotal,
        tax: quote.vat_amount,
        total: quote.total,
        status: 'draft',
        due_date: quote.valid_until ? new Date(quote.valid_until).toISOString().split('T')[0] : null,
        deal_id: quote.deal_id || null,
      })
      .select()
      .single()
    if (invErr || !invoice) {
      error('Could not create the invoice.')
      return
    }
    if (quote.items && quote.items.length > 0) {
      const items = quote.items.map((it) => ({
        invoice_id: invoice.id,
        description: it.description,
        quantity: it.quantity,
        unit_price: it.unit_price,
        total: it.total,
      }))
      const { error: itemsErr } = await supabase.from('invoice_items').insert(items)
      if (itemsErr) console.error('Failed to insert invoice items:', itemsErr)
    }
    if (activeBusinessRef.current !== targetBusinessId) {
      success(`Invoice created in your previous workspace (${invoiceNumber}).`)
      return
    }
    const persisted = await persistQuote(quote.id, { status: 'converted' }, targetBusinessId)
    if (!persisted) {
      error('Invoice was created, but the quote status could not be updated. Review the invoice before retrying.')
      return
    }
    success(`Converted to invoice ${invoiceNumber}`)
    logUsageEvent({ businessId: targetBusinessId, staffId: targetStaffId, moduleKey: 'quotes', action: 'workflow_complete', context: { workflow: 'quote', milestone: 'converted' } })
    void loadData(targetBusinessId)
  }

  const convertDealToQuote = (deal: any) => {
    setConvertingDeal(deal.id)
    setNewQuote({
      client_name: deal.contact || deal.company || 'Customer',
      client_email: deal.email || '',
      client_address: '',
      title: deal.title,
      items: [{ description: deal.title, quantity: 1, unit_price: deal.value, total: deal.value }],
      valid_days: 30,
    })
    setShowNewQuote(true)
  }

  const createQuote = async () => {
    if (!newQuote.title.trim()) {
      error('Please enter a quote title')
      return
    }
    const targetBusinessId = businessId
    if (!targetBusinessId) {
      error('Choose a business workspace before creating a quote.')
      return
    }

    const subtotal = newQuote.items.reduce((sum, item) => sum + (item.unit_price * item.quantity), 0)
    const vat_amount = subtotal * 0.075
    const total = subtotal + vat_amount

    const quoteId = crypto.randomUUID()
    const quote: Quote = {
      id: quoteId,
      quote_number: `QT-${Date.now().toString().slice(-6)}`,
      deal_id: convertingDeal || undefined,
      client_name: newQuote.client_name,
      client_email: newQuote.client_email,
      client_address: newQuote.client_address,
      title: newQuote.title,
      items: newQuote.items.map(item => ({
        ...item,
        total: item.unit_price * item.quantity,
      })),
      subtotal,
      vat_amount,
      total,
      valid_until: new Date(Date.now() + newQuote.valid_days * 24 * 60 * 60 * 1000).toISOString(),
      status: 'draft',
      created_at: new Date().toISOString(),
    }

    const { error: insertErr } = await supabase.from('quotes').insert({
      id: quoteId,
      business_id: targetBusinessId,
      quote_number: quote.quote_number,
      deal_id: quote.deal_id || null,
      client_name: quote.client_name,
      client_email: quote.client_email || null,
      client_address: quote.client_address || null,
      title: quote.title,
      items: quote.items,
      subtotal,
      vat_amount,
      total,
      valid_until: quote.valid_until,
      status: 'draft',
    })

    if (insertErr) {
      error('Failed to create quote')
      return
    }
    if (activeBusinessRef.current === targetBusinessId) setQuotes(prev => [quote, ...prev])
    success('Quote created successfully')
    if (activeStaffId) logUsageEvent({ businessId: targetBusinessId, staffId: activeStaffId, moduleKey: 'quotes', action: 'workflow_start', context: { workflow: 'quote' } })
    setShowNewQuote(false)
    setConvertingDeal(null)
    setNewQuote({
      client_name: '', client_email: '', client_address: '', title: '',
      items: [{ description: '', quantity: 1, unit_price: 0, total: 0 }],
      valid_days: 30,
    })
  }

  const sendQuote = async (quoteId: string) => {
    const targetBusinessId = businessId
    if (!targetBusinessId || !await persistQuote(quoteId, { status: 'sent' }, targetBusinessId)) { error('Could not update this quote. Refresh and try again.'); return }
    if (activeBusinessRef.current === targetBusinessId) setQuotes(prev => prev.map(q => q.id === quoteId ? { ...q, status: 'sent' as const } : q))
    success('Quote marked as sent')
    if (activeStaffId) logUsageEvent({ businessId: targetBusinessId, staffId: activeStaffId, moduleKey: 'quotes', action: 'workflow_complete', context: { workflow: 'quote', milestone: 'sent' } })
  }

  const acceptQuote = async (quoteId: string) => {
    const targetBusinessId = businessId
    if (!targetBusinessId || !await persistQuote(quoteId, { status: 'accepted' }, targetBusinessId)) { error('Could not update this quote. Refresh and try again.'); return }
    if (activeBusinessRef.current === targetBusinessId) setQuotes(prev => prev.map(q => q.id === quoteId ? { ...q, status: 'accepted' as const } : q))
    success('Quote accepted!')
  }

  const rejectQuote = async (quoteId: string) => {
    const targetBusinessId = businessId
    if (!targetBusinessId || !await persistQuote(quoteId, { status: 'rejected' }, targetBusinessId)) { error('Could not update this quote. Refresh and try again.'); return }
    if (activeBusinessRef.current === targetBusinessId) setQuotes(prev => prev.map(q => q.id === quoteId ? { ...q, status: 'rejected' as const } : q))
  }

  const deleteQuote = async (quoteId: string) => {
    const targetBusinessId = businessId
    if (!targetBusinessId || !quotes.some(quote => quote.id === quoteId)) return
    const { error: delErr } = await supabase.from('quotes').delete().eq('id', quoteId).eq('business_id', targetBusinessId)
    if (delErr) {
      error('Failed to delete quote')
      return
    }
    if (activeBusinessRef.current === targetBusinessId) setQuotes(prev => prev.filter(q => q.id !== quoteId))
    success('Quote deleted')
  }

  const addItem = () => {
    setNewQuote({
      ...newQuote,
      items: [...newQuote.items, { description: '', quantity: 1, unit_price: 0, total: 0 }],
    })
  }

  const updateItem = (index: number, field: string, value: any) => {
    const items = [...newQuote.items]
    items[index] = { ...items[index], [field]: value }
    items[index].total = items[index].unit_price * items[index].quantity
    setNewQuote({ ...newQuote, items })
  }

  const removeItem = (index: number) => {
    if (newQuote.items.length > 1) {
      setNewQuote({
        ...newQuote,
        items: newQuote.items.filter((_, i) => i !== index),
      })
    }
  }

  const statusColors: Record<string, string> = {
    draft: 'bg-[var(--av-surface)] text-[var(--av-text)]',
    sent: 'bg-[var(--av-primary-soft)] text-[var(--av-primary)]',
    accepted: 'bg-[var(--av-success-soft)] text-[var(--av-success)]',
    rejected: 'bg-[var(--av-danger-soft)] text-[var(--av-danger)]',
    converted: 'bg-[var(--av-primary-soft)] text-[var(--av-primary)]',
  }

  const statusLabels: Record<string, string> = {
    draft: 'Draft', sent: 'Sent', accepted: 'Accepted',
    rejected: 'Rejected', converted: 'Converted to Invoice',
  }

  return (
    <div>
      <AvenizePageHeader title="Quotes" description="Create and manage quotes for your deals">
        <button
          onClick={() => setShowNewQuote(true)}
          className="inline-flex items-center gap-2 px-4 py-2 bg-[var(--av-primary)] text-white rounded-lg font-medium hover:bg-[var(--av-primary)] transition"
        >
          <AvenizeIcon name="add" size={18} />
          New Quote
        </button>
      </AvenizePageHeader>

      {deals.filter(d => !['won', 'lost'].includes(d.stage)).length > 0 && (
        <AvenizeVisualCard kind="relationship" className="p-4 mb-6">
          <h2 className="font-bold text-[var(--av-text)] mb-4">Convert Deals to Quotes</h2>
          <div className="grid md:grid-cols-2 lg:grid-cols-3 gap-3">
            {deals.filter(d => !['won', 'lost'].includes(d.stage)).slice(0, 6).map((deal) => (
              <div key={deal.id} className="flex items-center justify-between p-3 rounded-lg border border-[var(--av-surface)] hover:border-[var(--av-primary)]/20 transition">
                <div>
                  <p className="font-medium text-[var(--av-text)] text-sm">{deal.title}</p>
                  <p className="text-xs text-[var(--av-text)]">{formatCurrency(deal.value)}</p>
                </div>
                <button
                  onClick={() => convertDealToQuote(deal)}
                  className="px-3 py-1 bg-[var(--av-primary)]/5 text-[var(--av-primary)] rounded-lg text-xs font-medium hover:bg-[var(--av-primary)]/10 transition"
                >
                  Quote
                </button>
              </div>
            ))}
          </div>
        </AvenizeVisualCard>
      )}

      <AvenizeVisualCard kind="workspace" className="p-4">
        <h2 className="font-bold text-[var(--av-text)] mb-4">All Quotes</h2>

        {loading ? (
          <div className="text-center py-12 text-[var(--av-text)]" role="status">Loading quotes for this workspace…</div>
        ) : loadError ? (
          <div className="text-center py-12">
            <p className="text-[var(--av-text)] mb-3">{loadError}</p>
            <button type="button" onClick={() => void loadData()} className="px-4 py-2 bg-[var(--av-primary)] text-white rounded-lg text-sm font-medium">Try again</button>
          </div>
        ) : quotes.length === 0 ? (
          <AvenizeVisualCard kind="story" className="text-center py-12">
            <FileText className="w-12 h-12 mx-auto text-[var(--av-text)] mb-4" />
            <p className="text-[var(--av-text)] mb-4">No quotes yet. Create your first quote!</p>
            <button
              onClick={() => setShowNewQuote(true)}
              className="px-4 py-2 bg-[var(--av-primary)] text-white rounded-lg text-sm font-medium hover:bg-[var(--av-primary)] transition"
            >
              Create Quote
            </button>
          </AvenizeVisualCard>
        ) : (
          <div className="space-y-3">
            {quotes.map((quote) => (
              <div key={quote.id} className="border border-[var(--av-surface)] rounded-lg p-4 hover:bg-[var(--av-surface)] transition">
                <div className="flex items-start justify-between">
                  <div className="flex-1">
                    <div className="flex items-center gap-3 mb-2">
                      <span className="font-bold text-[var(--av-text)]">{quote.quote_number}</span>
                      <span className={`px-2 py-0.5 rounded-full text-xs font-medium ${statusColors[quote.status]}`}>
                        {statusLabels[quote.status]}
                      </span>
                    </div>
                    <p className="font-medium text-[var(--av-text)]">{quote.title}</p>
                    <p className="text-sm text-[var(--av-text)]">{quote.client_name}</p>
                    <div className="flex items-center gap-4 mt-2 text-xs text-[var(--av-text)]">
                      <span>Valid until: {formatDate(quote.valid_until)}</span>
                    </div>
                  </div>
                  <div className="text-right">
                    <p className="text-xl font-bold text-[var(--av-primary)]">{formatCurrencyLocale(quote.total)}</p>
                  </div>
                </div>

                <div className="flex items-center gap-2 mt-4 pt-4 border-t border-[var(--av-surface)]">
                  {quote.status === 'draft' && (
                    <button onClick={() => sendQuote(quote.id)} className="flex items-center gap-1 px-3 py-1.5 bg-[var(--av-primary-soft)] text-white rounded-lg text-xs font-medium hover:bg-[var(--av-primary)] transition">
                      <Send size={14} /> Send
                    </button>
                  )}
                  {quote.status === 'sent' && (
                    <>
                      <button onClick={() => acceptQuote(quote.id)} className="flex items-center gap-1 px-3 py-1.5 bg-[var(--av-success)] text-white rounded-lg text-xs font-medium hover:bg-[var(--av-success)] transition">
                        <Check size={14} /> Accept
                      </button>
                      <button onClick={() => rejectQuote(quote.id)} className="flex items-center gap-1 px-3 py-1.5 bg-[var(--av-danger-soft)] text-[var(--av-danger)] rounded-lg text-xs font-medium hover:bg-[var(--av-danger-soft)] transition">
                        <X size={14} /> Reject
                      </button>
                    </>
                  )}
                  {quote.status === 'accepted' && (
                    <button onClick={() => convertToInvoice(quote)} className="flex items-center gap-1 px-3 py-1.5 bg-[var(--av-primary)] text-white rounded-lg text-xs font-medium hover:bg-[var(--av-primary)] transition">
                      <FileText size={14} /> Convert to Invoice
                    </button>
                  )}
                  <button
                    onClick={async () => await generateQuotePDF({ ...quote, business_id: businessId ?? undefined })}
                    className="flex items-center gap-1 px-3 py-1.5 bg-[var(--av-surface)] text-[var(--av-text)] rounded-lg text-xs font-medium hover:bg-[var(--av-surface)] transition"
                  >
                    <Download size={14} /> PDF
                  </button>
                  <button onClick={() => deleteQuote(quote.id)} className="flex items-center gap-1 px-3 py-1.5 hover:bg-[var(--av-danger-soft)] text-[var(--av-danger)] rounded-lg text-xs transition ml-auto">
                    <Trash2 size={14} />
                  </button>
                </div>
              </div>
            ))}
          </div>
        )}
      </AvenizeVisualCard>

      {showNewQuote && (
        <div className="fixed inset-0 bg-black/50 flex items-center justify-center z-50 p-4 overflow-y-auto">
          <div className="bg-[var(--av-surface-elevated)] rounded-2xl w-full max-w-2xl my-8">
            <div className="flex items-center justify-between p-4 border-b border-[var(--av-surface)]">
              <h3 className="text-lg font-bold">{convertingDeal ? 'Convert Deal to Quote' : 'New Quote'}</h3>
              <button onClick={() => { setShowNewQuote(false); setConvertingDeal(null); }} className="p-2 hover:bg-[var(--av-surface-elevated)] rounded-lg"><X size={20} /></button>
            </div>

            <div className="p-6 space-y-4 max-h-[70vh] overflow-y-auto">
              <div className="grid grid-cols-2 gap-4">
                <div>
                  <label className="block text-sm font-medium text-[var(--av-text)] mb-1">Client Name *</label>
                  <input type="text" value={newQuote.client_name} onChange={(e) => setNewQuote({ ...newQuote, client_name: e.target.value })} className="w-full rounded-lg border border-[var(--av-border-strong)] px-3 py-2" placeholder="Client name" />
                </div>
                <div>
                  <label className="block text-sm font-medium text-[var(--av-text)] mb-1">Email</label>
                  <input type="email" value={newQuote.client_email} onChange={(e) => setNewQuote({ ...newQuote, client_email: e.target.value })} className="w-full rounded-lg border border-[var(--av-border-strong)] px-3 py-2" placeholder="client@company.com" />
                </div>
              </div>

              <div>
                <label className="block text-sm font-medium text-[var(--av-text)] mb-1">Quote Title *</label>
                <input type="text" value={newQuote.title} onChange={(e) => setNewQuote({ ...newQuote, title: e.target.value })} className="w-full rounded-lg border border-[var(--av-border-strong)] px-3 py-2" placeholder="e.g. Software License" />
              </div>

              <div>
                <div className="flex items-center justify-between mb-2">
                  <label className="text-sm font-medium text-[var(--av-text)]">Items</label>
                  <button onClick={addItem} className="text-sm text-[var(--av-primary)] hover:text-[var(--av-primary)] font-medium">+ Add Item</button>
                </div>

                <div className="space-y-2">
                  {newQuote.items.map((item, index) => (
                    <div key={index} className="flex gap-2 items-start">
                      <input type="text" value={item.description} onChange={(e) => updateItem(index, 'description', e.target.value)} className="flex-1 rounded-lg border border-[var(--av-border-strong)] px-3 py-2 text-sm" placeholder="Description" />
                      <input type="number" value={item.quantity} onChange={(e) => updateItem(index, 'quantity', parseInt(e.target.value) || 1)} className="w-20 rounded-lg border border-[var(--av-border-strong)] px-3 py-2 text-sm" placeholder="Qty" />
                      <input type="number" value={item.unit_price} onChange={(e) => updateItem(index, 'unit_price', parseInt(e.target.value) || 0)} className="w-32 rounded-lg border border-[var(--av-border-strong)] px-3 py-2 text-sm" placeholder="Price" />
                      <button onClick={() => removeItem(index)} className="p-2 text-[var(--av-danger)] hover:bg-[var(--av-danger-soft)] rounded-lg"><Trash2 size={16} /></button>
                    </div>
                  ))}
                </div>
              </div>

              <div>
                <label className="block text-sm font-medium text-[var(--av-text)] mb-1">Valid For (Days)</label>
                <select value={newQuote.valid_days} onChange={(e) => setNewQuote({ ...newQuote, valid_days: parseInt(e.target.value) })} className="w-full rounded-lg border border-[var(--av-border-strong)] px-3 py-2">
                  <option value={7}>7 days</option>
                  <option value={14}>14 days</option>
                  <option value={30}>30 days</option>
                  <option value={60}>60 days</option>
                  <option value={90}>90 days</option>
                </select>
              </div>

              <div className="bg-[var(--av-surface-elevated)] rounded-lg p-4">
                <div className="flex justify-between text-sm mb-2">
                  <span className="text-[var(--av-text)]">Subtotal</span>
                  <span>{formatCurrencyLocale(newQuote.items.reduce((sum, i) => sum + (i.unit_price * i.quantity), 0))}</span>
                </div>
                <div className="flex justify-between text-sm mb-2">
                  <span className="text-[var(--av-text)]">VAT (7.5%)</span>
                  <span>{formatCurrencyLocale(newQuote.items.reduce((sum, i) => sum + (i.unit_price * i.quantity), 0) * 0.075)}</span>
                </div>
                <div className="flex justify-between font-bold text-lg pt-2 border-t border-[var(--av-border-strong)]">
                  <span>Total</span>
                  <span className="text-[var(--av-primary)]">{formatCurrencyLocale(newQuote.items.reduce((sum, i) => sum + (i.unit_price * i.quantity), 0) * 1.075)}</span>
                </div>
              </div>
            </div>

            <div className="flex gap-3 p-4 border-t border-[var(--av-surface)]">
              <button onClick={() => { setShowNewQuote(false); setConvertingDeal(null); }} className="flex-1 px-4 py-2 border border-[var(--av-border-strong)] rounded-lg hover:bg-[var(--av-surface)]">Cancel</button>
              <button onClick={createQuote} className="flex-1 px-4 py-2 bg-[var(--av-primary)] text-white rounded-lg hover:bg-[var(--av-primary)] font-medium">Create Quote</button>
            </div>
          </div>
        </div>
      )}
    </div>
  )
}
