import { formatDate } from '../lib/format'
import { useState, useEffect, useRef } from 'react'
import {
  Calendar, Plus, Clock, CheckCircle, XCircle, RefreshCw, CalendarDays, X
} from 'lucide-react'
import { useAuth } from '../lib/AuthContext'
import { supabase } from '../lib/supabase'
import { AvenizeActionFooter, AvenizeOverlay } from '../components/ui'
import { useToast } from '../components/Toast'
import { Avatar } from '../components/ImageComponents'
import { AvenizeState } from '../components/AvenizeState'
import { AvenizePageHeader } from '../components/AvenizePageHeader'
import { hasPermission, type Role } from '../lib/permissions'

interface LeaveType {
  id: string
  name: string
  code: string
  color: string
  days_per_year: number
  requires_approval: boolean
  is_paid: boolean
  icon: string
}

interface LeaveBalance {
  leave_type_id: string
  leave_type: LeaveType
  total_days: number
  used_days: number
  pending_days: number
  available_days: number
}

interface LeaveRequest {
  id: string
  leave_type_id: string
  leave_type: LeaveType
  start_date: string
  end_date: string
  total_days: number
  reason: string
  status: string
  created_at: string
  rejection_reason?: string
  staff?: any
}

interface PendingApproval {
  id: string
  request: LeaveRequest
  requester: any
}

export default function LeaveManagementPage() {
  const { staff } = useAuth()
  const isAdmin = staff ? hasPermission(staff.role as Role, 'leave', 'approve') : false
  const { showToast } = useToast()
  const [balances, setBalances] = useState<LeaveBalance[]>([])
  const [requests, setRequests] = useState<LeaveRequest[]>([])
  const [pendingApprovals, setPendingApprovals] = useState<PendingApproval[]>([])
  const [loading, setLoading] = useState(true)
  const [loadError, setLoadError] = useState<string | null>(null)
  const [showModal, setShowModal] = useState(false)
  const [rejectTarget, setRejectTarget] = useState<PendingApproval | null>(null)
  const [rejectReason, setRejectReason] = useState('')
  const [rejectBusy, setRejectBusy] = useState(false)
  const [tab, setTab] = useState<'my' | 'team' | 'approvals'>('my')

  const requestGeneration = useRef(0)
  const currentWorkspace = useRef('')
  currentWorkspace.current = staff?.business_id && staff?.id
    ? staff.business_id + ':' + staff.id + ':' + (staff.role || '')
    : ''

  useEffect(() => {
    void loadData()
    return () => { requestGeneration.current += 1 }
  }, [staff?.business_id, staff?.id, staff?.role])

  async function loadData() {
    const requestedWorkspace = staff?.business_id && staff?.id
      ? staff.business_id + ':' + staff.id + ':' + (staff.role || '')
      : ''
    if (currentWorkspace.current !== requestedWorkspace) return
    const generation = ++requestGeneration.current
    if (!staff?.business_id || !staff?.id) {
      setBalances([])
      setRequests([])
      setPendingApprovals([])
      setLoadError('Choose a business workspace and sign in again to view leave records.')
      setLoading(false)
      return
    }
    setLoading(true)
    setLoadError(null)
    setBalances([])
    setRequests([])
    setPendingApprovals([])

    try {
      const currentYear = new Date().getFullYear()
      const { data: types, error: typesError } = await supabase
        .from('leave_types')
        .select('*')
        .eq('business_id', staff.business_id)
        .eq('is_active', true)
        .order('sort_order')
      if (typesError) throw typesError

      const { data: userBalances, error: balancesError } = await supabase
        .from('leave_balances')
        .select('*')
        .eq('staff_id', staff.id)
        .eq('year', currentYear)
      if (balancesError) throw balancesError

      const balancesWithTypes: LeaveBalance[] = (types || []).map(type => {
        const bal = userBalances?.find(b => b.leave_type_id === type.id)
        const totalDays = bal?.total_days || type.days_per_year || 0
        return {
          leave_type_id: type.id,
          leave_type: type,
          total_days: totalDays,
          used_days: bal?.used_days || 0,
          pending_days: bal?.pending_days || 0,
          available_days: totalDays - (bal?.used_days || 0) - (bal?.pending_days || 0),
        }
      })

      const { data: userRequests, error: requestsError } = await supabase
        .from('leave_requests')
        .select('*')
        .eq('business_id', staff.business_id)
        .eq('staff_id', staff.id)
        .order('created_at', { ascending: false })
        .limit(20)
      if (requestsError) throw requestsError

      const requestsWithTypes: LeaveRequest[] = (userRequests || []).map(req => ({
        ...req,
        leave_type: types?.find(t => t.id === req.leave_type_id) || { name: 'Unknown', color: '#666' },
      }))

      let pending: PendingApproval[] = []
      if (isAdmin) {
        const { data: allRequests, error: approvalsError } = await supabase
          .from('leave_requests')
          .select('*, staff:staff!inner(full_name, email, avatar_url, business_id)')
          .eq('staff.business_id', staff.business_id)
          .eq('status', 'pending')
          .order('created_at', { ascending: false })
        if (approvalsError) throw approvalsError

        pending = (allRequests || []).map(req => ({
          id: req.id,
          request: {
            ...req,
            leave_type: types?.find(t => t.id === req.leave_type_id) || { name: 'Unknown', color: '#666' },
          },
          requester: req.staff,
        }))
      }

      if (generation !== requestGeneration.current) return
      setBalances(balancesWithTypes)
      setRequests(requestsWithTypes)
      setPendingApprovals(pending)
    } catch (e) {
      console.error('Failed to load leave data:', e)
      if (generation === requestGeneration.current) {
        setLoadError('Leave balances, requests, or approvals could not be loaded. The page will not treat missing data as an empty leave record.')
      }
    } finally {
      if (generation === requestGeneration.current) setLoading(false)
    }
  }

  async function handleApprove(requestId: string) {
    if (!staff?.business_id || !hasPermission(staff.role as Role, 'leave', 'approve')) {
      showToast('You do not have permission to approve leave requests.', 'error')
      return
    }
    try {
      // The server loads and locks the request, verifies the tenant and actor,
      // updates the request and balance, and writes history in one transaction.
      const { error } = await supabase.rpc('decide_leave_request', {
        p_request_id: requestId,
        p_decision: 'approve',
        p_rejection_reason: null,
      })
      if (error) throw error
      showToast('Leave request approved and balance updated.', 'success')
      await loadData()
    } catch (e) {
      console.error('Failed to approve leave request:', e)
      showToast('Leave request was not approved. No balance change was committed.', 'error')
    }
  }

  async function handleReject(requestId: string, reason: string): Promise<boolean> {
    if (!staff?.business_id || !hasPermission(staff.role as Role, 'leave', 'approve')) {
      showToast('You do not have permission to reject leave requests.', 'error')
      return false
    }
    if (reason.trim().length < 8 || reason.trim().length > 1000) {
      showToast('A rejection reason must contain 8 to 1,000 characters.', 'error')
      return false
    }
    try {
      const { error } = await supabase.rpc('decide_leave_request', {
        p_request_id: requestId,
        p_decision: 'reject',
        p_rejection_reason: reason.trim(),
      })
      if (error) throw error
      showToast('Leave request rejected.', 'success')
      await loadData()
      return true
    } catch (e) {
      console.error('Failed to reject leave request:', e)
      showToast('Leave request was not rejected. No balance change was committed.', 'error')
      return false
    }
  }

  async function confirmReject() {
    if (!rejectTarget || rejectBusy) return
    setRejectBusy(true)
    const success = await handleReject(rejectTarget.id, rejectReason)
    setRejectBusy(false)
    if (success) {
      setRejectTarget(null)
      setRejectReason('')
    }
  }

  const statusColors: Record<string, { bg: string; text: string; icon: any }> = {
    pending: { bg: 'bg-[var(--av-warning-soft)]', text: 'text-[var(--av-warning)]', icon: Clock },
    approved: { bg: 'bg-[var(--av-success-soft)]', text: 'text-[var(--av-success)]', icon: CheckCircle },
    rejected: { bg: 'bg-[var(--av-danger-soft)]', text: 'text-[var(--av-danger)]', icon: XCircle },
    cancelled: { bg: 'bg-[var(--av-surface-elevated)]', text: 'text-[var(--av-text)]', icon: XCircle },
  }

  if (loading) return <div className="max-w-6xl mx-auto pb-20"><AvenizeState kind="loading" title="Loading leave records" description="Checking balances, requests and approvals." /></div>
  if (loadError) return <div className="max-w-6xl mx-auto pb-20"><AvenizeState kind="error" title="Leave records are unavailable" description={loadError} action={{ label: 'Try again', onClick: () => void loadData() }} /></div>

  return (
    <div className="max-w-6xl mx-auto pb-20">
      <AvenizePageHeader
        title={<span className="inline-flex items-center gap-3"><CalendarDays size={24} aria-hidden="true" />Leave Management</span>}
        description="Request and manage time off"
      >
        <button
          onClick={() => setShowModal(true)}
          className="min-h-11 flex items-center gap-2 px-4 py-2 rounded-lg bg-[var(--av-primary)] text-[var(--av-on-primary)] text-sm"
        >
          <Plus size={16} />
          Request Leave
        </button>
      </AvenizePageHeader>

      {/* Balance Cards */}
      <div className="grid grid-cols-2 md:grid-cols-4 gap-4 mb-6">
        {balances.map(bal => (
          <div key={bal.leave_type_id} className="bg-[var(--av-surface-elevated)] rounded-xl border border-[var(--av-border)] p-4">
            <div className="flex items-center gap-2 mb-3">
              <div 
                className="w-3 h-3 rounded-full" 
                style={{ backgroundColor: bal.leave_type.color || '#111111' }} 
              />
              <span className="font-medium text-sm">{bal.leave_type.name}</span>
            </div>
            <div className="text-3xl font-bold mb-1">{bal.available_days}</div>
            <div className="text-sm text-[var(--av-text)]">
              of {bal.total_days} days available
            </div>
            <div className="mt-2 flex items-center gap-4 text-xs text-[var(--av-text)]">
              <span>{bal.used_days} used</span>
              {bal.pending_days > 0 && <span className="text-[var(--av-warning)]">{bal.pending_days} pending</span>}
            </div>
          </div>
        ))}
      </div>

      {/* Tabs */}
      {isAdmin && (
        <div className="flex gap-2 mb-6">
          {[
            { key: 'my', label: 'My Requests' },
            { key: 'team', label: 'Team Calendar' },
            { key: 'approvals', label: `Approvals (${pendingApprovals.length})` },
          ].map(t => (
            <button
              key={t.key}
              onClick={() => setTab(t.key as any)}
              className={`px-4 py-2 rounded-lg text-sm font-medium ${
                tab === t.key 
                  ? 'bg-[var(--av-primary, #111111)] text-white' 
                  : 'bg-[var(--av-surface-elevated)] border border-[var(--av-border)]'
              }`}
            >
              {t.label}
            </button>
          ))}
        </div>
      )}

      {/* My Requests Tab */}
      {(tab === 'my' || !isAdmin) && (
        <div className="bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] overflow-hidden">
          <div className="p-4 border-b border-[var(--av-border)]">
            <h2 className="font-semibold">My Leave Requests</h2>
          </div>

          {loading ? (
            <div className="p-12 text-center text-[var(--av-text)]">
              <RefreshCw size={24} className="mx-auto animate-spin mb-2" />
              Loading...
            </div>
          ) : requests.length === 0 ? (
            <div className="p-12 text-center text-[var(--av-text)]">
              <Calendar size={48} className="mx-auto mb-4 text-[var(--av-text-muted)]" />
              <p className="font-medium mb-2">No leave requests</p>
              <p className="text-sm">Request your first leave to get started</p>
            </div>
          ) : (
            <div className="divide-y divide-black/[0.06]">
              {requests.map(req => {
                const status = statusColors[req.status] || statusColors.pending
                const StatusIcon = status.icon

                return (
                  <div key={req.id} className="p-4 hover:bg-[var(--av-surface-2)]">
                    <div className="flex items-start gap-4">
                      <div 
                        className="w-10 h-10 rounded-lg flex items-center justify-center text-white"
                        style={{ backgroundColor: req.leave_type.color || '#111111' }}
                      >
                        <Calendar size={18} />
                      </div>
                      <div className="flex-1">
                        <div className="flex items-center justify-between">
                          <div className="font-medium">{req.leave_type.name}</div>
                          <span className={`px-2 py-1 rounded-full text-xs font-medium ${status.bg} ${status.text}`}>
                            <StatusIcon size={12} className="inline mr-1" />
                            {req.status}
                          </span>
                        </div>
                        <div className="mt-1 text-sm text-[var(--av-text-secondary)]">
                          {formatDate(req.start_date)} - {formatDate(req.end_date)}
                          <span className="mx-2">•</span>
                          {req.total_days} day{req.total_days > 1 ? 's' : ''}
                        </div>
                        {req.reason && (
                          <div className="mt-2 text-sm text-[var(--av-text)]">{req.reason}</div>
                        )}
                        {req.status === 'rejected' && req.rejection_reason && (
                          <div className="mt-2 p-2 bg-[var(--av-danger-soft)] rounded-lg text-sm text-[var(--av-danger)]">
                            Reason: {req.rejection_reason}
                          </div>
                        )}
                      </div>
                    </div>
                  </div>
                )
              })}
            </div>
          )}
        </div>
      )}

      {/* Approvals Tab (Admin only) */}
      {tab === 'approvals' && isAdmin && (
        <div className="bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] overflow-hidden">
          <div className="p-4 border-b border-[var(--av-border)]">
            <h2 className="font-semibold">Pending Approvals</h2>
          </div>

          {pendingApprovals.length === 0 ? (
            <div className="p-12 text-center text-[var(--av-text)]">
              <CheckCircle size={48} className="mx-auto mb-4 text-[var(--av-success)]" />
              <p className="font-medium mb-2">All caught up!</p>
              <p className="text-sm">No pending leave requests to approve</p>
            </div>
          ) : (
            <div className="divide-y divide-black/[0.06]">
              {pendingApprovals.map(pending => {
                const req = pending.request
                

                return (
                  <div key={pending.id} className="p-4">
                    <div className="flex items-start gap-4">
                      <Avatar name={pending.requester?.full_name || 'Staff'} src={pending.requester?.avatar_url} size={40} className="shrink-0" />
                      <div className="flex-1">
                        <div className="flex items-center justify-between">
                          <div>
                            <div className="font-medium">{pending.requester?.full_name}</div>
                            <div className="text-sm text-[var(--av-text)]">{pending.requester?.email}</div>
                          </div>
                          <div 
                            className="px-2 py-1 rounded-full text-xs font-medium text-white"
                            style={{ backgroundColor: req.leave_type.color || '#111111' }}
                          >
                            {req.leave_type.name}
                          </div>
                        </div>
                        <div className="mt-2 p-3 bg-[var(--av-surface-2)] rounded-lg">
                          <div className="flex items-center gap-4 text-sm">
                            <span>📅 {formatDate(req.start_date)}</span>
                            <span>→</span>
                            <span>📅 {formatDate(req.end_date)}</span>
                            <span className="font-medium">({req.total_days} day{req.total_days > 1 ? 's' : ''})</span>
                          </div>
                          {req.reason && (
                            <p className="mt-2 text-sm text-[var(--av-text-secondary)]">{req.reason}</p>
                          )}
                        </div>
                        <div className="mt-3 flex gap-2">
                          <button
                            onClick={() => handleApprove(pending.id)}
                            className="flex-1 py-2 rounded-lg bg-[var(--av-success-soft)]0 text-white text-sm font-medium flex items-center justify-center gap-2"
                          >
                            <CheckCircle size={16} />
                            Approve
                          </button>
                          <button
                            onClick={() => { setRejectTarget(pending); setRejectReason('') }}
                            className="flex-1 py-2 rounded-lg bg-[var(--av-danger-soft)] text-[var(--av-danger)] text-sm font-medium flex items-center justify-center gap-2"
                          >
                            <XCircle size={16} />
                            Reject
                          </button>
                        </div>
                      </div>
                    </div>
                  </div>
                )
              })}
            </div>
          )}
        </div>
      )}

      {rejectTarget && (
        <AvenizeOverlay
          open
          onOpenChange={(open) => { if (!open && !rejectBusy) setRejectTarget(null) }}
          kind="modal"
          side="center"
          ariaLabel="Reject leave request"
        >
          <div className="av-modal-panel flex w-full max-w-lg flex-col">
            <div className="border-b border-[var(--av-border)] px-6 py-5">
              <h2 id="leave-reject-title" className="text-lg font-semibold text-[var(--av-text)]">Reject leave request</h2>
              <p className="mt-2 text-sm text-[var(--av-text-secondary)]">
                {rejectTarget.requester?.name || rejectTarget.requester?.full_name || 'Employee'} · {formatDate(rejectTarget.request.start_date)} – {formatDate(rejectTarget.request.end_date)}
              </p>
            </div>
            <form
              id="leave-reject-form"
              onSubmit={(event) => { event.preventDefault(); void confirmReject() }}
              className="space-y-4 p-6"
            >
              <label className="block space-y-2 text-sm">
                <span className="font-medium text-[var(--av-text)]">Rejection reason</span>
                <textarea
                  value={rejectReason}
                  onChange={event => setRejectReason(event.target.value)}
                  disabled={rejectBusy}
                  required
                  minLength={8}
                  maxLength={1000}
                  rows={4}
                  placeholder="Explain why this request cannot be approved…"
                  className="w-full rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] p-3 text-[var(--av-text)] disabled:opacity-60"
                />
                <span className="text-xs text-[var(--av-text-muted)]">8–1,000 characters. This reason is saved with the leave decision.</span>
              </label>
            </form>
            <div className="px-6 pb-5">
              <AvenizeActionFooter
                secondary={{ label: 'Cancel', onClick: () => setRejectTarget(null), disabled: rejectBusy }}
                primary={{ label: rejectBusy ? 'Recording…' : 'Record rejection', type: 'submit', form: 'leave-reject-form', loading: rejectBusy, disabled: rejectBusy || rejectReason.trim().length < 8 }}
              />
            </div>
          </div>
        </AvenizeOverlay>
      )}

      {/* Request Leave Modal */}
      {showModal && (
        <LeaveRequestModal
          leaveTypes={balances.map(b => b.leave_type)}
          balances={balances}
          onClose={() => setShowModal(false)}
          onSuccess={() => { setShowModal(false); loadData() }}
        />
      )}
    </div>
  )
}

function LeaveRequestModal({ 
  leaveTypes, balances, onClose, onSuccess 
}: { 
  leaveTypes: LeaveType[]
  balances: LeaveBalance[]
  onClose: () => void
  onSuccess: () => void
}) {
  const { showToast } = useToast()
  const { staff } = useAuth()
  const [form, setForm] = useState({
    leave_type_id: leaveTypes[0]?.id || '',
    start_date: '',
    end_date: '',
    half_day: false,
    half_day_period: 'morning' as 'morning' | 'afternoon',
    reason: '',
  })
  const [submitting, setSubmitting] = useState(false)

  const totalDays = form.start_date && form.end_date 
    ? Math.ceil((new Date(form.end_date).getTime() - new Date(form.start_date).getTime()) / (1000 * 60 * 60 * 24)) + 1
    : 0

  async function handleSubmit(e: React.FormEvent) {
    e.preventDefault()
    if (!staff?.id) return

    setSubmitting(true)
    try {
      if (form.half_day && !['morning', 'afternoon'].includes(form.half_day_period)) {
        showToast('Choose morning or afternoon for a half-day request.', 'error')
        return
      }
      const { data, error } = await supabase.rpc('submit_leave_request', {
        p_business_id: staff.business_id,
        p_leave_type_id: form.leave_type_id,
        p_start_date: form.start_date,
        p_end_date: form.end_date,
        p_half_day: form.half_day,
        p_half_day_period: form.half_day ? form.half_day_period : null,
        p_reason: form.reason.trim() || null,
      })
      if (error) throw error
      const result = Array.isArray(data) ? data[0] : data
      const expectedDays = form.half_day ? 0.5 : totalDays
      if (!result?.request_id || result.status !== 'pending' || Number(result.total_days) !== expectedDays) {
        throw new Error('The server did not confirm the leave request and balance reservation.')
      }

      onSuccess()
    } catch (e) {
      console.error('Failed to submit leave request:', e)
      showToast('That leave request could not be submitted — please try again.', 'error')
    } finally {
      setSubmitting(false)
    }
  }

  return (
      <AvenizeOverlay open onOpenChange={(open) => { if (!open) onClose() }} kind="modal" side="center" ariaLabel="Request Leave">
        <div className="av-modal-panel flex w-full flex-col">
          <div className="flex items-start justify-between gap-4 border-b border-[var(--av-border)] px-6 py-4">
            <h2 className="text-lg font-semibold text-[var(--av-text)]">Request Leave</h2>
            <button
              type="button"
              onClick={onClose}
              aria-label="Close"
              className="inline-flex min-h-[44px] min-w-[44px] shrink-0 items-center justify-center rounded-[var(--av-radius-sm)] text-[var(--av-text-secondary)] transition-colors hover:bg-[var(--av-surface-2)] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)]"
            >
              <X size={18} />
            </button>
          </div>
        <form id="leave-request-form" onSubmit={handleSubmit} className="min-h-0 flex-1 space-y-4 overflow-y-auto px-6 py-5">
          <div>
            <label className="block text-sm font-medium mb-2">Leave Type</label>
            <select
              value={form.leave_type_id}
              onChange={e => setForm({ ...form, leave_type_id: e.target.value })}
              className="w-full px-4 py-3 rounded-xl border border-[var(--av-border)]"
              required
            >
              {leaveTypes.map(type => {
                const bal = balances.find(b => b.leave_type_id === type.id)
                return (
                  <option key={type.id} value={type.id}>
                    {type.name} ({bal?.available_days || 0} days available)
                  </option>
                )
              })}
            </select>
          </div>

          <div className="grid grid-cols-2 gap-4">
            <div>
              <label className="block text-sm font-medium mb-2">Start Date</label>
              <input
                type="date"
                value={form.start_date}
                onChange={e => setForm({ ...form, start_date: e.target.value })}
                className="w-full px-4 py-3 rounded-xl border border-[var(--av-border)]"
                required
              />
            </div>
            <div>
              <label className="block text-sm font-medium mb-2">End Date</label>
              <input
                type="date"
                value={form.end_date}
                onChange={e => setForm({ ...form, end_date: e.target.value })}
                className="w-full px-4 py-3 rounded-xl border border-[var(--av-border)]"
                min={form.start_date}
                required
              />
            </div>
          </div>

          {totalDays === 1 && (
            <div>
              <label className="flex items-center gap-2">
                <input
                  type="checkbox"
                  checked={form.half_day}
                  onChange={e => setForm({ ...form, half_day: e.target.checked })}
                  className="w-4 h-4 rounded"
                />
                <span className="text-sm">Half day only</span>
              </label>
              {form.half_day && (
                <div className="mt-2 flex gap-2">
                  <button
                    type="button"
                    onClick={() => setForm({ ...form, half_day_period: 'morning' })}
                    className={`flex-1 py-2 rounded-lg text-sm ${
                      form.half_day_period === 'morning' 
                        ? 'bg-[var(--av-primary, #111111)] text-white' 
                        : 'bg-[var(--av-surface-2)]'
                    }`}
                  >
                    Morning
                  </button>
                  <button
                    type="button"
                    onClick={() => setForm({ ...form, half_day_period: 'afternoon' })}
                    className={`flex-1 py-2 rounded-lg text-sm ${
                      form.half_day_period === 'afternoon' 
                        ? 'bg-[var(--av-primary, #111111)] text-white' 
                        : 'bg-[var(--av-surface-2)]'
                    }`}
                  >
                    Afternoon
                  </button>
                </div>
              )}
            </div>
          )}

          <div>
            <label className="block text-sm font-medium mb-2">Reason</label>
            <textarea
              value={form.reason}
              onChange={e => setForm({ ...form, reason: e.target.value })}
              className="w-full px-4 py-3 rounded-xl border border-[var(--av-border)] resize-none"
              rows={3}
              placeholder="Brief description for your leave request"
            />
          </div>

          {totalDays > 0 && (
            <div className="p-3 bg-[var(--av-primary-soft)] rounded-lg text-sm text-[var(--av-primary)]">
              <strong>{form.half_day ? 0.5 : totalDays}</strong> day{totalDays !== 1 ? 's' : ''} will be deducted from your balance
            </div>
          )}

              </form>
        <div className="px-6 pb-5">
          <AvenizeActionFooter
            secondary={{ label: 'Cancel', onClick: onClose, disabled: submitting }}
            primary={{ label: 'Submit Request', type: 'submit', form: 'leave-request-form', loading: submitting, disabled: totalDays === 0 }}
          />
        </div>
        </div>
      </AvenizeOverlay>
  )
}
