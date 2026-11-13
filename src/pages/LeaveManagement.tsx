import { formatDate } from '../lib/format'
import { useState, useEffect } from 'react'
import {
  Calendar, Plus, Clock, CheckCircle, XCircle, RefreshCw, CalendarDays, X
} from 'lucide-react'
import { useAuth } from '../lib/AuthContext'
import { useBusiness } from '../lib/BusinessContext'
import { supabase } from '../lib/supabase'
import { AvenizeActionFooter, AvenizeOverlay } from '../components/ui'
import { useToast } from '../components/Toast'
import { Avatar } from '../components/ImageComponents'

interface LeaveType {
  id: string
  name: string
  code: string
  color: string
  days_per_year: number | null
  requires_approval: boolean
  is_paid: boolean
  icon: string
}

interface LeaveBalance {
  leave_type_id: string
  leave_type: LeaveType
  total_days: number | null
  used_days: number
  pending_days: number
  available_days: number | null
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
  const { activeBusinessId, loading: businessLoading } = useBusiness()
  const [activeStaff, setActiveStaff] = useState<{ id: string; role: string } | null>(null)
  const isAdmin = ['owner', 'admin', 'manager'].includes(activeStaff?.role ?? '')
  const { showToast } = useToast()
  const [balances, setBalances] = useState<LeaveBalance[]>([])
  const [requests, setRequests] = useState<LeaveRequest[]>([])
  const [pendingApprovals, setPendingApprovals] = useState<PendingApproval[]>([])
  const [loading, setLoading] = useState(true)
  const [showModal, setShowModal] = useState(false)
  const [showTypeModal, setShowTypeModal] = useState(false)
  const [typeForm, setTypeForm] = useState({ name: '', days_per_year: '', is_paid: true })
  const [typeSubmitting, setTypeSubmitting] = useState(false)
  const canManageLeaveTypes = ['owner', 'admin'].includes(activeStaff?.role ?? '')
  const [tab, setTab] = useState<'my' | 'team' | 'approvals'>('my')

  useEffect(() => {
    let cancelled = false
    async function resolveActiveStaff() {
      if (businessLoading) return
      setActiveStaff(null)
      if (!activeBusinessId || !staff?.user_id) return
      const { data, error } = await supabase
        .from('staff')
        .select('id,role')
        .eq('user_id', staff.user_id)
        .eq('business_id', activeBusinessId)
        .eq('active', true)
        .eq('is_active', true)
        .maybeSingle()
      if (cancelled) return
      if (error) {
        console.error('Could not resolve leave actor in active business:', error)
        setActiveStaff(null)
      } else {
        setActiveStaff(data)
      }
    }
    void resolveActiveStaff()
    return () => { cancelled = true }
  }, [activeBusinessId, businessLoading, staff?.user_id])

  useEffect(() => {
    if (businessLoading) return
    if (activeBusinessId && activeStaff?.id) {
      void loadData()
    } else {
      setBalances([])
      setRequests([])
      setPendingApprovals([])
      setLoading(false)
    }
  }, [activeBusinessId, activeStaff?.id, businessLoading, isAdmin])

  async function loadData() {
    if (!activeBusinessId || !activeStaff?.id) return
    setLoading(true)

    try {
      const currentYear = new Date().getFullYear()

      // Load leave types
      const { data: types } = await supabase
        .from('leave_types')
        .select('*')
        .eq('business_id', activeBusinessId)
        .eq('is_active', true)
        .order('sort_order')

      // Load user's balances
      const { data: userBalances } = await supabase
        .from('leave_balances')
        .select('*')
        .eq('staff_id', activeStaff.id)
        .eq('year', currentYear)

      // Combine balances with leave types
      const balancesWithTypes: LeaveBalance[] = (types || []).map(type => {
        const bal = userBalances?.find(b => b.leave_type_id === type.id)
        const configuredEntitlement = bal && Number(bal.total_days) > 0
          ? Number(bal.total_days)
          : type.days_per_year === null || type.days_per_year === undefined
            ? null
            : Number(type.days_per_year)
        const usedDays = Number(bal?.used_days || 0)
        const pendingDays = Number(bal?.pending_days || 0)
        return {
          leave_type_id: type.id,
          leave_type: type,
          total_days: configuredEntitlement,
          used_days: usedDays,
          pending_days: pendingDays,
          available_days: configuredEntitlement === null
            ? null
            : Math.max(configuredEntitlement - usedDays - pendingDays, 0),
        }
      })
      setBalances(balancesWithTypes)

      // Load user's requests
      const { data: userRequests } = await supabase
        .from('leave_requests')
        .select('*')
        .eq('business_id', activeBusinessId)
        .eq('staff_id', activeStaff.id)
        .order('created_at', { ascending: false })
        .limit(20)

      const requestsWithTypes: LeaveRequest[] = (userRequests || []).map(req => ({
        ...req,
        leave_type: types?.find(t => t.id === req.leave_type_id) || { name: 'Unknown', color: '#666' },
      }))
      setRequests(requestsWithTypes)

      // Load pending approvals (for managers/admins)
      if (isAdmin) {
        const { data: allRequests } = await supabase
          .from('leave_requests')
          .select('*, staff:staff(full_name, email, avatar_url)')
          .eq('business_id', activeBusinessId)
          .eq('status', 'pending')
          .neq('staff_id', activeStaff.id)
          .order('created_at', { ascending: false })

        const pending: PendingApproval[] = (allRequests || []).map(req => ({
          id: req.id,
          request: {
            ...req,
            leave_type: types?.find(t => t.id === req.leave_type_id) || {
            id: req.leave_type_id, name: 'Unknown', code: 'unknown', color: '#666',
            days_per_year: null, requires_approval: true, is_paid: true, icon: 'calendar',
          },
          },
          requester: req.staff,
        }))
        setPendingApprovals(pending)
      } else {
        setPendingApprovals([])
      }
    } catch (e) {
      console.error('Failed to load leave data:', e)
    } finally {
      setLoading(false)
    }
  }

  async function handleCreateLeaveType() {
    if (!activeBusinessId || !typeForm.name.trim()) {
      showToast('Enter a leave type name.', 'error')
      return
    }
    const days = typeForm.days_per_year.trim() ? Number(typeForm.days_per_year) : null
    if (days !== null && (!Number.isInteger(days) || days < 1 || days > 366)) {
      showToast('Annual allowance must be between 1 and 366 days, or blank for unlimited.', 'error')
      return
    }
    setTypeSubmitting(true)
    const { error } = await supabase.rpc('create_leave_type', {
      p_business_id: activeBusinessId,
      p_name: typeForm.name.trim(),
      p_days_per_year: days,
      p_is_paid: typeForm.is_paid,
    })
    setTypeSubmitting(false)
    if (error) {
      showToast('Could not create leave type: ' + error.message, 'error')
      return
    }
    setTypeForm({ name: '', days_per_year: '', is_paid: true })
    setShowTypeModal(false)
    showToast('Leave type created', 'success')
    void loadData()
  }

  async function handleApprove(requestId: string) {
    if (!activeStaff?.id) return
    const pending = pendingApprovals.find(item => item.id === requestId)
    if (!pending || pending.request.status !== 'pending') {
      showToast('This request can no longer be approved.', 'error')
      return
    }
    const { error } = await supabase.rpc('approve_leave_request', {
      p_request_id: requestId,
      p_approved_by: activeStaff.id,
      p_comments: null,
    })
    if (error) {
      showToast('Failed to approve request: ' + error.message, 'error')
      return
    }
    showToast('Leave request approved and balance updated', 'success')
    void loadData()
  }

  async function handleReject(requestId: string, reason: string) {
    if (!activeStaff?.id) return
    const pending = pendingApprovals.find(item => item.id === requestId)
    if (!pending || pending.request.status !== 'pending') {
      showToast('This request can no longer be rejected.', 'error')
      return
    }
    const { error } = await supabase.rpc('reject_leave_request', {
      p_request_id: requestId,
      p_rejected_by: activeStaff.id,
      p_reason: reason,
    })
    if (error) {
      showToast('Failed to reject request: ' + error.message, 'error')
      return
    }
    showToast('Leave request rejected and pending balance released', 'success')
    void loadData()
  }

  const statusColors: Record<string, { bg: string; text: string; icon: any }> = {
    pending: { bg: 'bg-[var(--av-warning-soft)]', text: 'text-[var(--av-warning)]', icon: Clock },
    approved: { bg: 'bg-[var(--av-success-soft)]', text: 'text-[var(--av-success)]', icon: CheckCircle },
    rejected: { bg: 'bg-[var(--av-danger-soft)]', text: 'text-[var(--av-danger)]', icon: XCircle },
    cancelled: { bg: 'bg-white', text: 'text-black', icon: XCircle },
  }

  return (
    <div className="max-w-6xl mx-auto pb-20">
      {/* Header */}
      <div className="flex items-center justify-between mb-6">
        <div className="flex items-center gap-3">
          <div className="w-12 h-12 rounded-xl bg-[var(--av-warning)] flex items-center justify-center">
            <CalendarDays size={24} className="text-white" />
          </div>
          <div>
            <h1 className="text-2xl font-bold text-black">Leave Management</h1>
            <p className="text-sm text-black">Request and manage time off</p>
          </div>
        </div>
        <div className="flex items-center gap-2">
          {canManageLeaveTypes && (
            <button
              onClick={() => setShowTypeModal(true)}
              className="flex items-center gap-2 px-3 py-2 rounded-lg border border-black/10 text-sm"
            >
              <Plus size={15} /> Add Leave Type
            </button>
          )}
          <button
            onClick={() => setShowModal(true)}
            disabled={!activeStaff?.id || balances.length === 0}
            className="flex items-center gap-2 px-4 py-2 rounded-lg bg-[var(--av-primary, #111111)] text-white text-sm disabled:opacity-50 disabled:cursor-not-allowed"
          >
            <Plus size={16} />
            Request Leave
          </button>
        </div>
      </div>

      {balances.length === 0 && (
        <div className="mb-6 rounded-xl border border-dashed border-black/15 p-5 text-sm text-black">
          No leave types are configured for this business yet.
          {canManageLeaveTypes ? ' Add a leave type to enable requests.' : ' Ask a business owner or admin to configure leave types.'}
        </div>
      )}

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
            <div className="text-3xl font-bold mb-1">{bal.available_days === null ? '∞' : bal.available_days}</div>
            <div className="text-sm text-black">
              {bal.total_days === null ? 'Unlimited allowance' : 'of ' + bal.total_days + ' days available'}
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
      {showTypeModal && (
        <AvenizeOverlay open onOpenChange={(open) => { if (!open) setShowTypeModal(false) }} kind="modal" side="center" ariaLabel="Add Leave Type">
          <div className="bg-white rounded-2xl p-6 w-full max-w-md">
            <div className="flex items-center justify-between mb-5">
              <h2 className="text-lg font-bold">Add Leave Type</h2>
              <button type="button" onClick={() => setShowTypeModal(false)} aria-label="Close"><X size={18} /></button>
            </div>
            <label className="block text-sm font-medium mb-1">Name</label>
            <input
              value={typeForm.name}
              onChange={e => setTypeForm(prev => ({ ...prev, name: e.target.value }))}
              placeholder="e.g. Annual Leave"
              maxLength={120}
              className="w-full rounded-lg border border-black/15 px-3 py-2 mb-4"
            />
            <label className="block text-sm font-medium mb-1">Annual allowance</label>
            <input
              type="number"
              min="1"
              max="366"
              value={typeForm.days_per_year}
              onChange={e => setTypeForm(prev => ({ ...prev, days_per_year: e.target.value }))}
              placeholder="Blank means unlimited"
              className="w-full rounded-lg border border-black/15 px-3 py-2 mb-4"
            />
            <label className="flex items-center gap-2 text-sm mb-5">
              <input
                type="checkbox"
                checked={typeForm.is_paid}
                onChange={e => setTypeForm(prev => ({ ...prev, is_paid: e.target.checked }))}
              />
              Paid leave
            </label>
            <button
              onClick={() => void handleCreateLeaveType()}
              disabled={typeSubmitting || !typeForm.name.trim()}
              className="w-full rounded-lg bg-[var(--av-primary, #111111)] text-white py-2 disabled:opacity-50"
            >
              {typeSubmitting ? 'Saving…' : 'Create Leave Type'}
            </button>
          </div>
        </AvenizeOverlay>
      )}

      {showModal && (
        <LeaveRequestModal
          leaveTypes={balances.map(b => b.leave_type)}
          businessId={activeBusinessId ?? ''}
          staffId={activeStaff?.id ?? ''}
          onClose={() => setShowModal(false)}
          onSuccess={() => { setShowModal(false); void loadData() }}
        />
      )}
    </div>
  )
}

function LeaveRequestModal({
  leaveTypes, businessId, staffId, onClose, onSuccess
}: {
  leaveTypes: LeaveType[]
  businessId: string
  staffId: string
  onClose: () => void
  onSuccess: () => void
}) {
  const { showToast } = useToast()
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
    ? Math.floor((Date.parse(form.end_date + 'T00:00:00Z') - Date.parse(form.start_date + 'T00:00:00Z')) / 86400000) + 1
    : 0

  async function handleSubmit(e: React.FormEvent) {
    e.preventDefault()
    if (!businessId || !staffId || !form.leave_type_id) {
      showToast('A valid business, staff identity, and leave type are required.', 'error')
      return
    }
    if (!form.start_date || !form.end_date || !Number.isFinite(totalDays) || totalDays <= 0 || new Date(form.end_date) < new Date(form.start_date)) {
      showToast('Choose a valid leave date range.', 'error')
      return
    }
    if (form.half_day && form.start_date !== form.end_date) {
      showToast('A half-day request must use a single date.', 'error')
      return
    }
    if (form.start_date.slice(0, 4) !== form.end_date.slice(0, 4)) {
      showToast('A leave request must stay within one calendar year.', 'error')
      return
    }

    setSubmitting(true)
    try {
      const requestedDays = form.half_day ? 0.5 : totalDays
      const { error } = await supabase.rpc('create_leave_request', {
        p_business_id: businessId,
        p_leave_type_id: form.leave_type_id,
        p_start_date: form.start_date,
        p_end_date: form.end_date,
        p_total_days: requestedDays,
        p_half_day: form.half_day,
        p_half_day_period: form.half_day ? form.half_day_period : null,
        p_reason: form.reason,
      })
      if (error) { showToast('Failed to save: ' + error.message, 'error'); return }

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
