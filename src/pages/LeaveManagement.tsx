import { formatDate } from '../lib/format'
import { useState, useEffect } from 'react'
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
  staff_id: string
  business_id: string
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
  const isAdmin = staff?.role === 'owner' || staff?.role === 'admin'
  const { showToast } = useToast()
  const [balances, setBalances] = useState<LeaveBalance[]>([])
  const [requests, setRequests] = useState<LeaveRequest[]>([])
  const [pendingApprovals, setPendingApprovals] = useState<PendingApproval[]>([])
  const [loading, setLoading] = useState(true)
  const [loadError, setLoadError] = useState<string | null>(null)
  const [showModal, setShowModal] = useState(false)
  const [tab, setTab] = useState<'my' | 'team' | 'approvals'>('my')

  useEffect(() => {
    loadData()
  }, [staff?.business_id, staff?.id])

  async function loadData() {
    if (!staff?.business_id || !staff?.id) {
      setLoadError('Choose a business workspace and sign in again to view leave records.')
      setLoading(false)
      return
    }
    setLoading(true)
    setLoadError(null)

    try {
      const currentYear = new Date().getFullYear()

      // Load leave types
      const { data: types, error: typesError } = await supabase
        .from('leave_types')
        .select('*')
        .eq('business_id', staff.business_id)
        .eq('is_active', true)
        .order('sort_order')
      if (typesError) throw typesError

      // Load user's balances
      const { data: userBalances, error: balancesError } = await supabase
        .from('leave_balances')
        .select('*')
        .eq('staff_id', staff.id)
        .eq('year', currentYear)
      if (balancesError) throw balancesError

      // Combine balances with leave types
      const balancesWithTypes: LeaveBalance[] = (types || []).map(type => {
        const bal = userBalances?.find(b => b.leave_type_id === type.id)
        return {
          leave_type_id: type.id,
          leave_type: type,
          total_days: bal?.total_days || type.days_per_year || 0,
          used_days: bal?.used_days || 0,
          pending_days: bal?.pending_days || 0,
          available_days: (bal?.total_days || type.days_per_year || 0) - (bal?.used_days || 0) - (bal?.pending_days || 0),
        }
      })
      setBalances(balancesWithTypes)

      // Load user's requests
      const { data: userRequests, error: requestsError } = await supabase
        .from('leave_requests')
        .select('*')
        .eq('staff_id', staff.id)
        .order('created_at', { ascending: false })
        .limit(20)
      if (requestsError) throw requestsError

      const requestsWithTypes: LeaveRequest[] = (userRequests || []).map(req => ({
        ...req,
        leave_type: types?.find(t => t.id === req.leave_type_id) || { name: 'Unknown', color: '#666' },
      }))
      setRequests(requestsWithTypes)

      // Load pending approvals (for managers/admins)
      if (isAdmin) {
        const { data: allRequests, error: approvalsError } = await supabase
          .from('leave_requests')
          .select('*, staff:staff(full_name, email, avatar_url)')
          .eq('status', 'pending')
          .order('created_at', { ascending: false })
        if (approvalsError) throw approvalsError

        const pending: PendingApproval[] = (allRequests || []).map(req => ({
          id: req.id,
          request: {
            ...req,
            leave_type: types?.find(t => t.id === req.leave_type_id) || { name: 'Unknown', color: '#666' },
          },
          requester: req.staff,
        }))
        setPendingApprovals(pending)
      }
    } catch (e) {
      console.error('Failed to load leave data:', e)
      setLoadError('Leave balances, requests, or approvals could not be loaded. The page will not treat missing data as an empty leave record.')
    } finally {
      setLoading(false)
    }
  }

  async function handleApprove(requestId: string) {
    try {
      const req = pendingApprovals.find(item => item.id === requestId)?.request
      // Approval rows come from pendingApprovals, not the current user's own
      // request list. The requester's staff_id is the balance owner.
      if (!req || req.status !== 'pending' || req.business_id !== staff?.business_id) {
        showToast('This request can no longer be approved.', 'error')
        return
      }

      const { data: approvedRow, error: updateError } = await supabase.from('leave_requests').update({
        status: 'approved',
        approved_by: staff?.id,
        approved_at: new Date().toISOString(),
      }).eq('id', requestId).eq('business_id', staff.business_id).eq('status', 'pending').select('id').maybeSingle()

      if (updateError || !approvedRow) {
        showToast('Failed to approve request. Please try again.', 'error')
        return
      }

      // Only decrement the balance once the approval has actually committed.
      const { error: balError } = await supabase.rpc('update_leave_balance', {
        p_staff_id: req.staff_id,
        p_leave_type_id: req.leave_type_id,
        p_days: req.total_days,
        p_type: 'approve',
      })
      if (balError) {
        console.error('update_leave_balance RPC failed:', balError)
        showToast('Approved, but the leave balance could not be updated. Please contact an admin.', 'error')
      } else {
        showToast('Leave request approved', 'success')
      }

      loadData()
    } catch (e) {
      console.error('Failed to approve:', e)
      showToast('Failed to approve request. Please try again.', 'error')
    }
  }

  async function handleReject(requestId: string, reason: string) {
    try {
      const req = pendingApprovals.find(item => item.id === requestId)?.request
      if (!req || req.status !== 'pending' || req.business_id !== staff?.business_id) {
        showToast('This request can no longer be rejected.', 'error')
        return
      }
      const { data: rejectedRow, error: updateError } = await supabase.from('leave_requests').update({
        status: 'rejected',
        rejection_reason: reason,
        approved_by: staff?.id,
        approved_at: new Date().toISOString(),
      }).eq('id', requestId).eq('business_id', staff.business_id).eq('status', 'pending').select('id').maybeSingle()

      if (updateError || !rejectedRow) {
        showToast('Failed to reject request. Please try again.', 'error')
        return
      }
      const { error: balanceError } = await supabase.rpc('update_leave_balance', {
        p_staff_id: req.staff_id,
        p_leave_type_id: req.leave_type_id,
        p_days: req.total_days,
        p_type: 'reject',
      })
      if (balanceError) {
        console.error('update_leave_balance rejection failed:', balanceError)
        showToast('Request rejected, but the pending balance could not be adjusted. Please contact an admin.', 'error')
      } else {
        showToast('Leave request rejected', 'success')
      }
      loadData()
    } catch (e) {
      console.error('Failed to reject:', e)
      showToast('Failed to reject request. Please try again.', 'error')
    }
  }

  const statusColors: Record<string, { bg: string; text: string; icon: any }> = {
    pending: { bg: 'bg-[var(--av-warning-soft)]', text: 'text-[var(--av-warning)]', icon: Clock },
    approved: { bg: 'bg-[var(--av-success-soft)]', text: 'text-[var(--av-success)]', icon: CheckCircle },
    rejected: { bg: 'bg-[var(--av-danger-soft)]', text: 'text-[var(--av-danger)]', icon: XCircle },
    cancelled: { bg: 'bg-white', text: 'text-black', icon: XCircle },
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
          <div key={bal.leave_type_id} className="bg-white rounded-xl border border-black/[0.06] p-4">
            <div className="flex items-center gap-2 mb-3">
              <div 
                className="w-3 h-3 rounded-full" 
                style={{ backgroundColor: bal.leave_type.color || '#111111' }} 
              />
              <span className="font-medium text-sm">{bal.leave_type.name}</span>
            </div>
            <div className="text-3xl font-bold mb-1">{bal.available_days}</div>
            <div className="text-sm text-black">
              of {bal.total_days} days available
            </div>
            <div className="mt-2 flex items-center gap-4 text-xs text-black">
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
                  : 'bg-white border border-black/10'
              }`}
            >
              {t.label}
            </button>
          ))}
        </div>
      )}

      {/* My Requests Tab */}
      {(tab === 'my' || !isAdmin) && (
        <div className="bg-white rounded-2xl border border-black/[0.06] overflow-hidden">
          <div className="p-4 border-b border-black/[0.06]">
            <h2 className="font-semibold">My Leave Requests</h2>
          </div>

          {loading ? (
            <div className="p-12 text-center text-black">
              <RefreshCw size={24} className="mx-auto animate-spin mb-2" />
              Loading...
            </div>
          ) : requests.length === 0 ? (
            <div className="p-12 text-center text-black">
              <Calendar size={48} className="mx-auto mb-4 text-black/50" />
              <p className="font-medium mb-2">No leave requests</p>
              <p className="text-sm">Request your first leave to get started</p>
            </div>
          ) : (
            <div className="divide-y divide-black/[0.06]">
              {requests.map(req => {
                const status = statusColors[req.status] || statusColors.pending
                const StatusIcon = status.icon

                return (
                  <div key={req.id} className="p-4 hover:bg-black/10">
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
                        <div className="mt-1 text-sm text-black/60">
                          {formatDate(req.start_date)} - {formatDate(req.end_date)}
                          <span className="mx-2">•</span>
                          {req.total_days} day{req.total_days > 1 ? 's' : ''}
                        </div>
                        {req.reason && (
                          <div className="mt-2 text-sm text-black">{req.reason}</div>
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
        <div className="bg-white rounded-2xl border border-black/[0.06] overflow-hidden">
          <div className="p-4 border-b border-black/[0.06]">
            <h2 className="font-semibold">Pending Approvals</h2>
          </div>

          {pendingApprovals.length === 0 ? (
            <div className="p-12 text-center text-black">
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
                            <div className="text-sm text-black">{pending.requester?.email}</div>
                          </div>
                          <div 
                            className="px-2 py-1 rounded-full text-xs font-medium text-white"
                            style={{ backgroundColor: req.leave_type.color || '#111111' }}
                          >
                            {req.leave_type.name}
                          </div>
                        </div>
                        <div className="mt-2 p-3 bg-black/[0.02] rounded-lg">
                          <div className="flex items-center gap-4 text-sm">
                            <span>📅 {formatDate(req.start_date)}</span>
                            <span>→</span>
                            <span>📅 {formatDate(req.end_date)}</span>
                            <span className="font-medium">({req.total_days} day{req.total_days > 1 ? 's' : ''})</span>
                          </div>
                          {req.reason && (
                            <p className="mt-2 text-sm text-black/60">{req.reason}</p>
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
                            onClick={() => {
                              const reason = prompt('Rejection reason:')
                              if (reason) handleReject(pending.id, reason)
                            }}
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

  const selectedBalance = balances.find(b => b.leave_type_id === form.leave_type_id)
  const totalDays = form.start_date && form.end_date 
    ? Math.ceil((new Date(form.end_date).getTime() - new Date(form.start_date).getTime()) / (1000 * 60 * 60 * 24)) + 1
    : 0

  async function handleSubmit(e: React.FormEvent) {
    e.preventDefault()
    if (!staff?.id) return

    setSubmitting(true)
    try {
      const { error } = await supabase.from('leave_requests').insert({
        // business_id is NOT NULL (002_frontend_compat.sql). Omitting it made
        // every leave request from this page fail with
        // 'null value in column "business_id"'.
        business_id: staff.business_id,
        staff_id: staff.id,
        leave_type_id: form.leave_type_id,
        start_date: form.start_date,
        end_date: form.end_date,
        total_days: form.half_day ? 0.5 : totalDays,
        half_day: form.half_day,
        half_day_period: form.half_day ? form.half_day_period : null,
        reason: form.reason,
        status: 'pending',
      })
      if (error) { showToast('Failed to save: ' + error.message, 'error'); return }

      // Update pending balance
      if (selectedBalance) {
        const { error } = await supabase.from('leave_balances').upsert({
          staff_id: staff.id,
          leave_type_id: form.leave_type_id,
          year: new Date().getFullYear(),
          pending_days: (selectedBalance.pending_days || 0) + (form.half_day ? 0.5 : totalDays),
        }, {
          onConflict: 'staff_id,leave_type_id,year',
        })
        if (error) { showToast('Failed to save: ' + error.message, 'error'); return }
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
              className="w-full px-4 py-3 rounded-xl border border-black/10"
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
                className="w-full px-4 py-3 rounded-xl border border-black/10"
                required
              />
            </div>
            <div>
              <label className="block text-sm font-medium mb-2">End Date</label>
              <input
                type="date"
                value={form.end_date}
                onChange={e => setForm({ ...form, end_date: e.target.value })}
                className="w-full px-4 py-3 rounded-xl border border-black/10"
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
                        : 'bg-black/10'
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
                        : 'bg-black/10'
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
              className="w-full px-4 py-3 rounded-xl border border-black/10 resize-none"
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
