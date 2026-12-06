import { formatCurrency, formatDate, formatDateTime, formatTime, formatNumber } from '../lib/format'
import { useState, useEffect, useRef } from 'react'
import {
  Receipt, Plus, DollarSign, Clock, CheckCircle, XCircle,
  FileText, RefreshCw, CreditCard, X
} from 'lucide-react'
import { useAuth } from '../lib/AuthContext'
import { supabase } from '../lib/supabase'
import { AvenizeActionFooter, AvenizeOverlay } from '../components/ui'
import AvenizeState from '../components/AvenizeState'
import { Avatar } from '../components/ImageComponents'
import { canApprove } from '../lib/permissions'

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
  const canApproveExpenses = !!staff?.role && canApprove(staff.role, 'expenses')
  const loadRequestRef = useRef(0)
  const [claims, setClaims] = useState<ExpenseClaim[]>([])
  const [categories, setCategories] = useState<ExpenseCategory[]>([])
  const [pendingApprovals, setPendingApprovals] = useState<ExpenseClaim[]>([])
  const [approvedClaims, setApprovedClaims] = useState<ExpenseClaim[]>([])
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState<string | null>(null)
  const [showModal, setShowModal] = useState(false)
  const [tab, setTab] = useState<'my' | 'approvals'>('my')
  const [filter, setFilter] = useState<string>('all')

  useEffect(() => {
    setClaims([])
    setPendingApprovals([])
    setApprovedClaims([])
    setCategories([])
    void loadData()
    return () => { loadRequestRef.current += 1 }
  }, [staff?.business_id, staff?.id, staff?.role])

  async function loadData() {
    const businessId = staff?.business_id
    const staffId = staff?.id
    const requestId = ++loadRequestRef.current
    if (!businessId || !staffId) {
      setClaims([])
      setPendingApprovals([])
      setApprovedClaims([])
      setCategories([])
      setLoading(false)
      return
    }

    setLoading(true)
    setError(null)
    try {
      const [categoryResult, claimsResult, pendingResult, approvedResult] = await Promise.all([
        supabase
          .from('expense_categories')
          .select('*')
          .eq('business_id', businessId)
          .eq('is_active', true)
          .order('name'),
        supabase
          .from('expense_claims')
          .select('*, category:expense_categories(*)')
          .eq('business_id', businessId)
          .eq('staff_id', staffId)
          .order('created_at', { ascending: false })
          .limit(50),
        canApproveExpenses
          ? supabase
              .from('expense_claims')
              .select('*, staff:staff(full_name, email, avatar_url), category:expense_categories(*)')
              .eq('business_id', businessId)
              .eq('status', 'pending')
              .order('created_at', { ascending: false })
          : Promise.resolve({ data: [], error: null }),
        canApproveExpenses
          ? supabase
              .from('expense_claims')
              .select('*, staff:staff(full_name, email, avatar_url), category:expense_categories(*)')
              .eq('business_id', businessId)
              .eq('status', 'approved')
              .order('created_at', { ascending: false })
          : Promise.resolve({ data: [], error: null }),
      ])

      if (categoryResult.error) throw categoryResult.error
      if (claimsResult.error) throw claimsResult.error
      if (pendingResult.error) throw pendingResult.error
      if (approvedResult.error) throw approvedResult.error
      if (requestId !== loadRequestRef.current) return

      const cats = categoryResult.data || []
      const claimsWithCats: ExpenseClaim[] = (claimsResult.data || []).map(c => ({
        ...c,
        category: cats.find(cat => cat.id === c.category_id) || c.category,
      }))
      setCategories(cats)
      setClaims(claimsWithCats)
      setPendingApprovals(pendingResult.data || [])
      setApprovedClaims(approvedResult.data || [])
    } catch (e) {
      console.error('Failed to load expenses:', e)
      if (requestId === loadRequestRef.current) {
        setError('Expense data could not be loaded. Your existing claims have not been changed. Please retry.')
      }
    } finally {
      if (requestId === loadRequestRef.current) setLoading(false)
    }
  }

  async function transitionClaim(claimId: string, fromStatus: string, updates: Record<string, unknown>, action: string) {
    if (!staff?.business_id || !canApproveExpenses) {
      alert('You do not have permission to manage expense approvals.')
      return
    }

    try {
      const { data, error } = await supabase
        .from('expense_claims')
        .update(updates)
        .eq('id', claimId)
        .eq('business_id', staff.business_id)
        .eq('status', fromStatus)
        .select('id')
        .maybeSingle()
      if (error) throw error
      if (!data) {
        alert('This claim has already changed or is no longer available in this workspace. Refresh the list and try again.')
      }
      await loadData()
    } catch (e) {
      console.error(`Failed to ${action} expense claim:`, e)
      alert(`Failed to ${action}: ${e instanceof Error ? e.message : 'Please try again.'}`)
    }
  }

  async function handleApprove(claimId: string) {
    await transitionClaim(claimId, 'pending', { status: 'approved' }, 'approve')
  }

  async function handleReject(claimId: string) {
    await transitionClaim(claimId, 'pending', { status: 'rejected' }, 'reject')
  }

  async function handleMarkReimbursed(claimId: string) {
    await transitionClaim(claimId, 'approved', {
      status: 'reimbursed',
      reimbursed_at: new Date().toISOString(),
      reimbursed_by: staff?.id,
    }, 'mark reimbursed')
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

      {error && (
        <div className="mb-5 rounded-xl border border-[var(--av-danger)]/30 bg-white p-4" role="alert">
          <p className="font-medium">Expense data is unavailable</p>
          <p className="mt-1 text-sm text-black">{error}</p>
          <button type="button" onClick={() => void loadData()} className="mt-2 text-sm font-medium text-[var(--av-primary)]">Retry loading expenses</button>
        </div>
      )}

      {/* Tabs */}
      {canApproveExpenses && (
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
      {tab === 'approvals' && canApproveExpenses && (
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
        </div>
      )}

      {tab === 'approvals' && canApproveExpenses && (
        <section className="mt-6 rounded-2xl border border-black/[0.06] bg-white overflow-hidden">
          <div className="p-4 border-b border-black/[0.06]">
            <h2 className="font-semibold">Approved — Awaiting Reimbursement</h2>
          </div>
          {approvedClaims.length === 0 ? (
            <AvenizeState kind="empty" title="No reimbursements pending" description="Approved expense claims will appear here until they are reimbursed." />
          ) : (
            <div className="divide-y divide-black/[0.06]">
              {approvedClaims.map(claim => (
                <div key={claim.id} className="flex flex-wrap items-center justify-between gap-3 p-4">
                  <div>
                    <p className="font-medium">{claim.description}</p>
                    <p className="text-sm text-black">{claim.staff?.full_name || 'Staff'} · {formatDate(claim.expense_date)}</p>
                  </div>
                  <div className="flex items-center gap-3">
                    <strong>{claim.currency} {formatNumber(claim.amount)}</strong>
                    <button type="button" onClick={() => handleMarkReimbursed(claim.id)} className="rounded-lg bg-[var(--av-primary-soft)] px-3 py-2 text-sm font-medium text-[var(--av-primary)]">Mark Reimbursed</button>
                  </div>
                </div>
              ))}
            </div>
          )}
        </section>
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
    const amount = Number(form.amount)
    if (!staff?.id || !staff.business_id || !form.category_id || !Number.isFinite(amount) || amount <= 0 || !form.description.trim()) {
      alert('Enter a valid amount, category, and description before submitting.')
      return
    }

    setSubmitting(true)
    try {
      const { error } = await supabase.from('expense_claims').insert({
        staff_id: staff.id,
        business_id: staff.business_id,
        category_id: form.category_id,
        amount,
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
