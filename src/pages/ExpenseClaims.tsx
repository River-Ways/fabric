import { formatCurrency, formatDate, formatDateTime, formatTime, formatNumber } from '../lib/format'
import { useState, useEffect, useRef } from 'react'
import {
  Receipt, Plus, DollarSign, Clock, CheckCircle, XCircle,
  FileText, RefreshCw, CreditCard, X
} from 'lucide-react'
import { useActiveWorkspaceStaff } from '../lib/useActiveWorkspaceStaff'
import { supabase } from '../lib/supabase'
import { AvenizeActionFooter, AvenizeOverlay } from '../components/ui'
import AvenizeState from '../components/AvenizeState'
import { AvenizePageHeader } from '../components/AvenizePageHeader'
import { Avatar } from '../components/ImageComponents'

interface ExpenseCategory {
  id: string
  name: string
  code: string
  requires_receipt: boolean
  requires_approval: boolean
  approval_threshold: number
}

interface ExpenseClaim {
  id: string
  amount: number
  currency: string
  category: ExpenseCategory
  description: string
  receipt_urls: string[]
  status: string
  expense_date: string
  created_at: string
  staff?: any
}

export default function ExpenseClaimsPage() {
  const { businessId, activeStaffId, activeRole, loading: workspaceStaffLoading, error: workspaceStaffError } = useActiveWorkspaceStaff()
  const isAdmin = activeRole === 'owner' || activeRole === 'admin'
  const requestIdRef = useRef(0)
  const [claims, setClaims] = useState<ExpenseClaim[]>([])
  const [categories, setCategories] = useState<ExpenseCategory[]>([])
  const [pendingApprovals, setPendingApprovals] = useState<ExpenseClaim[]>([])
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState<string | null>(null)
  const [showModal, setShowModal] = useState(false)
  const [tab, setTab] = useState<'my' | 'approvals'>('my')
  const [filter, setFilter] = useState<string>('all')

  useEffect(() => {
    setClaims([])
    setCategories([])
    setPendingApprovals([])
    void loadData()
    return () => { requestIdRef.current += 1 }
  }, [businessId, activeStaffId, isAdmin])

  async function loadData() {
    const requestId = ++requestIdRef.current
    const targetBusinessId = businessId
    const targetStaffId = activeStaffId
    if (!targetBusinessId || !targetStaffId) {
      setError('Choose a business workspace and sign in again to view expense claims.')
      setLoading(false)
      return
    }
    setLoading(true)
    setError(null)

    try {
      // Load categories
      const { data: cats, error: categoriesError } = await supabase
        .from('expense_categories')
        .select('*')
        .eq('business_id', targetBusinessId)
        .eq('is_active', true)
        .order('name')
      if (categoriesError) throw categoriesError

      // Load user's claims
      const { data: userClaims, error: claimsError } = await supabase
        .from('expense_claims')
        .select('*, category:expense_categories(*)')
        .eq('business_id', targetBusinessId)
        .eq('staff_id', targetStaffId)
        .order('created_at', { ascending: false })
        .limit(50)
      if (claimsError) throw claimsError

      if (requestId !== requestIdRef.current) return
      const claimsWithCats: ExpenseClaim[] = (userClaims || []).map(c => ({
        ...c,
        category: cats?.find(cat => cat.id === c.category_id) || c.category,
      }))
      setClaims(claimsWithCats)

      // Load pending approvals (for admins)
      if (isAdmin) {
        const { data: pending, error: approvalsError } = await supabase
          .from('expense_claims')
          .select('*, staff:staff(full_name, email, avatar_url), category:expense_categories(*)')
          .eq('business_id', targetBusinessId)
          .eq('status', 'pending')
          .order('created_at', { ascending: false })
        if (approvalsError) throw approvalsError

        if (requestId !== requestIdRef.current) return
        setPendingApprovals(pending || [])
      }

      if (requestId === requestIdRef.current) setCategories(cats || [])
    } catch (e) {
      if (requestId !== requestIdRef.current) return
      console.error('Failed to load expenses:', e)
      setError('Expense data could not be loaded. Your existing claims have not been changed.')
    } finally {
      if (requestId === requestIdRef.current) setLoading(false)
    }
  }

  async function handleApprove(claimId: string) {
    if (!businessId || !activeStaffId || !isAdmin) return
    try {
      const { error } = await supabase.from('expense_claims').update({
        status: 'approved',
      }).eq('id', claimId).eq('business_id', businessId).eq('status', 'pending')
      if (error) throw error
      loadData()
    } catch (e) {
      alert('Failed to approve: ' + (e instanceof Error ? e.message : String(e)))
    }
  }

  async function handleReject(claimId: string) {
    if (!businessId || !isAdmin) return
    const reason = prompt('Rejection reason:')
    if (!reason?.trim()) return

    try {
      const { error } = await supabase.from('expense_claims').update({
        status: 'rejected',
        rejection_reason: reason.trim(),
      }).eq('id', claimId).eq('business_id', businessId).eq('status', 'pending')
      if (error) throw error
      loadData()
    } catch (e) {
      alert('Failed to reject: ' + (e instanceof Error ? e.message : String(e)))
    }
  }

  async function handleMarkReimbursed(claimId: string) {
    if (!businessId || !activeStaffId || !isAdmin) return
    try {
      const { error } = await supabase.from('expense_claims').update({
        status: 'reimbursed',
        reimbursed_at: new Date().toISOString(),
        reimbursed_by: activeStaffId,
      }).eq('id', claimId).eq('business_id', businessId).eq('status', 'approved')
      if (error) throw error
      loadData()
    } catch (e) {
      alert('Failed to mark reimbursed: ' + (e instanceof Error ? e.message : String(e)))
    }
  }

  const statusConfig: Record<string, { bg: string; text: string; icon: any }> = {
    draft: { bg: 'bg-[var(--av-surface-elevated)]', text: 'text-[var(--av-text)]', icon: FileText },
    pending: { bg: 'bg-amber-100', text: 'text-[var(--av-warning)]', icon: Clock },
    approved: { bg: 'bg-green-100', text: 'text-[var(--av-success)]', icon: CheckCircle },
    rejected: { bg: 'bg-red-100', text: 'text-[var(--av-danger)]', icon: XCircle },
    reimbursed: { bg: 'bg-[var(--av-primary-soft)]', text: 'text-[var(--av-primary)]', icon: CreditCard },
  }

  const filteredClaims = filter === 'all' 
    ? claims 
    : claims.filter(c => c.status === filter)

  return (
    <div className="max-w-6xl mx-auto pb-20">
      <AvenizePageHeader
        title={<span className="inline-flex items-center gap-3"><Receipt size={24} aria-hidden="true" />Expense Claims</span>}
        description="Track and manage expenses"
      >
        <button
          onClick={() => setShowModal(true)} disabled={workspaceStaffLoading || !activeStaffId}
          className="min-h-11 flex items-center gap-2 px-4 py-2 rounded-lg bg-[var(--av-primary)] text-[var(--av-on-primary)] text-sm disabled:opacity-50 disabled:cursor-not-allowed"
        >
          <Plus size={16} />
          New Expense
        </button>
      </AvenizePageHeader>
      {!workspaceStaffLoading && (workspaceStaffError || !activeStaffId) && <p role="status" className="mb-4 rounded-xl border border-[var(--av-border)] px-4 py-3 text-sm text-[var(--av-text-secondary)]">{workspaceStaffError ?? 'Your employee profile is not linked to this workspace. You can view existing claims only after a workspace admin links your employee record.'}</p>}

      {/* Stats */}
      <div className="grid grid-cols-2 md:grid-cols-4 gap-4 mb-6">
        <StatCard 
          title="Total Claimed" 
          value={formatCurrency(claims.reduce((sum, c) => sum + c.amount, 0))}
          icon={<DollarSign size={18} />} 
          color="bg-emerald-500" 
        />
        <StatCard 
          title="Pending" 
          value={formatCurrency(claims.filter(c => c.status === 'pending').reduce((sum, c) => sum + c.amount, 0))}
          icon={<Clock size={18} />} 
          color="bg-[var(--av-warning-soft)]" 
        />
        <StatCard 
          title="Approved" 
          value={formatCurrency(claims.filter(c => ['approved', 'reimbursed'].includes(c.status)).reduce((sum, c) => sum + c.amount, 0))}
          icon={<CheckCircle size={18} />} 
          color="bg-[var(--av-success-soft)]" 
        />
        <StatCard 
          title="Rejected" 
          value={claims.filter(c => c.status === 'rejected').length.toString()}
          icon={<XCircle size={18} />} 
          color="bg-[var(--av-danger-soft)]" 
        />
      </div>

      {/* Tabs */}
      {isAdmin && (
        <div className="flex gap-2 mb-6">
          <button
            onClick={() => setTab('my')}
            className={`px-4 py-2 rounded-lg text-sm font-medium ${
              tab === 'my' ? 'bg-[var(--av-primary, #4285F4)] text-white' : 'bg-[var(--av-surface-elevated)] border border-[var(--av-border)]'
            }`}
          >
            My Expenses ({claims.length})
          </button>
          <button
            onClick={() => setTab('approvals')}
            className={`px-4 py-2 rounded-lg text-sm font-medium ${
              tab === 'approvals' ? 'bg-[var(--av-primary, #4285F4)] text-white' : 'bg-[var(--av-surface-elevated)] border border-[var(--av-border)]'
            }`}
          >
            Approvals ({pendingApprovals.length})
          </button>
        </div>
      )}

      {/* My Expenses Tab */}
      {tab === 'my' && (
        <>
          {/* Filters */}
          <div className="flex gap-2 mb-4">
            {['all', 'draft', 'pending', 'approved', 'rejected', 'reimbursed'].map(f => (
              <button
                key={f}
                onClick={() => setFilter(f)}
                className={`px-3 py-1.5 rounded-lg text-xs font-medium capitalize ${
                  filter === f 
                    ? 'bg-[var(--av-primary, #4285F4)] text-white' 
                    : 'bg-[var(--av-surface-elevated)] border border-[var(--av-border)]'
                }`}
              >
                {f}
              </button>
            ))}
          </div>

          <div className="bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] overflow-hidden">
            {error ? (
              <AvenizeState kind="error" title="Expenses are unavailable" description={error}>
                <button type="button" onClick={() => void loadData()} className="avenize-state__action">Try again</button>
              </AvenizeState>
            ) : loading ? (
              <AvenizeState kind="loading" title="Preparing your expenses" description="Loading your claims and approvals." />
            ) : filteredClaims.length === 0 ? (
              <AvenizeState
                kind={filter === 'all' ? 'first-use' : 'no-results'}
                title={filter === 'all' ? 'No expenses yet' : 'No matching expenses'}
                description={filter === 'all' ? 'Submit your first expense claim to start tracking business spending.' : 'Try another status filter.'}
              >
                {filter === 'all' && <button type="button" onClick={() => setShowModal(true)} className="avenize-state__action">New expense</button>}
              </AvenizeState>
            ) : (
              <div className="divide-y divide-black/[0.06]">
                {filteredClaims.map(claim => {
                  const status = statusConfig[claim.status] || statusConfig.draft
                  const StatusIcon = status.icon

                  return (
                    <div key={claim.id} className="p-4 hover:bg-[var(--av-surface-2)]">
                      <div className="flex items-start gap-4">
                        <div className="w-12 h-12 rounded-xl bg-emerald-50 flex items-center justify-center shrink-0">
                          <Receipt size={20} className="text-emerald-500" />
                        </div>
                        <div className="flex-1">
                          <div className="flex items-center justify-between">
                            <div>
                              <div className="font-medium">{claim.description}</div>
                              <div className="text-sm text-[var(--av-text)]">
                                {claim.category?.name} • {formatDate(claim.expense_date)}
                              </div>
                            </div>
                            <div className="text-right">
                              <div className="text-xl font-bold">
                                {claim.currency} {formatNumber(claim.amount)}
                              </div>
                              <span className={`inline-flex items-center gap-1 px-2 py-0.5 rounded-full text-xs font-medium ${status.bg} ${status.text}`}>
                                <StatusIcon size={10} />
                                {claim.status}
                              </span>
                            </div>
                          </div>
                          {claim.receipt_urls && claim.receipt_urls.length > 0 && (
                            <div className="mt-2 flex items-center gap-2 text-xs text-[var(--av-text)]">
                              <Paperclip size={12} />
                              {claim.receipt_urls.length} attachment{claim.receipt_urls.length > 1 ? 's' : ''}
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
        </>
      )}

      {/* Approvals Tab */}
      {tab === 'approvals' && isAdmin && (
        <div className="bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] overflow-hidden">
          <div className="p-4 border-b border-[var(--av-border)]">
            <h2 className="font-semibold">Pending Approvals</h2>
          </div>

          {pendingApprovals.length === 0 ? (
            <AvenizeState kind="empty" title="All caught up" description="There are no pending expense claims waiting for approval." />
          ) : (
            <div className="divide-y divide-black/[0.06]">
              {pendingApprovals.map(claim => (
                <div key={claim.id} className="p-4">
                  <div className="flex items-start gap-4">
                    <div className="w-10 h-10 rounded-full bg-[var(--av-primary)] flex items-center justify-center text-white text-sm font-medium shrink-0">
                      {claim.staff?.full_name?.charAt(0) || 'U'}
                    </div>
                    <div className="flex-1">
                      <div className="flex items-center justify-between">
                        <div className="flex items-center gap-3">
                          <Avatar name={claim.staff?.full_name || 'Staff'} src={claim.staff?.avatar_url} size={36} />
                          <div>
                            <div className="font-medium">{claim.staff?.full_name}</div>
                            <div className="text-sm text-[var(--av-text)]">{claim.staff?.email}</div>
                          </div>
                        </div>
                        <div className="text-right">
                          <div className="text-xl font-bold text-emerald-600">
                            {claim.currency} {formatNumber(claim.amount)}
                          </div>
                          <div className="text-xs text-[var(--av-text)]">{claim.category?.name}</div>
                        </div>
                      </div>
                      <div className="mt-2 p-3 bg-[var(--av-surface-2)] rounded-lg">
                        <div className="font-medium">{claim.description}</div>
                        <div className="text-sm text-[var(--av-text)] mt-1">
                          {formatDate(claim.expense_date)}
                        </div>
                      </div>
                      <div className="mt-3 flex gap-2">
                        <button
                          onClick={() => handleApprove(claim.id)}
                          className="flex-1 py-2 rounded-lg bg-[var(--av-success-soft)] text-white text-sm font-medium"
                        >
                          Approve
                        </button>
                        <button
                          onClick={() => handleReject(claim.id)}
                          className="flex-1 py-2 rounded-lg bg-[var(--av-danger-soft)] text-[var(--av-danger)] text-sm font-medium"
                        >
                          Reject
                        </button>
                        <button
                          onClick={() => handleMarkReimbursed(claim.id)}
                          className="px-4 py-2 rounded-lg bg-[var(--av-primary-soft)] text-[var(--av-primary)] text-sm font-medium"
                        >
                          Mark Paid
                        </button>
                      </div>
                    </div>
                  </div>
                </div>
              ))}
            </div>
          )}
        </div>
      )}

      {/* New Expense Modal */}
      {showModal && (
        <ExpenseModal
          categories={categories}
          businessId={businessId ?? ''}
          activeStaffId={activeStaffId ?? ''}
          onClose={() => setShowModal(false)}
          onSuccess={() => { setShowModal(false); loadData() }}
        />
      )}
    </div>
  )
}

function StatCard({ title, value, icon, color }: any) {
  return (
    <div className="bg-[var(--av-surface-elevated)] rounded-xl border border-[var(--av-border)] p-4">
      <div className={`w-10 h-10 rounded-lg ${color} flex items-center justify-center text-white mb-3`}>
        {icon}
      </div>
      <div className="text-xl font-bold">{value}</div>
      <div className="text-sm text-[var(--av-text)]">{title}</div>
    </div>
  )
}

function ExpenseModal({
  categories, businessId, activeStaffId, onClose, onSuccess
}: {
  categories: ExpenseCategory[]
  businessId: string
  activeStaffId: string
  onClose: () => void
  onSuccess: () => void
}) {
  const [form, setForm] = useState({
    category_id: categories[0]?.id || '',
    amount: '',
    description: '',
    expense_date: new Date().toISOString().split('T')[0],
    currency: 'NGN',
  })
  const [submitting, setSubmitting] = useState(false)

  async function handleSubmit(e: React.FormEvent) {
    e.preventDefault()
    if (!businessId || !activeStaffId) return

    setSubmitting(true)
    try {
      const { error } = await supabase.from('expense_claims').insert({
        staff_id: activeStaffId,
        business_id: businessId,
        category_id: form.category_id,
        amount: parseFloat(form.amount),
        currency: form.currency,
        description: form.description,
        expense_date: form.expense_date,
        status: 'pending',
        receipt_urls: [],
      })
      if (error) { alert('Failed to save: ' + error.message); return }
      onSuccess()
    } catch (e) {
      console.error('Failed to submit:', e)
      alert('That claim could not be submitted — please try again.')
    } finally {
      setSubmitting(false)
    }
  }

  return (
      <AvenizeOverlay open onOpenChange={(open) => { if (!open) onClose() }} kind="modal" side="center" ariaLabel="New Expense Claim">
        <div className="av-modal-panel flex w-full flex-col">
          <div className="flex items-start justify-between gap-4 border-b border-[var(--av-border)] px-6 py-4">
            <h2 className="text-lg font-semibold text-[var(--av-text)]">New Expense Claim</h2>
            <button
              type="button"
              onClick={onClose}
              aria-label="Close"
              className="inline-flex min-h-[44px] min-w-[44px] shrink-0 items-center justify-center rounded-[var(--av-radius-sm)] text-[var(--av-text-secondary)] transition-colors hover:bg-[var(--av-surface-2)] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)]"
            >
              <X size={18} />
            </button>
          </div>
        <form id="expense-claim-form" onSubmit={handleSubmit} className="min-h-0 flex-1 space-y-4 overflow-y-auto px-6 py-5">
          <div>
            <label className="block text-sm font-medium mb-2">Category</label>
            <select
              value={form.category_id}
              onChange={e => setForm({ ...form, category_id: e.target.value })}
              className="w-full px-4 py-3 rounded-xl border border-[var(--av-border)]"
              required
            >
              {categories.map(cat => (
                <option key={cat.id} value={cat.id}>{cat.name}</option>
              ))}
            </select>
          </div>

          <div>
            <label className="block text-sm font-medium mb-2">Amount</label>
            <div className="relative">
              
              <input
                type="number"
                value={form.amount}
                onChange={e => setForm({ ...form, amount: e.target.value })}
                className="w-full pl-8 pr-4 py-3 rounded-xl border border-[var(--av-border)]"
                placeholder="0.00"
                required
              />
            </div>
          </div>

          <div>
            <label className="block text-sm font-medium mb-2">Date</label>
            <input
              type="date"
              value={form.expense_date}
              onChange={e => setForm({ ...form, expense_date: e.target.value })}
              className="w-full px-4 py-3 rounded-xl border border-[var(--av-border)]"
              required
            />
          </div>

          <div>
            <label className="block text-sm font-medium mb-2">Description</label>
            <textarea
              value={form.description}
              onChange={e => setForm({ ...form, description: e.target.value })}
              className="w-full px-4 py-3 rounded-xl border border-[var(--av-border)] resize-none"
              rows={3}
              placeholder="What was this expense for?"
              required
            />
          </div>

          <div className="p-4 bg-[var(--av-primary-soft)] rounded-lg">
            <p className="text-sm text-[var(--av-primary)]">
              <strong>Note:</strong> Upload receipts after submitting. Supported formats: JPG, PNG, PDF.
            </p>
          </div>

        </form>
        <div className="px-6 pb-5">
          <AvenizeActionFooter
            secondary={{ label: 'Cancel', onClick: onClose, disabled: submitting }}
            primary={{ label: 'Submit', type: 'submit', form: 'expense-claim-form', loading: submitting }}
          />
        </div>
        </div>
      </AvenizeOverlay>
  )
}

function Paperclip({ size = 16 }: { size?: number }) {
  return (
    <svg width={size} height={size} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round">
      <path d="m21.44 11.05-9.19 9.19a6 6 0 0 1-8.49-8.49l8.57-8.57A4 4 0 1 1 18 8.84l-8.59 8.57a2 2 0 0 1-2.83-2.83l8.49-8.48" />
    </svg>
  )
}
