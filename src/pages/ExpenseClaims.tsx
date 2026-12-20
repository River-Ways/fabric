import { formatCurrency, formatDate, formatDateTime, formatTime, formatNumber } from '../lib/format'
import { useState, useEffect } from 'react'
import {
  Receipt, Plus, DollarSign, Clock, CheckCircle, XCircle,
  FileText, RefreshCw, CreditCard, X
} from 'lucide-react'
import { useAuth } from '../lib/AuthContext'
import { supabase } from '../lib/supabase'
import { AvenizeActionFooter, AvenizeOverlay } from '../components/ui'
import AvenizeState from '../components/AvenizeState'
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
  const { staff } = useAuth()
  const isAdmin = staff?.role === 'owner' || staff?.role === 'admin' || staff?.role === 'manager'
  const [claims, setClaims] = useState<ExpenseClaim[]>([])
  const [categories, setCategories] = useState<ExpenseCategory[]>([])
  const [pendingApprovals, setPendingApprovals] = useState<ExpenseClaim[]>([])
  const [approvedForReimbursement, setApprovedForReimbursement] = useState<ExpenseClaim[]>([])
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState<string | null>(null)
  const [showModal, setShowModal] = useState(false)
  const [tab, setTab] = useState<'my' | 'approvals'>('my')
  const [filter, setFilter] = useState<string>('all')

  useEffect(() => {
    void loadData()
  }, [staff?.business_id, staff?.id, staff?.role])

  async function loadData() {
    if (!staff?.business_id || !staff?.id) {
      setClaims([])
      setPendingApprovals([])
      setApprovedForReimbursement([])
      setCategories([])
      setLoading(false)
      return
    }
    // Never leave a previous workspace's financial data visible while the
    // newly selected tenant is loading or if its query fails.
    setClaims([])
    setPendingApprovals([])
    setApprovedForReimbursement([])
    setCategories([])
    setLoading(true)
    setError(null)

    try {
      // Load categories
      const { data: cats, error: categoriesError } = await supabase
        .from('expense_categories')
        .select('*')
        .eq('business_id', staff.business_id)
        .eq('is_active', true)
        .order('name')
      if (categoriesError) throw categoriesError

      // Load user's claims
      const { data: userClaims, error: userClaimsError } = await supabase
        .from('expense_claims')
        .select('*, category:expense_categories(*)')
        .eq('staff_id', staff.id)
        .eq('business_id', staff.business_id)
        .order('created_at', { ascending: false })
        .limit(50)
      if (userClaimsError) throw userClaimsError

      const claimsWithCats: ExpenseClaim[] = (userClaims || []).map(c => ({
        ...c,
        category: cats?.find(cat => cat.id === c.category_id) || c.category,
      }))
      setClaims(claimsWithCats)

      // Load pending approvals (for admins)
      if (isAdmin) {
        const { data: pending, error: pendingError } = await supabase
          .from('expense_claims')
          .select('*, staff:staff(full_name, email, avatar_url), category:expense_categories(*)')
          .eq('business_id', staff.business_id)
          .eq('status', 'pending')
          .order('created_at', { ascending: false })
        if (pendingError) throw pendingError

        setPendingApprovals(pending || [])

        const { data: approved, error: approvedError } = await supabase
          .from('expense_claims')
          .select('*, staff:staff(full_name, email, avatar_url), category:expense_categories(*)')
          .eq('business_id', staff.business_id)
          .eq('status', 'approved')
          .order('approved_at', { ascending: false })
        if (approvedError) throw approvedError

        setApprovedForReimbursement(approved || [])
      } else {
        setPendingApprovals([])
        setApprovedForReimbursement([])
      }

      setCategories(cats || [])
    } catch (e) {
      console.error('Failed to load expenses:', e)
      setError('Expense data could not be loaded. Your existing claims have not been changed.')
    } finally {
      setLoading(false)
    }
  }

  async function handleApprove(claimId: string) {
    if (!staff?.id || !staff?.business_id || !isAdmin) return
    try {
      const { data, error } = await supabase.rpc('approve_expense_claim', {
        p_claim_id: claimId,
        p_approved_by: staff.id,
        p_comments: null,
      })
      if (error) throw error
      if (!data) { alert('This claim could not be approved. It may no longer be pending or may not belong to your business.'); return }
      loadData()
    } catch (e) {
      alert('Failed to approve: ' + (e instanceof Error ? e.message : String(e)))
    }
  }

  async function handleReject(claimId: string) {
    if (!staff?.id || !staff?.business_id || !isAdmin) return
    const reason = prompt('Rejection reason:')
    if (!reason?.trim()) return

    try {
      const { data, error } = await supabase.rpc('reject_expense_claim', {
        p_claim_id: claimId,
        p_rejected_by: staff.id,
        p_rejection_reason: reason.trim(),
      })
      if (error) throw error
      if (!data) { alert('This claim could not be rejected. It may no longer be pending or may not belong to your business.'); return }
      loadData()
    } catch (e) {
      alert('Failed to reject: ' + (e instanceof Error ? e.message : String(e)))
    }
  }

  async function handleMarkReimbursed(claimId: string) {
    if (!staff?.id || !staff?.business_id || !isAdmin) return
    try {
      const { data, error } = await supabase.rpc('mark_expense_claim_reimbursed', {
        p_claim_id: claimId,
        p_reimbursed_by: staff.id,
      })
      if (error) throw error
      if (!data) { alert('Only an approved claim in your business can be marked reimbursed.'); return }
      loadData()
    } catch (e) {
      alert('Failed to mark reimbursed: ' + (e instanceof Error ? e.message : String(e)))
    }
  }

  const statusConfig: Record<string, { bg: string; text: string; icon: any }> = {
    draft: { bg: 'bg-white', text: 'text-black', icon: FileText },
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
      {/* Header */}
      <div className="flex items-center justify-between mb-6">
        <div className="flex items-center gap-3">
          <div className="w-12 h-12 rounded-xl bg-[var(--av-success)] flex items-center justify-center">
            <Receipt size={24} className="text-white" />
          </div>
          <div>
            <h1 className="text-2xl font-bold text-black">Expense Claims</h1>
            <p className="text-sm text-black">Track and manage expenses</p>
          </div>
        </div>
        <button
          onClick={() => setShowModal(true)}
          className="flex items-center gap-2 px-4 py-2 rounded-lg bg-[var(--av-primary, #4285F4)] text-white text-sm"
        >
          <Plus size={16} />
          New Expense
        </button>
      </div>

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
              tab === 'my' ? 'bg-[var(--av-primary, #4285F4)] text-white' : 'bg-white border border-black/10'
            }`}
          >
            My Expenses ({claims.length})
          </button>
          <button
            onClick={() => setTab('approvals')}
            className={`px-4 py-2 rounded-lg text-sm font-medium ${
              tab === 'approvals' ? 'bg-[var(--av-primary, #4285F4)] text-white' : 'bg-white border border-black/10'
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
                    : 'bg-white border border-black/10'
                }`}
              >
                {f}
              </button>
            ))}
          </div>

          <div className="bg-white rounded-2xl border border-black/[0.06] overflow-hidden">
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
                    <div key={claim.id} className="p-4 hover:bg-black/10">
                      <div className="flex items-start gap-4">
                        <div className="w-12 h-12 rounded-xl bg-emerald-50 flex items-center justify-center shrink-0">
                          <Receipt size={20} className="text-emerald-500" />
                        </div>
                        <div className="flex-1">
                          <div className="flex items-center justify-between">
                            <div>
                              <div className="font-medium">{claim.description}</div>
                              <div className="text-sm text-black">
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
                            <div className="mt-2 flex items-center gap-2 text-xs text-black">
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
        <div className="bg-white rounded-2xl border border-black/[0.06] overflow-hidden">
          <div className="p-4 border-b border-black/[0.06]">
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
                            <div className="text-sm text-black">{claim.staff?.email}</div>
                          </div>
                        </div>
                        <div className="text-right">
                          <div className="text-xl font-bold text-emerald-600">
                            {claim.currency} {formatNumber(claim.amount)}
                          </div>
                          <div className="text-xs text-black">{claim.category?.name}</div>
                        </div>
                      </div>
                      <div className="mt-2 p-3 bg-black/[0.02] rounded-lg">
                        <div className="font-medium">{claim.description}</div>
                        <div className="text-sm text-black mt-1">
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
                      </div>
                    </div>
                  </div>
                </div>
              ))}
            </div>
          )}
          <div className="border-t border-black/[0.06] p-4">
            <h2 className="font-semibold">Ready for reimbursement ({approvedForReimbursement.length})</h2>
            {approvedForReimbursement.length === 0 ? (
              <p className="mt-2 text-sm text-black/60">Approved claims will appear here when they are ready to be paid.</p>
            ) : (
              <div className="mt-3 divide-y divide-black/[0.06]">
                {approvedForReimbursement.map(claim => (
                  <div key={claim.id} className="flex items-center justify-between gap-4 py-3">
                    <div className="min-w-0">
                      <div className="font-medium">{claim.description}</div>
                      <div className="text-sm text-black/60">
                        {claim.staff?.full_name || 'Staff'} · {claim.currency} {formatNumber(claim.amount)} · {formatDate(claim.expense_date)}
                      </div>
                    </div>
                    <button
                      type="button"
                      onClick={() => handleMarkReimbursed(claim.id)}
                      className="shrink-0 rounded-lg bg-[var(--av-primary-soft)] px-4 py-2 text-sm font-medium text-[var(--av-primary)]"
                    >
                      Mark paid
                    </button>
                  </div>
                ))}
              </div>
            )}
          </div>
        </div>
      )}

      {/* New Expense Modal */}
      {showModal && (
        <ExpenseModal
          categories={categories}
          onClose={() => setShowModal(false)}
          onSuccess={() => { setShowModal(false); loadData() }}
        />
      )}
    </div>
  )
}

function StatCard({ title, value, icon, color }: any) {
  return (
    <div className="bg-white rounded-xl border border-black/[0.06] p-4">
      <div className={`w-10 h-10 rounded-lg ${color} flex items-center justify-center text-white mb-3`}>
        {icon}
      </div>
      <div className="text-xl font-bold">{value}</div>
      <div className="text-sm text-black">{title}</div>
    </div>
  )
}

function ExpenseModal({
  categories, onClose, onSuccess
}: {
  categories: ExpenseCategory[]
  onClose: () => void
  onSuccess: () => void
}) {
  const { staff } = useAuth()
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
    if (!staff?.id) return

    setSubmitting(true)
    try {
      const { error } = await supabase.from('expense_claims').insert({
        staff_id: staff.id,
        business_id: staff.business_id,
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
              className="w-full px-4 py-3 rounded-xl border border-black/10"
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
                className="w-full pl-8 pr-4 py-3 rounded-xl border border-black/10"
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
              className="w-full px-4 py-3 rounded-xl border border-black/10"
              required
            />
          </div>

          <div>
            <label className="block text-sm font-medium mb-2">Description</label>
            <textarea
              value={form.description}
              onChange={e => setForm({ ...form, description: e.target.value })}
              className="w-full px-4 py-3 rounded-xl border border-black/10 resize-none"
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
