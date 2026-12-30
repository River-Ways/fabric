import { formatDate as formatDateLocale, formatCurrency as formatCurrencyLocale } from '../lib/format'
import { useState, useEffect } from 'react'
import { supabase } from '../lib/supabase'
import { useAuth } from '../lib/AuthContext'
import { useToast } from '../components/Toast'
import EmptyState from '../components/EmptyState'
import { 
  CheckCircle, Clock, DollarSign, Calendar, ShoppingCart, FileText,
  Check, X
} from 'lucide-react'
import type { ApprovalRequest } from '../lib/approvalWorkflow'
import { APPROVAL_TYPE_LABELS } from '../lib/approvalWorkflow'

export default function Approvals() {
  const { staff, loading: authLoading, staffChecked, membership } = useAuth()
  const { showToast } = useToast()
  const [pending, setPending] = useState<ApprovalRequest[]>([])
  const [history, setHistory] = useState<ApprovalRequest[]>([])
  const [loading, setLoading] = useState(true)
  const [loadError, setLoadError] = useState<string | null>(null)
  const [selectedRequest, setSelectedRequest] = useState<ApprovalRequest | null>(null)
  const [actionComment, setActionComment] = useState('')
  const [processing, setProcessing] = useState(false)
  const [filterType, setFilterType] = useState<string>('all')

  useEffect(() => {
    loadApprovals()
  }, [staff?.business_id, staff?.role])

  const loadApprovals = async () => {
    if (!staff?.business_id || !staff?.role) {
      setPending([])
      setHistory([])
      setLoading(false)
      return
    }
    
    setLoading(true)
    setLoadError(null)
    
    try {
      // Get pending approvals based on role
      const { data: pendingData, error: pendingError } = await supabase
        .from('approval_requests')
        .select('*')
        .eq('business_id', staff.business_id)
        .eq('status', 'pending')
        .order('created_at', { ascending: true })
      if (pendingError) throw pendingError
      
      // Get history
      const { data: historyData, error: historyError } = await supabase
        .from('approval_requests')
        .select('*')
        .eq('business_id', staff.business_id)
        .in('status', ['approved', 'rejected'])
        .order('updated_at', { ascending: false })
        .limit(20)
      if (historyError) throw historyError

      setPending(pendingData || [])
      setHistory(historyData || [])
    } catch (error) {
      console.error('Failed to load approvals:', error)
      setLoadError('Approvals could not be loaded. Check your connection and try again.')
    }
    
    setLoading(false)
  }

  const handleApprove = async (request: ApprovalRequest) => {
    setProcessing(true)
    try {
      // The database owns actor resolution, authority checks, row locking,
      // audit insertion and status transition in one transaction.
      const { data: decisionData, error } = await supabase.rpc('decide_approval', {
        p_approval_id: request.id,
        p_action: 'approve',
        p_comment: actionComment,
      })
      if (error) throw error

      // The database event dispatcher starts the action protocol from the
      // committed final-approval event. The browser does not perform a second
      // write that could be lost if the page closes after the decision.
      const decision = decisionData as { follow_up_error?: boolean } | null
      if (decision?.follow_up_error) {
        showToast(
          'Approval was saved. A follow-up action is delayed and queued for retry; contact an administrator if it remains unresolved.',
          'info',
        )
      }

      await loadApprovals()
      setSelectedRequest(null)
      setActionComment('')
    } catch (error) {
      console.error('Failed to approve:', error)
      const msg = error instanceof Error ? error.message : String(error)
      showToast(msg.includes('Approval blocked') ? msg : 'Failed to approve. Please try again.', 'error')
    } finally {
      setProcessing(false)
    }
  }

  const handleReject = async (request: ApprovalRequest) => {
    if (!confirm('Are you sure you want to reject this request?')) return

    setProcessing(true)
    try {
      // Rejection and its audit action are committed or rolled back together.
      const { data: decisionData, error } = await supabase.rpc('decide_approval', {
        p_approval_id: request.id,
        p_action: 'reject',
        p_comment: actionComment,
      })
      if (error) throw error
      const decision = decisionData as { follow_up_error?: boolean } | null
      if (decision?.follow_up_error) {
        showToast(
          'Rejection was saved. A follow-up workflow is delayed and queued for retry; contact an administrator if it remains unresolved.',
          'info',
        )
      }

      await loadApprovals()
      setSelectedRequest(null)
      setActionComment('')
    } catch (error) {
      console.error('Failed to reject:', error)
      const msg = error instanceof Error ? error.message : String(error)
      showToast(msg.includes('Rejection blocked') ? msg : 'Failed to reject. Please try again.', 'error')
    } finally {
      setProcessing(false)
    }
  }

  const getTypeIcon = (type: string) => {
    switch (type) {
      case 'expense': return DollarSign
      case 'leave': return Calendar
      case 'purchase_order': return ShoppingCart
      case 'invoice': return FileText
      default: return FileText
    }
  }

  const formatDate = (date: string) => {
    return formatDateLocale(date, {
      month: 'short',
      day: 'numeric',
      hour: '2-digit',
      minute: '2-digit',
    })
  }

  const formatCurrency = (amount: number) => {
    return formatCurrencyLocale(amount, 'NGN')
  }

  const filteredPending = pending.filter(r => {
    if (filterType !== 'all' && r.type !== filterType) return false
    return true
  })

  const filteredHistory = history.filter(r => {
    if (filterType !== 'all' && r.type !== filterType) return false
    return true
  })

  if (authLoading || !staffChecked || (loading && membership === 'member')) {
    return (
      <div className="flex items-center justify-center h-64" role="status" aria-label="Loading approvals">
        <div className="w-8 h-8 border-2 border-[var(--av-text)] border-t-transparent rounded-full animate-spin" />
      </div>
    )
  }

  if (membership !== 'member' || !staff?.business_id || !staff.role) {
    const message = membership === 'error'
      ? 'Your business membership could not be verified. Please refresh and try again.'
      : membership === 'deactivated'
        ? 'This staff membership is inactive. Contact your business administrator if you need access.'
        : 'Approvals are available after you join an active business workspace.'
    return (
      <div className="p-6" role="alert">
        <h1 className="text-xl font-bold text-[var(--av-text)]">Approvals</h1>
        <p className="mt-2 text-sm text-[var(--av-text)]">{message}</p>
      </div>
    )
  }

  if (loading) {
    return (
      <div className="flex items-center justify-center h-64" role="status" aria-label="Loading approvals">
        <div className="w-8 h-8 border-2 border-[var(--av-text)] border-t-transparent rounded-full animate-spin" />
      </div>
    )
  }

  return (
    <div className="pb-20">
      {loadError && (
        <div role="alert" className="mb-4 rounded-xl border border-[var(--av-danger)] bg-[var(--av-danger-soft)] p-4 text-sm text-[var(--av-text)]">
          <p>{loadError}</p>
          <button
            type="button"
            onClick={loadApprovals}
            className="mt-2 font-semibold underline"
          >
            Try again
          </button>
        </div>
      )}
      <div className="flex flex-col md:flex-row md:items-center justify-between gap-4 mb-6">
        <div>
          <h1 className="text-xl font-bold text-[var(--av-text)]">Approvals</h1>
          <p className="text-sm text-[var(--av-text)]">
            {pending.length} pending request{pending.length !== 1 ? 's' : ''}
          </p>
        </div>
        
        <div className="flex gap-3">
          <select
            value={filterType}
            onChange={e => setFilterType(e.target.value)}
            className="px-4 py-2 rounded-xl border border-[var(--av-border-strong)] text-sm"
          >
            <option value="all">All Types</option>
            <option value="expense">Expenses</option>
            <option value="leave">Leave</option>
            <option value="purchase_order">Purchase Orders</option>
          </select>
        </div>
      </div>

      {/* Pending Requests */}
      <div className="space-y-4 mb-8">
        <h2 className="text-sm font-semibold text-[var(--av-text)] uppercase tracking-wide">
          Pending Approval
        </h2>
        
        {filteredPending.length === 0 ? (
          <EmptyState
            icon={CheckCircle}
            title="No pending approvals"
            description="You're all caught up. New requests will appear here."
            gamified
            milestone="A clear queue"
            hint="Approvals arrive here when expenses, leave, and purchases need your decision."
            tip="Set up approval chains in Settings so requests route to the right person automatically."
          />
        ) : (
          <div className="space-y-3">
            {filteredPending.map(request => {
              const TypeIcon = getTypeIcon(request.type)
              return (
                <div
                  key={request.id}
                  className="bg-[var(--av-surface-elevated)] rounded-xl hover:shadow-md transition-shadow"
                >
                  <div className="flex items-start gap-4">
                    <div className="w-12 h-12 rounded-xl bg-[var(--av-warning-soft)] flex items-center justify-center flex-shrink-0">
                      <TypeIcon size={24} className="text-[var(--av-warning)]" />
                    </div>
                    
                    <div className="flex-1 min-w-0">
                      <div className="flex items-start justify-between gap-2">
                        <div>
                          <h3 className="font-semibold text-[var(--av-text)]">{request.entity_name}</h3>
                          <p className="text-sm text-[var(--av-text)] mt-0.5">
                            Requested by {request.requester || 'Unknown'}
                          </p>
                        </div>
                        <span className={`px-3 py-1 rounded-full text-xs font-medium bg-[var(--av-warning-soft)] text-[var(--av-warning)]`}>
                          Level {request.current_level}
                        </span>
                      </div>
                      
                      <div className="flex items-center gap-4 mt-3">
                        {request.amount && (
                          <span className="text-lg font-bold text-[var(--av-text)]">
                            {formatCurrency(request.amount)}
                          </span>
                        )}
                        <span className="text-sm text-[var(--av-text)]">
                          {APPROVAL_TYPE_LABELS[request.type]}
                        </span>
                        <span className="text-sm text-[var(--av-text)]">
                          {formatDate(request.created_at)}
                        </span>
                      </div>
                      
                      <div className="flex items-center gap-2 mt-4">
                        <button
                          onClick={() => handleApprove(request)}
                          disabled={processing}
                          className="flex-1 flex items-center justify-center gap-2 px-4 py-2.5 bg-emerald-600 text-white rounded-xl font-medium text-sm hover:bg-emerald-700 disabled:opacity-50"
                        >
                          <Check size={18} />
                          Approve
                        </button>
                        <button
                          onClick={() => handleReject(request)}
                          disabled={processing}
                          className="flex-1 flex items-center justify-center gap-2 px-4 py-2.5 border border-[var(--av-border-strong)] text-[var(--av-text)] rounded-xl font-medium text-sm hover:bg-[var(--av-surface)] disabled:opacity-50"
                        >
                          <X size={18} />
                          Reject
                        </button>
                        <button
                          onClick={() => setSelectedRequest(request)}
                          className="px-4 py-2.5 border border-[var(--av-border-strong)] text-[var(--av-text)] rounded-xl text-sm hover:bg-[var(--av-surface)]"
                        >
                          View Details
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

      {/* History */}
      <div className="space-y-4">
        <h2 className="text-sm font-semibold text-[var(--av-text)] uppercase tracking-wide">
          Recent History
        </h2>
        
        {filteredHistory.length === 0 ? (
          <div className="bg-[var(--av-surface-elevated)] rounded-xl border border-[var(--av-border-strong)] p-8 text-center">
            <Clock size={48} className="mx-auto text-[var(--av-text)] mb-4" />
            <p className="text-[var(--av-text)]">No approval history yet</p>
          </div>
        ) : (
          <div className="bg-[var(--av-surface-elevated)] rounded-xl border border-[var(--av-border-strong)] overflow-hidden">
            <table className="w-full">
              <thead className="bg-[var(--av-surface)] border-b border-[var(--av-border-strong)]">
                <tr>
                  <th className="px-4 py-3 text-left text-xs font-semibold text-[var(--av-text)] uppercase">Item</th>
                  <th className="px-4 py-3 text-left text-xs font-semibold text-[var(--av-text)] uppercase">Requested By</th>
                  <th className="px-4 py-3 text-left text-xs font-semibold text-[var(--av-text)] uppercase">Amount</th>
                  <th className="px-4 py-3 text-left text-xs font-semibold text-[var(--av-text)] uppercase">Status</th>
                  <th className="px-4 py-3 text-left text-xs font-semibold text-[var(--av-text)] uppercase">Date</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-[var(--av-border)]">
                {filteredHistory.map(request => (
                  <tr key={request.id} className="hover:bg-[var(--av-surface)]">
                    <td className="px-4 py-3">
                      <p className="font-medium text-[var(--av-text)]">{request.entity_name}</p>
                      <p className="text-xs text-[var(--av-text)]">{APPROVAL_TYPE_LABELS[request.type]}</p>
                    </td>
                    <td className="px-4 py-3 text-sm text-[var(--av-text)]">
                      {request.requester || 'Unknown'}
                    </td>
                    <td className="px-4 py-3 text-sm font-medium text-[var(--av-text)]">
                      {request.amount ? formatCurrency(request.amount) : '-'}
                    </td>
                    <td className="px-4 py-3">
                      <span className={`px-2 py-1 rounded-full text-xs font-medium ${
                        request.status === 'approved' 
                          ? 'bg-emerald-100 text-emerald-700'
                          : 'bg-[var(--av-danger-soft)] text-[var(--av-danger)]'
                      }`}>
                        {request.status === 'approved' ? 'Approved' : 'Rejected'}
                      </span>
                    </td>
                    <td className="px-4 py-3 text-sm text-[var(--av-text)]">
                      {formatDate(request.updated_at)}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </div>

      {/* Detail Modal */}
      {selectedRequest && (
        <div 
          className="fixed inset-0 bg-black/50 z-50 flex items-center justify-center p-4"
          onClick={() => setSelectedRequest(null)}
        >
          <div 
            className="bg-[var(--av-surface-elevated)] rounded-2xl w-full max-w-lg max-h-[80vh] overflow-y-auto"
            onClick={e => e.stopPropagation()}
          >
            <div className="p-6 border-b border-[var(--av-border-strong)]">
              <h2 className="text-xl font-bold text-[var(--av-text)]">Request Details</h2>
            </div>
            
            <div className="p-6 space-y-6">
              <div>
                <h3 className="font-semibold text-[var(--av-text)] mb-1">{selectedRequest.entity_name}</h3>
                <p className="text-sm text-[var(--av-text)]">{APPROVAL_TYPE_LABELS[selectedRequest.type]}</p>
              </div>

              <div className="grid grid-cols-2 gap-4">
                <div className="bg-[var(--av-surface-elevated)] rounded-xl p-4">
                  <p className="text-xs text-[var(--av-text)] mb-1">Requested By</p>
                  <p className="font-medium text-[var(--av-text)]">{selectedRequest.requester}</p>
                </div>
                <div className="bg-[var(--av-surface-elevated)] rounded-xl p-4">
                  <p className="text-xs text-[var(--av-text)] mb-1">Date</p>
                  <p className="font-medium text-[var(--av-text)]">{formatDate(selectedRequest.created_at)}</p>
                </div>
              </div>

              {selectedRequest.amount && (
                <div className="bg-[var(--av-text)]/5 rounded-xl p-4">
                  <p className="text-xs text-[var(--av-text)] mb-1">Amount</p>
                  <p className="text-2xl font-bold text-[var(--av-text)]">{formatCurrency(selectedRequest.amount)}</p>
                </div>
              )}

              <div>
                <label className="block text-sm font-medium text-[var(--av-text)] mb-2">
                  Comment (optional)
                </label>
                <textarea
                  value={actionComment}
                  onChange={e => setActionComment(e.target.value)}
                  rows={3}
                  className="w-full px-4 py-3 rounded-xl border border-[var(--av-border-strong)] focus:outline-none focus:ring-2 focus:ring-[var(--av-text)]"
                  placeholder="Add a note..."
                />
              </div>
            </div>

            <div className="p-6 border-t border-[var(--av-border-strong)] flex gap-3">
              <button
                onClick={() => setSelectedRequest(null)}
                className="flex-1 px-4 py-3 border border-[var(--av-border-strong)] rounded-xl font-medium text-[var(--av-text)] hover:bg-[var(--av-surface)]"
              >
                Cancel
              </button>
              <button
                onClick={() => handleReject(selectedRequest)}
                disabled={processing}
                className="flex-1 px-4 py-3 bg-[var(--av-danger)] text-white rounded-xl font-medium hover:bg-[var(--av-danger)] disabled:opacity-50"
              >
                Reject
              </button>
              <button
                onClick={() => handleApprove(selectedRequest)}
                disabled={processing}
                className="flex-1 px-4 py-3 bg-emerald-600 text-white rounded-xl font-medium hover:bg-emerald-700 disabled:opacity-50"
              >
                Approve
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  )
}
