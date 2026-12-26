import { useCallback, useEffect, useRef, useState, type ReactNode } from 'react'
import { X, Clock3 } from 'lucide-react'
import { formatDate, formatCompactCurrency } from '../lib/format'
import { supabase } from '../lib/supabase'

type Briefing = {
  contact_id: string
  contact_name: string
  company?: string | null
  open_deal_count?: number | null
  open_pipeline_value?: number | null
  has_risk?: boolean | null
  has_cold_deal?: boolean | null
  invoiced_value?: number | null
  next_due_date?: string | null
}

type ContactRecord = { id: string; company?: string | null; created_at?: string | null; updated_at?: string | null }
type DealRecord = { id: string; title?: string | null; stage?: string | null; value?: number | null; created_at?: string | null; updated_at?: string | null }
type InvoiceRecord = { id: string; status?: string | null; total?: number | null; due_date?: string | null; updated_at?: string | null; deal_id?: string | null }
export type RelationshipHistoryEntry = { id: string; at: string; source: 'Contact' | 'Deal' | 'Invoice'; title: string; detail: string }

const money = (value: number | null | undefined) => formatCompactCurrency(Number(value || 0))

export function buildRelationshipHistory(contact: ContactRecord | null, deals: DealRecord[], invoices: InvoiceRecord[]): RelationshipHistoryEntry[] {
  const entries: RelationshipHistoryEntry[] = []
  const add = (entry: RelationshipHistoryEntry) => {
    if (entry.at && Number.isFinite(Date.parse(entry.at))) entries.push(entry)
  }

  if (contact?.created_at) {
    add({ id: 'contact-created-' + contact.id, at: contact.created_at, source: 'Contact', title: 'Contact added', detail: contact.company ? 'Added to CRM · ' + contact.company : 'Added to CRM' })
  }
  if (contact?.updated_at && (!contact.created_at || Date.parse(contact.updated_at) - Date.parse(contact.created_at) > 60000)) {
    add({ id: 'contact-updated-' + contact.id, at: contact.updated_at, source: 'Contact', title: 'Contact record updated', detail: contact.company ? 'Contact details · ' + contact.company : 'Contact details changed' })
  }

  for (const deal of deals) {
    const detail = [
      deal.stage ? 'Stage: ' + deal.stage : null,
      deal.value != null ? 'Value: ' + money(deal.value) : null,
    ].filter(Boolean).join(' · ')
    if (deal.created_at) {
      add({ id: 'deal-created-' + deal.id, at: deal.created_at, source: 'Deal', title: deal.title || 'Deal opened', detail: detail || 'Deal added to the pipeline' })
    }
    if (deal.updated_at && (!deal.created_at || Date.parse(deal.updated_at) - Date.parse(deal.created_at) > 60000)) {
      add({ id: 'deal-updated-' + deal.id, at: deal.updated_at, source: 'Deal', title: (deal.title || 'Deal') + ' updated', detail: detail || 'Deal record updated' })
    }
  }

  for (const invoice of invoices) {
    const detail = [
      invoice.status ? 'Status: ' + invoice.status : null,
      invoice.total != null ? 'Amount: ' + money(invoice.total) : null,
      invoice.due_date ? 'Due: ' + formatDate(new Date(invoice.due_date)) : null,
    ].filter(Boolean).join(' · ')
    if (invoice.updated_at) {
      add({ id: 'invoice-updated-' + invoice.id, at: invoice.updated_at, source: 'Invoice', title: 'Invoice record updated', detail: detail || 'Invoice details changed' })
    }
  }

  return entries.sort((a, b) => Date.parse(b.at) - Date.parse(a.at)).slice(0, 20)
}

export default function CRMRelationshipHistory({
  briefing,
  businessId,
  children,
}: {
  briefing: Briefing
  businessId: string | null
  children: ReactNode
}) {
  const [open, setOpen] = useState(false)
  const [loading, setLoading] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const [entries, setEntries] = useState<RelationshipHistoryEntry[]>([])
  const requestId = useRef(0)
  const triggerRef = useRef<HTMLButtonElement | null>(null)
  const dialogRef = useRef<HTMLElement | null>(null)

  const close = useCallback(() => {
    requestId.current += 1
    setOpen(false)
    setEntries([])
    setError(null)
  }, [])

  useEffect(() => {
    if (!open) return
    const previousOverflow = document.body.style.overflow
    const trigger = triggerRef.current
    document.body.style.overflow = 'hidden'
    const closeButton = dialogRef.current?.querySelector<HTMLElement>('[data-dialog-close]')
    closeButton?.focus()

    const onKeyDown = (event: KeyboardEvent) => {
      if (event.key === 'Escape') {
        event.preventDefault()
        close()
        return
      }
      if (event.key !== 'Tab' || !dialogRef.current) return
      const focusable = Array.from(dialogRef.current.querySelectorAll<HTMLElement>(
        'a[href], button:not([disabled]), input:not([disabled]), select:not([disabled]), textarea:not([disabled]), [tabindex]:not([tabindex="-1"])',
      )).filter(element => element.offsetParent !== null)
      if (!focusable.length) return
      const first = focusable[0]
      const last = focusable[focusable.length - 1]
      if (event.shiftKey && document.activeElement === first) {
        event.preventDefault()
        last.focus()
      } else if (!event.shiftKey && document.activeElement === last) {
        event.preventDefault()
        first.focus()
      }
    }

    document.addEventListener('keydown', onKeyDown)
    return () => {
      document.removeEventListener('keydown', onKeyDown)
      document.body.style.overflow = previousOverflow
      trigger?.focus()
    }
  }, [open, close])

  const openHistory = async () => {
    setOpen(true)
    setLoading(true)
    setEntries([])
    setError(null)
    const currentRequest = ++requestId.current
    if (!businessId) {
      setError('Choose a business workspace to view relationship history.')
      setLoading(false)
      return
    }

    try {
      const [contactResult, dealResult] = await Promise.all([
        supabase.from('contacts').select('id,company,created_at,updated_at').eq('business_id', businessId).eq('id', briefing.contact_id).maybeSingle(),
        supabase.from('deals').select('id,title,stage,value,created_at,updated_at').eq('business_id', businessId).eq('contact_id', briefing.contact_id).order('updated_at', { ascending: false }).limit(12),
      ])
      if (contactResult.error) throw contactResult.error
      if (dealResult.error) throw dealResult.error

      const deals = (dealResult.data ?? []) as DealRecord[]
      const dealIds = deals.map(deal => deal.id)
      let invoices: InvoiceRecord[] = []
      if (dealIds.length) {
        const invoiceResult = await supabase.from('invoices').select('id,status,total,due_date,updated_at,deal_id').eq('business_id', businessId).in('deal_id', dealIds).order('updated_at', { ascending: false }).limit(12)
        if (invoiceResult.error) throw invoiceResult.error
        invoices = (invoiceResult.data ?? []) as InvoiceRecord[]
      }

      if (currentRequest !== requestId.current) return
      setEntries(buildRelationshipHistory(contactResult.data as ContactRecord | null, deals, invoices))
    } catch (loadError) {
      if (currentRequest !== requestId.current) return
      console.error('[CRMRelationshipHistory] Could not load customer record history', loadError)
      setError('Relationship history could not be loaded. Your CRM records remain available.')
    } finally {
      if (currentRequest === requestId.current) setLoading(false)
    }
  }

  const whyItMatters = briefing.has_risk
    ? 'The current CRM summary flags this relationship as at risk, so it deserves earlier review.'
    : briefing.has_cold_deal
      ? 'An open deal has no recent record update; the opportunity may be losing momentum.'
      : briefing.next_due_date
        ? 'A linked invoice has a due date; timely follow-up supports collection.'
        : briefing.open_deal_count
          ? 'There are open opportunities in this relationship; clear next steps help keep the pipeline moving.'
          : 'No open opportunity or due invoice is flagged in the current CRM summary.'

  const nextStep = briefing.has_risk
    ? 'Review an open deal with an overdue expected close date.'
    : briefing.has_cold_deal
      ? 'Review the open deal with no recent record update and prepare a follow-up.'
      : briefing.next_due_date
        ? 'Check the next invoice due date and confirm the payment plan.'
        : 'Review the latest relationship records and agree on the next useful step.'

  return (
    <>
      <button ref={triggerRef} type="button" onClick={() => void openHistory()} className="block w-full rounded-2xl text-left focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-[var(--av-success)]">
        {children}
      </button>
      {open && (
        <div className="fixed inset-0 z-[80] flex justify-end bg-[rgba(17,22,21,.42)]" onClick={close}>
          <aside ref={dialogRef} role="dialog" aria-modal="true" aria-labelledby="relationship-history-title" className="flex h-full w-full max-w-xl flex-col overflow-hidden bg-[var(--av-surface-elevated)] shadow-[var(--av-shadow-lg)]" onClick={event => event.stopPropagation()}>
            <header className="flex items-start justify-between gap-4 border-b border-[var(--av-border)] p-5">
              <div className="min-w-0">
                <p className="text-xs font-medium uppercase tracking-wide text-[var(--av-text-muted)]">Customer intelligence</p>
                <h2 id="relationship-history-title" className="mt-1 truncate text-xl font-semibold text-[var(--av-text)]">{briefing.contact_name}</h2>
                <p className="mt-1 text-sm text-[var(--av-text-secondary)]">{briefing.company || 'No company linked'}</p>
              </div>
              <button type="button" data-dialog-close onClick={close} aria-label="Close relationship history" className="rounded-lg p-2 text-[var(--av-text-secondary)] hover:bg-[var(--av-surface-2)]"><X size={18} /></button>
            </header>
            <div className="flex-1 overflow-y-auto p-5">
              <div className="grid grid-cols-2 gap-3">
                <div className="rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] p-3"><p className="text-xs text-[var(--av-text-muted)]">Open pipeline</p><p className="num mt-1 text-lg font-semibold text-[var(--av-text)]">{money(briefing.open_pipeline_value)}</p></div>
                <div className="rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] p-3"><p className="text-xs text-[var(--av-text-muted)]">Invoiced</p><p className="num mt-1 text-lg font-semibold text-[var(--av-text)]">{money(briefing.invoiced_value)}</p></div>
              </div>
              <div className="mt-5 rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] p-4">
                <p className="text-xs font-semibold text-[var(--av-text)]">Why it matters</p>
                <p className="mt-1 text-sm text-[var(--av-text-secondary)]">{whyItMatters}</p>
                <p className="mt-2 text-[10px] text-[var(--av-text-muted)]">Based on the current CRM summary; not a predictive score.</p>
              </div>
              <div className="mt-3 rounded-xl border border-[var(--av-border)] bg-[var(--av-surface-2)] p-4">
                <p className="text-xs font-semibold text-[var(--av-text)]">What to do next</p>
                <p className="mt-1 text-sm text-[var(--av-text-secondary)]">{nextStep}</p>
              </div>
              <div className="mt-6 flex items-center justify-between gap-3">
                <h3 className="text-sm font-semibold text-[var(--av-text)]">Relationship history</h3>
                <span className="text-[10px] text-[var(--av-text-muted)]">Latest first</span>
              </div>
              <p className="mt-1 text-xs leading-5 text-[var(--av-text-muted)]">Record creation and last-update timestamps from Contacts, Deals and Invoices. This is not a full audit log.</p>
              {loading ? (
                <div className="mt-4 space-y-3"><div className="h-16 animate-pulse rounded-xl bg-[var(--av-surface-2)]" /><div className="h-16 animate-pulse rounded-xl bg-[var(--av-surface-2)]" /><div className="h-16 animate-pulse rounded-xl bg-[var(--av-surface-2)]" /></div>
              ) : error ? (
                <div role="status" className="mt-4 rounded-xl bg-[var(--av-warning-soft)] p-4 text-sm text-[var(--av-text)]">{error}</div>
              ) : entries.length === 0 ? (
                <div className="mt-4 rounded-xl border border-dashed border-[var(--av-border)] p-6 text-center text-sm text-[var(--av-text-secondary)]"><Clock3 size={18} className="mx-auto mb-2 opacity-50" />No record history is available for this customer yet.</div>
              ) : (
                <ol className="mt-4 space-y-3">
                  {entries.map(entry => (
                    <li key={entry.id} className="rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] p-3">
                      <div className="flex items-start justify-between gap-3">
                        <div className="min-w-0"><span className="inline-flex rounded-full bg-[var(--av-primary-soft)] px-2 py-1 text-[10px] font-medium text-[var(--av-primary)]">{entry.source}</span><p className="mt-2 text-sm font-medium text-[var(--av-text)]">{entry.title}</p><p className="mt-1 text-xs leading-5 text-[var(--av-text-secondary)]">{entry.detail}</p></div>
                        <time className="shrink-0 text-[10px] text-[var(--av-text-muted)]">{formatDate(new Date(entry.at))}</time>
                      </div>
                    </li>
                  ))}
                </ol>
              )}
            </div>
          </aside>
        </div>
      )}
    </>
  )
}
