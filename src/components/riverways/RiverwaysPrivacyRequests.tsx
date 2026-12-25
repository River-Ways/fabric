import { useCallback, useEffect, useState } from 'react'
import { AlertTriangle, CheckCircle2, Clock3, Loader2, RefreshCw, ShieldCheck, XCircle } from 'lucide-react'
import { supabase } from '../../lib/supabase'

type RequestRow = {
  id: string
  user_id: string
  email: string | null
  business_id: string | null
  status: 'requested' | 'in_review' | 'completed' | 'rejected' | 'cancelled'
  reason: string | null
  scope: {
    note?: string
    business_count?: number
    business_ids?: string[]
    sole_owner_business_ids?: string[]
    requires_ownership_transfer?: boolean
  } | null
  requested_at: string
  reviewed_at: string | null
  reviewed_by: string | null
  processed_at: string | null
  resolution_note: string | null
}

type QueueResult = { authorized?: boolean; requests?: RequestRow[] }

export default function RiverwaysPrivacyRequests() {
  const [requests, setRequests] = useState<RequestRow[]>([])
  const [statusFilter, setStatusFilter] = useState('open')
  const [notes, setNotes] = useState<Record<string, string>>({})
  const [loading, setLoading] = useState(true)
  const [busyId, setBusyId] = useState<string | null>(null)
  const [error, setError] = useState('')
  const [message, setMessage] = useState('')

  const load = useCallback(async () => {
    setLoading(true)
    setError('')
    const status = statusFilter === 'open' ? null : statusFilter === 'all' ? null : statusFilter
    const { data, error: queueError } = await supabase.rpc('riverways_account_deletion_queue', {
      p_status: status,
      p_limit: 200,
    })
    if (queueError) {
      setError('The privacy request queue is unavailable. Confirm the operator migration is applied.')
      setRequests([])
    } else {
      const result = data as QueueResult
      if (!result?.authorized) {
        setError('This account is not authorized to read privacy requests.')
        setRequests([])
      } else {
        const rows = result.requests ?? []
        setRequests(statusFilter === 'open' ? rows.filter(row => ['requested', 'in_review'].includes(row.status)) : rows)
      }
    }
    setLoading(false)
  }, [statusFilter])

  useEffect(() => { void load() }, [load])

  const review = async (requestId: string, decision: 'in_review' | 'rejected') => {
    const note = (notes[requestId] ?? (decision === 'in_review' ? 'Your request is being reviewed by the Avenize privacy team.' : '')).trim()
    if (decision === 'rejected' && !note) {
      setError('A user-safe explanation is required before rejecting a request.')
      return
    }
    setBusyId(requestId)
    setError('')
    setMessage('')
    const { data, error: actionError } = await supabase.rpc('riverways_review_account_deletion_request', {
      p_request_id: requestId,
      p_decision: decision,
      p_resolution_note: note,
    })
    const result = data as { ok?: boolean; authorized?: boolean; code?: string } | null
    if (actionError || !result?.ok) {
      setError(result?.authorized === false ? 'Operator authorization was denied.' : result?.code === 'request_not_open' ? 'This request is no longer open.' : 'The request could not be updated.')
    } else {
      setMessage(decision === 'in_review' ? 'Request moved into privacy review.' : 'Request rejected with a user-visible explanation.')
      await load()
    }
    setBusyId(null)
  }

  const openCount = requests.filter(row => ['requested', 'in_review'].includes(row.status)).length

  return (
    <section className="space-y-5">
      <div className="rounded-2xl border border-[#D9A21B]/30 bg-[#F5F1E6] p-5 text-[#101614]">
        <div className="flex flex-wrap items-start justify-between gap-3">
          <div className="flex items-start gap-3">
            <ShieldCheck className="mt-1 text-[#0F7A55]" size={22} />
            <div>
              <h2 className="text-lg font-semibold">Privacy requests</h2>
              <p className="mt-1 max-w-3xl text-sm leading-6 text-[#55615C]">
                Review verified account-deletion requests, check every business membership and record a user-safe decision. This queue does not delete data.
              </p>
            </div>
          </div>
          <button type="button" onClick={() => void load()} disabled={loading} className="inline-flex items-center gap-2 rounded-lg bg-[#12372A] px-3 py-2 text-sm font-semibold text-[#F5F1E6] disabled:opacity-50">
            <RefreshCw size={15} className={loading ? 'animate-spin' : ''} /> Refresh
          </button>
        </div>
        <div className="mt-4 flex flex-wrap items-center gap-3">
          <label className="text-xs font-semibold uppercase tracking-wider text-[#55615C]" htmlFor="privacy-request-filter">Status</label>
          <select id="privacy-request-filter" value={statusFilter} onChange={event => setStatusFilter(event.target.value)} className="rounded-lg border border-[#55615C]/30 bg-white px-3 py-2 text-sm text-[#101614]">
            <option value="open">Open requests</option>
            <option value="all">All requests</option>
            <option value="requested">Requested</option>
            <option value="in_review">In review</option>
            <option value="rejected">Rejected</option>
            <option value="completed">Completed</option>
            <option value="cancelled">Cancelled</option>
          </select>
          <span className="text-sm text-[#55615C]">{openCount} open in current view</span>
        </div>
      </div>

      {error && <div role="alert" className="rounded-xl border border-red-300 bg-red-50 p-3 text-sm text-red-800">{error}</div>}
      {message && <div role="status" className="rounded-xl border border-[#0F7A55]/25 bg-[#E7F4EC] p-3 text-sm text-[#101614]">{message}</div>}

      {loading ? (
        <div className="flex items-center gap-2 rounded-xl border border-white/10 bg-white/[0.03] p-6 text-sm text-slate-300"><Loader2 size={17} className="animate-spin" /> Loading privacy requests…</div>
      ) : requests.length === 0 ? (
        <div className="rounded-xl border border-white/10 bg-white/[0.03] p-6 text-sm text-slate-300">No requests match this filter.</div>
      ) : (
        <div className="space-y-4">
          {requests.map(request => {
            const isOpen = request.status === 'requested' || request.status === 'in_review'
            const note = notes[request.id] ?? (request.status === 'requested' ? 'Your request is being reviewed by the Avenize privacy team.' : request.resolution_note ?? '')
            return (
              <article key={request.id} className="rounded-2xl border border-[#D9A21B]/20 bg-[#F5F1E6] p-5 text-[#101614]">
                <div className="flex flex-wrap items-start justify-between gap-3">
                  <div>
                    <p className="font-mono text-xs text-[#55615C]">Request {request.id.slice(0, 8)}</p>
                    <h3 className="mt-1 text-base font-semibold">{request.email || 'Email unavailable'}</h3>
                    <p className="mt-1 text-xs text-[#55615C]">Submitted {new Date(request.requested_at).toLocaleString()}</p>
                  </div>
                  <span className="rounded-full border border-[#12372A]/20 bg-white px-3 py-1 text-xs font-semibold uppercase tracking-wide">{request.status.replace('_', ' ')}</span>
                </div>

                <div className="mt-4 grid gap-3 sm:grid-cols-2">
                  <div className="rounded-xl bg-white p-3">
                    <p className="text-[11px] font-semibold uppercase tracking-wider text-[#55615C]">Business scope</p>
                    <p className="mt-1 text-sm">{request.scope?.business_count ?? request.scope?.business_ids?.length ?? 0} active business membership(s)</p>
                    <p className="mt-1 text-xs text-[#55615C]">{request.scope?.sole_owner_business_ids?.length ?? 0} sole-owner business(es) requiring transfer review</p>
                  </div>
                  <div className="rounded-xl bg-white p-3">
                    <p className="text-[11px] font-semibold uppercase tracking-wider text-[#55615C]">Primary business reference</p>
                    <p className="mt-1 font-mono text-xs">{request.business_id ? request.business_id.slice(0, 8) : 'No active membership'}</p>
                    <p className="mt-1 text-xs text-[#55615C]">Requester ID: {request.user_id.slice(0, 8)}</p>
                  </div>
                </div>

                {request.scope?.note && <p className="mt-3 rounded-xl bg-white p-3 text-sm leading-6">{request.scope.note}</p>}
                {request.reason && <p className="mt-3 text-xs text-[#55615C]">Requester note: {request.reason}</p>}
                {request.resolution_note && <p className="mt-3 rounded-xl border border-[#0F7A55]/20 bg-[#E7F4EC] p-3 text-sm">Last user-visible resolution: {request.resolution_note}</p>}

                {isOpen && (
                  <div className="mt-4 space-y-3 border-t border-[#55615C]/20 pt-4">
                    <label className="block text-xs font-semibold uppercase tracking-wider text-[#55615C]" htmlFor={`privacy-note-${request.id}`}>User-visible review note</label>
                    <textarea
                      id={`privacy-note-${request.id}`}
                      rows={2}
                      value={note}
                      onChange={event => setNotes(previous => ({ ...previous, [request.id]: event.target.value }))}
                      className="w-full rounded-xl border border-[#55615C]/25 bg-white px-3 py-2 text-sm text-[#101614]"
                      placeholder="Explain the review decision in language the requester can see."
                    />
                    <div className="flex flex-wrap gap-2">
                      <button type="button" onClick={() => void review(request.id, 'in_review')} disabled={busyId === request.id} className="inline-flex items-center gap-2 rounded-lg bg-[#12372A] px-3 py-2 text-sm font-semibold text-[#F5F1E6] disabled:opacity-50">
                        {busyId === request.id ? <Loader2 size={15} className="animate-spin" /> : <Clock3 size={15} />} Start / update review
                      </button>
                      <button type="button" onClick={() => void review(request.id, 'rejected')} disabled={busyId === request.id || !note.trim()} className="inline-flex items-center gap-2 rounded-lg border border-red-300 px-3 py-2 text-sm font-semibold text-red-800 disabled:opacity-50">
                        <XCircle size={15} /> Reject request
                      </button>
                    </div>
                  </div>
                )}
                {request.status === 'completed' && <p className="mt-4 flex items-center gap-2 text-sm font-medium text-[#0F7A55]"><CheckCircle2 size={16} /> Marked complete at {request.processed_at ? new Date(request.processed_at).toLocaleString() : 'time unavailable'}.</p>}
                {request.status === 'rejected' && <p className="mt-4 flex items-center gap-2 text-sm font-medium text-red-800"><AlertTriangle size={16} /> Request rejected.</p>}
              </article>
            )
          })}
        </div>
      )}

      <div className="rounded-xl border border-[#D9A21B]/30 bg-[#F5F1E6] p-4 text-sm leading-6 text-[#55615C]">
        <strong className="text-[#101614]">Completion is deliberately not available in this queue.</strong> The operator must first complete the approved deletion/retention runbook, transfer any sole-owner businesses, verify downstream processors and legal holds, and retain evidence. Do not mark a request completed merely because it has been reviewed.
      </div>
    </section>
  )
}
