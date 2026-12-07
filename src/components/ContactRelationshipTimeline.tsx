import { useEffect, useRef, useState } from 'react'
import { supabase } from '../lib/supabase'
import { adaptCanonicalBusinessEvents, type CanonicalBusinessEventRow } from '../lib/humanBusinessLayer'
import { buildRelationshipTimeline } from '../lib/humanRelationshipTimeline'

type Props = {
  businessId: string
  personId: string
  personName: string
  onClose: () => void
}

const labels: Record<string, string> = {
  sale: 'Sale recorded',
  payment: 'Payment received',
  customer_acquired: 'Customer relationship recorded',
  customer_returned: 'Customer returned',
  customer_feedback: 'Customer feedback recorded',
  complaint_resolved: 'Customer concern resolved',
  commitment_created: 'Commitment created',
  commitment_fulfilled: 'Commitment fulfilled',
  project_delivered: 'Project delivered',
  milestone_reached: 'Milestone reached',
  recognition_earned: 'Recognition recorded',
  team_contribution: 'Team contribution',
  partnership_started: 'Partnership started',
}

export default function ContactRelationshipTimeline({ businessId, personId, personName, onClose }: Props) {
  const [timeline, setTimeline] = useState<ReturnType<typeof buildRelationshipTimeline> | null>(null)
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState<string | null>(null)
  const dialogRef = useRef<HTMLElement>(null)
  const closeButtonRef = useRef<HTMLButtonElement>(null)

  useEffect(() => {
    const previouslyFocused = document.activeElement instanceof HTMLElement
      ? document.activeElement
      : null

    closeButtonRef.current?.focus()

    return () => {
      previouslyFocused?.focus()
    }
  }, [])

  useEffect(() => {
    let active = true
    const load = async () => {
      setLoading(true)
      setError(null)
      try {
        const rows: CanonicalBusinessEventRow[] = []
        const pageSize = 1000
        for (let offset = 0; ; offset += pageSize) {
          const { data, error: queryError } = await supabase
            .from('business_events')
            .select('*')
            .eq('business_id', businessId)
            .filter('payload->>person_id', 'eq', personId)
            .order('occurred_at', { ascending: true })
            .order('id', { ascending: true })
            .range(offset, offset + pageSize - 1)
          if (queryError) throw queryError
          const page = (data ?? []) as CanonicalBusinessEventRow[]
          rows.push(...page)
          if (page.length < pageSize) break
        }
        const next = buildRelationshipTimeline(adaptCanonicalBusinessEvents(rows), businessId, personId)
        if (active) setTimeline(next)
      } catch (cause) {
        console.error('Could not load relationship history:', cause)
        if (active) setError('Relationship history is unavailable right now. Your contact record has not been changed.')
      } finally {
        if (active) setLoading(false)
      }
    }
    void load()
    return () => { active = false }
  }, [businessId, personId])

  return (
    <div className="fixed inset-0 z-[70] bg-black/40 flex items-center justify-center p-4" role="presentation" onMouseDown={(event) => { if (event.target === event.currentTarget) onClose() }}>
      <section
        ref={dialogRef}
        role="dialog"
        aria-modal="true"
        aria-labelledby="relationship-timeline-title"
        aria-describedby="relationship-timeline-description"
        onKeyDown={(event) => {
          if (event.key === 'Escape') {
            event.preventDefault()
            onClose()
            return
          }

          if (event.key !== 'Tab') return

          const dialog = dialogRef.current
          if (!dialog) return

          const focusable = Array.from(dialog.querySelectorAll<HTMLElement>(
            'a[href], button:not([disabled]), input:not([disabled]), select:not([disabled]), textarea:not([disabled]), [tabindex]:not([tabindex="-1"])',
          )).filter((element) => element.getAttribute('aria-hidden') !== 'true')

          if (focusable.length === 0) {
            event.preventDefault()
            dialog.focus()
            return
          }

          const first = focusable[0]
          const last = focusable[focusable.length - 1]

          if (event.shiftKey && document.activeElement === first) {
            event.preventDefault()
            last.focus()
          } else if (!event.shiftKey && document.activeElement === last) {
            event.preventDefault()
            first.focus()
          }
        }}
        tabIndex={-1}
        className="w-full max-w-2xl max-h-[85vh] overflow-y-auto rounded-2xl bg-[var(--av-surface-elevated)] shadow-2xl"
      >
        <header className="sticky top-0 z-10 flex items-start justify-between gap-4 border-b border-[var(--av-border)] bg-[var(--av-surface-elevated)] p-5">
          <div>
            <h2 id="relationship-timeline-title" className="text-lg font-semibold text-[var(--av-text)]">Relationship history</h2>
            <p id="relationship-timeline-description" className="mt-1 text-sm text-[var(--av-text-secondary)]">{personName} · Private to this workspace</p>
          </div>
          <button ref={closeButtonRef} type="button" onClick={onClose} className="rounded-lg px-3 py-2 text-sm border border-[var(--av-border)]">Close</button>
        </header>
        <div className="p-5">
          {loading ? <p role="status" aria-live="polite" className="text-sm text-[var(--av-text-secondary)]">Loading recorded activity…</p> : null}
          {error ? <p role="alert" className="text-sm text-[var(--av-danger)]">{error}</p> : null}
          {!loading && !error && timeline ? <>
            <div className="grid grid-cols-2 gap-3 mb-5">
              <div className="rounded-xl bg-[var(--av-surface-2)] p-3"><div className="text-xl font-semibold text-[var(--av-text)]">{timeline.verifiedCount}</div><div className="text-xs text-[var(--av-text-secondary)]">Verified records</div></div>
              <div className="rounded-xl bg-[var(--av-surface-2)] p-3"><div className="text-xl font-semibold text-[var(--av-text)]">{timeline.needsVerificationCount}</div><div className="text-xs text-[var(--av-text-secondary)]">Need verification</div></div>
            </div>
            {timeline.items.length === 0 ? <p className="rounded-xl border border-dashed border-[var(--av-border)] p-5 text-sm text-[var(--av-text-secondary)]">No linked business events were found for this contact. This does not mean the relationship is inactive.</p> : <ol className="space-y-3">
              {timeline.items.map((item) => <li key={item.eventId} className="rounded-xl border border-[var(--av-border)] p-4">
                <div className="flex flex-wrap items-center justify-between gap-2">
                  <span className="text-sm font-medium text-[var(--av-text)]">{labels[item.kind] ?? 'Business activity recorded'}</span>
                  <span className={item.verification === 'verified' ? 'text-xs text-[var(--av-success)]' : 'text-xs text-[var(--av-warning)]'}>{item.verification === 'verified' ? 'Verified source' : 'Needs verification'}</span>
                </div>
                <time className="mt-1 block text-xs text-[var(--av-text-secondary)]" dateTime={item.occurredAt}>{new Date(item.occurredAt).toLocaleString()}</time>
              </li>)}
            </ol>}
            <p className="mt-5 text-xs text-[var(--av-text-muted)]">This is a private record of linked activity, not a customer score or judgement. Unverified records are clearly separated and do not count as verified engagement.</p>
          </> : null}
        </div>
      </section>
    </div>
  )
}
