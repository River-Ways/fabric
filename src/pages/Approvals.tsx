import { formatDate as formatDateLocale, formatCurrency as formatCurrencyLocale } from '../lib/format'
import { AvenizePageHeader } from '../components/AvenizePageHeader'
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
  const { staff } = useAuth()
  const { showToast } = useToast()
  const [pending, setPending] = useState<ApprovalRequest[]>([])
  const [history, setHistory] = useState<ApprovalRequest[]>([])
  const [loading, setLoading] = useState(true)
  const [loadError, setLoadError] = useState<string | null>(null)
  const [selectedRequest, setSelectedRequest] = useState<ApprovalRequest | null>(null)
  const [actionComment, setActionComment] = useState('')
  const [processing, setProcessing] = useState(false)
  const [actionableApprovalIds, setActionableApprovalIds] = useState<Set<string>>(new Set())
  const [actionabilityError, setActionabilityError] = useState<string | null>(null)
  const [filterStatus, setFilterStatus] = useState<'pending' | 'all'>('pending')
  const [filterType, setFilterType] = useState<string>('all')

  useEffect(() => {
    loadApprovals()
  }, [staff?.business_id, staff?.role])

  const loadApprovals = async () => {
    if (!staff?.business_id || !staff?.role) {
      setPending([])
      setHistory([])
      setActionableApprovalIds(new Set())
      setActionabilityError(null)
      setLoadError('Select an active business workspace to view approval requests.')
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

      const { data: actionableData, error: actionableError } = await supabase.rpc('current_actionable_approval_ids')
      if (actionableError) {
        console.error('Could not confirm approval authority:', actionableError)
        setActionableApprovalIds(new Set())
        setActionabilityError('Your approval authority could not be confirmed. Decisions are disabled until the queue is refreshed.')
      } else {
        setActionableApprovalIds(new Set((actionableData || []) as string[]))
        setActionabilityError(null)
      }

      setPending(pendingData || [])
      setHistory(historyData || [])
    } catch (error) {
      console.error('Failed to load approvals:', error)
      setActionableApprovalIds(new Set())
      setActionabilityError(null)
      setLoadError('Approval requests and history could not be loaded. Your existing records have not been changed.')
      showToast('Approvals could not be loaded. Retry to refresh the queue.', 'error')
    } finally {
      setLoading(false)
    }
  }

  const submitDecision = async (request: ApprovalRequest, decision: 'approve' | 'reject') => {
    if (!canDecideInQueue(request.type)) {
      showToast('This approval type must be completed in its dedicated Finance workflow.', 'error')
      return
    }
    if (processing) return
    setProcessing(true)
    try {
      const { data, error } = await supabase.rpc('decide_approval_request', {
        p_approval_id: request.id,
        p_decision: decision,
        p_comment: actionComment.trim() || null,
      })
      if (error) throw error

      const result = Array.isArray(data) ? data[0] : data
      if (decision === 'approve') {
        const finalised = result?.decision_status === 'approved'
        showToast(
          finalised
            ? 'Approval completed. The request is fully approved.'
            : `Approval recorded. Advanced to level ${result?.current_level ?? request.current_level + 1} of ${result?.total_levels ?? 'the configured workflow'}.`,
          'success'
        )

        // Protocol tracking is supplementary; it must never undo or obscure the
        // already-committed approval decision.
        void supabase.rpc('start_approval_protocol', {
          p_business_id: request.business_id,
          p_approval_id: request.id,
          p_initiator_id: staff?.id,
        }).then(({ error: protocolError }) => {
          if (protocolError) console.warn('[approval protocol]', protocolError.message)
        })
      } else {
        showToast('Request rejected and the decision was recorded.', 'success')
      }

      await loadApprovals()
      setSelectedRequest(null)
      setActionComment('')
    } catch (error) {
      console.error(`Failed to ${decision} approval:`, error)
      const message = error instanceof Error ? error.message : String(error)
      showToast(message.includes('Approval blocked') ? message : 'The decision was not saved. Refresh the queue and try again.', 'error')
    } finally {
      setProcessing(false)
    }
  }

  const handleApprove = (request: ApprovalRequest) => submitDecision(request, 'approve')

  const handleReject = async (request: ApprovalRequest) => {
    const reason = actionComment.trim()
    if (reason.length < 8 || reason.length > 1000) {
      showToast('Add a rejection reason between 8 and 1,000 characters before rejecting.', 'error')
      return
    }
    await submitDecision(request, 'reject')
  }

  const canDecideInQueue = (type: string) => ['expense', 'leave', 'purchase_order', 'timesheet', 'general'].includes(type)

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
    if (filterStatus === 'pending') return false
    if (filterType !== 'all' && r.type !== filterType) return false
    return true
  })

  if (loading) {
    return (
      <div className="flex items-center justify-center h-64">
        <div className="w-8 h-8 border-2 border-[#111111] border-t-transparent rounded-full animate-spin" />
      </div>
    )
  }

  return (
    <div className="pb-20">
      <AvenizePageHeader title="Approvals" description={pending.length + " pending request" + (pending.length !== 1 ? "s" : "")}>
        <select value={filterStatus} onChange={e => setFilterStatus(e.target.value as 'pending' | 'all')} className="px-4 py-2 rounded-xl border border-[var(--av-border-strong)] text-sm" aria-label="Filter approval status">
          <option value="pending">Pending only</option><option value="all">Pending and history</option>
        </select>
        <select value={filterType} onChange={e => setFilterType(e.target.value)} className="px-4 py-2 rounded-xl border border-[var(--av-border-strong)] text-sm" aria-label="Filter approval type">
          <option value="all">All Types</option><option value="expense">Expenses</option><option value="leave">Leave</option><option value="purchase_order">Purchase Orders</option>
        </select>
      </AvenizePageHeader>

      {loadError && (
        <div role="alert" className="mx-6 mb-4 rounded-xl border border-[var(--av-danger)]/30 bg-[var(--av-danger-soft)] p-4 text-sm text-[var(--av-text)]">
          <p>{loadError}</p>
          {staff?.business_id && <button type="button" onClick={() => void loadApprovals()} className="mt-2 font-semibold text-[var(--av-primary)]">Retry loading approvals</button>}
        </div>
      )}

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
              const canAct = actionableApprovalIds.has(request.id) && canDecideInQueue(request.type)
              return (
                <div
                  key={request.id}
                  className="bg-[var(--av-surface-elevated)] rounded-xl hover:shadow-md transition-shadow"
                >
                  <div className="flex items-start gap-4">
                    <div className="w-12 h-12 rounded-xl bg-amber-100 flex items-center justify-center flex-shrink-0">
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
                          Level {request.current_level} of {request.total_steps || '—'}
                        </span>
                      </div>
                      
                      <div className="flex items-center gap-4 mt-3">
                        {request.amount != null && (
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
                        {canAct && <>
                          <button
                            onClick={() => handleApprove(request)}
                            disabled={processing}
                            className="flex-1 flex items-center justify-center gap-2 px-4 py-2.5 bg-emerald-600 text-white rounded-xl font-medium text-sm hover:bg-emerald-700 disabled:opacity-50"
                          >
                            <Check size={18} />
                            Approve
                          </button>
                          <button
                            onClick={() => { setActionComment(''); setSelectedRequest(request) }}
                            disabled={processing}
                            className="flex-1 flex items-center justify-center gap-2 px-4 py-2.5 border border-[var(--av-border-strong)] text-[var(--av-text)] rounded-xl font-medium text-sm hover:bg-[var(--av-surface)] disabled:opacity-50"
                          >
                            Reject
                          </button>
                        </>}
                        <button
                          onClick={() => { setActionComment(''); setSelectedRequest(request) }}
                          className="px-4 py-2.5 border border-[var(--av-border-strong)] text-[var(--av-text)] rounded-xl text-sm hover:bg-[var(--av-surface)]"
                        >
                          View Details
                        </button>
                      </div>
                      {!canAct && (
                        <p role="status" className="mt-3 text-xs text-[var(--av-text-secondary)]">
                          {request.requester_id === staff?.id
                            ? 'You submitted this request. Another authorized approver must decide it.'
                            : actionabilityError || 'You can review this request, but your current approval authority does not permit a decision.'}
                        </p>
                      )}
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
                      {request.amount != null ? formatCurrency(request.amount) : '—'}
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

              {selectedRequest.amount != null && (
                <div className="bg-[#111111]/5 rounded-xl p-4">
                  <p className="text-xs text-[#111111] mb-1">Amount</p>
                  <p className="text-2xl font-bold text-[#111111]">{formatCurrency(selectedRequest.amount)}</p>
                </div>
              )}

              {actionableApprovalIds.has(selectedRequest.id) ? <div>
                <label className="block text-sm font-medium text-[var(--av-text)] mb-2">
                  Decision note
                </label>
                <textarea
                  value={actionComment}
                  onChange={e => setActionComment(e.target.value)}
                  disabled={processing}
                  rows={3}
                  maxLength={1000}
                  className="w-full px-4 py-3 rounded-xl border border-[var(--av-border-strong)] focus:outline-none focus:ring-2 focus:ring-[#111111]"
                  placeholder="Add context for this decision..."
                />
                <p className="mt-1 text-xs text-[var(--av-text-secondary)]">A rejection requires a reason of at least 8 characters. Approval notes are optional.</p>
              </div> : <p role="status" className="text-sm text-[var(--av-text-secondary)]">{selectedRequest.requester_id === staff?.id ? 'You submitted this request. Another authorized approver must decide it.' : actionabilityError || 'You can review this request, but your current approval authority does not permit a decision.'}</p>}
            </div>

            {!canDecideInQueue(selectedRequest.type) && (
              <p role="status" className="px-6 pt-4 text-sm text-[var(--av-text-secondary)]">
                This request is handled in its dedicated Finance workflow. No decision can be recorded from this queue.
              </p>
            )}
            <div className="p-6 border-t border-[var(--av-border-strong)] flex gap-3">
              <button
                onClick={() => setSelectedRequest(null)}
                disabled={processing}
                className="flex-1 px-4 py-3 border border-[var(--av-border-strong)] rounded-xl font-medium text-[var(--av-text)] hover:bg-[var(--av-surface)]"
              >
                Cancel
              </button>
              {actionableApprovalIds.has(selectedRequest.id) && canDecideInQueue(selectedRequest.type) && <>
                <button
                  onClick={() => handleReject(selectedRequest)}
                  disabled={processing || actionComment.trim().length < 8}
                  className="flex-1 px-4 py-3 bg-[var(--av-danger)] text-white rounded-xl font-medium hover:bg-[var(--av-danger)]"
                >
                  Reject
                </button>
                <button
                  onClick={() => handleApprove(selectedRequest)}
                  disabled={processing}
                  className="flex-1 px-4 py-3 bg-emerald-600 text-white rounded-xl font-medium hover:bg-emerald-700"
                >
                  Approve
                </button>
              </>}
            </div>
          </div>
        </div>
      )}
    </div>
  )
}
