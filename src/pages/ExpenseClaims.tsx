import { formatCurrency, formatDate, formatDateTime, formatTime, formatNumber } from '../lib/format'
import { useState, useEffect, useRef } from 'react'
import {
  Receipt, Plus, DollarSign, Clock, CheckCircle, XCircle, Paperclip,
  FileText, RefreshCw, CreditCard, X
} from 'lucide-react'
import { useAuth } from '../lib/AuthContext'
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
  rejection_reason?: string | null
  reimbursed_at?: string | null
  payment_reference?: string | null
  reimbursement?: { payment_reference: string; payment_date: string; evidence_url: string; recorded_at: string } | null
  staff?: any
}

export default function ExpenseClaimsPage() {
  const { staff } = useAuth()
  const canApprove = ['owner', 'admin', 'manager'].includes(staff?.role || '')
  const [claims, setClaims] = useState<ExpenseClaim[]>([])
  const [categories, setCategories] = useState<ExpenseCategory[]>([])
  const [pendingApprovals, setPendingApprovals] = useState<ExpenseClaim[]>([])
  const [approvedForReimbursement, setApprovedForReimbursement] = useState<ExpenseClaim[]>([])
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState<string | null>(null)
  const [showModal, setShowModal] = useState(false)
  const [tab, setTab] = useState<'my' | 'approvals'>('my')
  const [filter, setFilter] = useState<string>('all')
  const [reimbursementClaim, setReimbursementClaim] = useState<ExpenseClaim | null>(null)
  const [claimAction, setClaimAction] = useState<{ type: 'approve' | 'reject' | 'cancel' | 'attach-receipt'; claimId: string } | null>(null)

  const requestGeneration = useRef(0)
  const currentWorkspace = useRef('')
  currentWorkspace.current = staff?.business_id && staff?.id ? `${staff.business_id}:${staff.id}:${staff.role || ''}` : ''

  useEffect(() => {
    void loadData()
    return () => { requestGeneration.current += 1 }
  }, [staff?.business_id, staff?.id, staff?.role])

  async function loadData() {
    const requestedWorkspace = staff?.business_id && staff?.id ? `${staff.business_id}:${staff.id}:${staff.role || ''}` : ''
    if (currentWorkspace.current !== requestedWorkspace) return
    const generation = ++requestGeneration.current
    if (!canApprove) setTab('my')
    if (!staff?.business_id || !staff?.id) {
      setClaims([])
      setCategories([])
      setPendingApprovals([])
      setApprovedForReimbursement([])
      setClaimAction(null)
      setReimbursementClaim(null)
      setShowModal(false)
      setError('Choose a business workspace and sign in again to view expense claims.')
      setLoading(false)
      return
    }
    setLoading(true)
    setError(null)
    setClaims([])
    setPendingApprovals([])
    setApprovedForReimbursement([])
    setCategories([])
    setClaimAction(null)
    setReimbursementClaim(null)
    setShowModal(false)

    try {
      const { data: cats, error: categoriesError } = await supabase
        .from('expense_categories')
        .select('*')
        .eq('business_id', staff.business_id)
        .eq('is_active', true)
        .order('name')
      if (categoriesError) throw categoriesError

      const { data: userClaims, error: claimsError } = await supabase
        .from('expense_claims')
        .select('*, category:expense_categories(*), reimbursement:expense_reimbursements(payment_reference,payment_date,evidence_url,recorded_at)')
        .eq('business_id', staff.business_id)
        .eq('staff_id', staff.id)
        .order('created_at', { ascending: false })
        .limit(50)
      if (claimsError) throw claimsError

      const claimsWithCats: ExpenseClaim[] = (userClaims || []).map(c => ({
        ...c,
        category: cats?.find(cat => cat.id === c.category_id) || c.category,
      }))

      let nextPendingApprovals: ExpenseClaim[] = []
      let nextApprovedForReimbursement: ExpenseClaim[] = []
      if (canApprove) {
        const { data: pending, error: approvalsError } = await supabase
          .from('expense_claims')
          .select('*, staff:staff(full_name, email, avatar_url), category:expense_categories(*)')
          .eq('business_id', staff.business_id)
          .eq('status', 'pending')
          .neq('staff_id', staff.id)
          .order('created_at', { ascending: false })
        if (approvalsError) throw approvalsError

        const { data: approved, error: reimbursementQueueError } = await supabase
          .from('expense_claims')
          .select('*, staff:staff(full_name, email, avatar_url), category:expense_categories(*)')
          .eq('business_id', staff.business_id)
          .eq('status', 'approved')
          .neq('staff_id', staff.id)
          .order('approved_at', { ascending: true })
        if (reimbursementQueueError) throw reimbursementQueueError

        nextPendingApprovals = pending || []
        nextApprovedForReimbursement = approved || []
      }

      // Commit a complete, same-workspace snapshot only if this request is still current.
      if (generation !== requestGeneration.current) return
      setClaims(claimsWithCats)
      setPendingApprovals(nextPendingApprovals)
      setApprovedForReimbursement(nextApprovedForReimbursement)
      setCategories(cats || [])
    } catch (e) {
      console.error('Failed to load expenses:', e)
      if (generation === requestGeneration.current) {
        setError('Expense data could not be loaded. Your existing claims have not been changed.')
      }
    } finally {
      if (generation === requestGeneration.current) setLoading(false)
    }
  }

  const statusConfig: Record<string, { bg: string; text: string; icon: any }> = {
    draft: { bg: 'bg-[var(--av-surface-elevated)]', text: 'text-[var(--av-text)]', icon: FileText },
    pending: { bg: 'bg-amber-100', text: 'text-[var(--av-warning)]', icon: Clock },
    approved: { bg: 'bg-green-100', text: 'text-[var(--av-success)]', icon: CheckCircle },
    rejected: { bg: 'bg-red-100', text: 'text-[var(--av-danger)]', icon: XCircle },
    reimbursed: { bg: 'bg-[var(--av-primary-soft)]', text: 'text-[var(--av-primary)]', icon: CreditCard },
    cancelled: { bg: 'bg-[var(--av-surface-2)]', text: 'text-[var(--av-text-muted)]', icon: XCircle },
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
          onClick={() => setShowModal(true)}
          disabled={!staff?.business_id || !staff?.id}
          title={!staff?.business_id || !staff?.id ? 'Choose an active business workspace first.' : undefined}
          className="min-h-11 flex items-center gap-2 px-4 py-2 rounded-lg bg-[var(--av-primary)] text-[var(--av-on-primary)] text-sm disabled:cursor-not-allowed disabled:opacity-50"
        >
          <Plus size={16} />
          New Expense
        </button>
      </AvenizePageHeader>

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
      {canApprove && (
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
            {['all', 'draft', 'pending', 'approved', 'rejected', 'cancelled', 'reimbursed'].map(f => (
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
                          {claim.status === 'reimbursed' && claim.reimbursement && (
                            <div className="mt-3 rounded-lg border border-[var(--av-border)] bg-[var(--av-surface-2)] p-3 text-xs text-[var(--av-text)]">
                              <div className="font-semibold">Reimbursement recorded</div>
                              <div className="mt-1">Reference: {claim.reimbursement.payment_reference}</div>
                              <div>Payment date: {formatDate(claim.reimbursement.payment_date)}</div>
                              <a href={claim.reimbursement.evidence_url} target="_blank" rel="noopener noreferrer" className="mt-1 inline-block underline underline-offset-2 hover:text-[var(--av-primary)]">Open reconciliation evidence</a>
                              <p className="mt-2 text-[var(--av-text-muted)]">Recorded by finance; Avenize has not independently verified the external transfer.</p>
                            </div>
                          )}
                          {claim.receipt_urls && claim.receipt_urls.length > 0 && (
                            <div className="mt-2 flex flex-wrap items-center gap-2 text-xs text-[var(--av-text)]">
                              <Paperclip size={12} />
                              {claim.receipt_urls.map((url, index) => (
                                <a key={url} href={url} target="_blank" rel="noopener noreferrer" className="underline underline-offset-2 hover:text-[var(--av-primary)]">
                                  Open receipt {index + 1}
                                </a>
                              ))}
                            </div>
                          )}
                          {claim.status === 'pending' && (
                            <div className="mt-3 flex flex-wrap gap-2">
                              <button type="button" onClick={() => setClaimAction({ type: 'attach-receipt', claimId: claim.id })} className="min-h-10 rounded-lg border border-[var(--av-border)] px-3 text-xs font-medium text-[var(--av-text)] hover:bg-[var(--av-surface-2)]">
                                Add receipt link
                              </button>
                              <button type="button" onClick={() => setClaimAction({ type: 'cancel', claimId: claim.id })} className="min-h-10 rounded-lg border border-[var(--av-border)] px-3 text-xs font-medium text-[var(--av-danger)] hover:bg-[var(--av-danger-soft)]">
                                Cancel claim
                              </button>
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
      {tab === 'approvals' && canApprove && (
        <div className="bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] overflow-hidden">
          <div className="p-4 border-b border-[var(--av-border)]">
            <h2 className="font-semibold">Pending Approvals</h2>
            <p className="mt-1 text-sm text-[var(--av-text-muted)]">Approval authorizes the claim; it does not move money. Record reimbursement only after matching the payment against your bank or payment-provider evidence. Avenize stores your reconciliation record but does not independently verify the transfer.</p>
          </div>

          {error ? (
            <AvenizeState kind="error" title="Approval queue unavailable" description={error}>
              <button type="button" onClick={() => void loadData()} className="avenize-state__action">Try again</button>
            </AvenizeState>
          ) : loading ? (
            <AvenizeState kind="loading" title="Loading approval queue" description="Checking pending claims and reimbursement records." />
          ) : pendingApprovals.length === 0 ? (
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
                      {claim.receipt_urls && claim.receipt_urls.length > 0 ? (
                        <div className="mt-2 flex flex-wrap gap-3 text-xs text-[var(--av-text)]">
                          {claim.receipt_urls.map((url, index) => (
                            <a key={url} href={url} target="_blank" rel="noopener noreferrer" className="underline underline-offset-2 hover:text-[var(--av-primary)]">
                              View receipt {index + 1}
                            </a>
                          ))}
                        </div>
                      ) : claim.category?.requires_receipt ? (
                        <p className="mt-2 text-xs font-medium text-[var(--av-warning)]">Receipt link required before this claim can be approved.</p>
                      ) : null}
                      <div className="mt-3 flex gap-2">
                        <button
                          onClick={() => setClaimAction({ type: 'approve', claimId: claim.id })}
                          disabled={!!claim.category?.requires_receipt && !(claim.receipt_urls?.length)}
                          title={claim.category?.requires_receipt && !(claim.receipt_urls?.length) ? 'A receipt link is required before approval.' : undefined}
                          className="flex-1 py-2 rounded-lg bg-[var(--av-success-soft)] text-white text-sm font-medium disabled:cursor-not-allowed disabled:opacity-40"
                        >
                          Approve
                        </button>
                        <button
                          onClick={() => setClaimAction({ type: 'reject', claimId: claim.id })}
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

          <div className="border-t border-[var(--av-border)] p-4">
            <div className="mb-3">
              <h3 className="font-semibold">Approved · Awaiting reimbursement</h3>
              <p className="mt-1 text-sm text-[var(--av-text-muted)]">These claims are approved but have no reimbursement record yet. Reconcile against external payment evidence before recording.</p>
            </div>
            {approvedForReimbursement.length === 0 ? (
              <AvenizeState kind="empty" title="No approved claims awaiting reimbursement" description="Approved claims will appear here until finance records their reimbursement." />
            ) : (
              <div className="divide-y divide-[var(--av-border)]">
                {approvedForReimbursement.map(claim => (
                  <div key={claim.id} className="flex flex-wrap items-center justify-between gap-3 py-4">
                    <div className="min-w-0">
                      <div className="font-medium">{claim.staff?.full_name || 'Staff'} · {claim.description}</div>
                      <div className="text-sm text-[var(--av-text-muted)]">{claim.category?.name || 'Uncategorised'} · {formatDate(claim.expense_date)}</div>
                      <div className="mt-1 font-semibold">{claim.currency} {formatNumber(claim.amount)}</div>
                    </div>
                    <button type="button" onClick={() => setReimbursementClaim(claim)} className="min-h-10 rounded-lg bg-[var(--av-primary)] px-4 py-2 text-sm font-medium text-[var(--av-on-primary)]">
                      Record reimbursement
                    </button>
                  </div>
                ))}
              </div>
            )}
          </div>
        </div>
      )}

      {claimAction && (
        <ExpenseClaimActionModal
          action={claimAction}
          onClose={() => setClaimAction(null)}
          onSuccess={() => { setClaimAction(null); void loadData() }}
        />
      )}

      {reimbursementClaim && (
        <ReimbursementModal
          claim={reimbursementClaim}
          onClose={() => setReimbursementClaim(null)}
          onSuccess={() => { setReimbursementClaim(null); void loadData() }}
        />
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
    receipt_links: '',
  })
  const [submitting, setSubmitting] = useState(false)
  const [error, setError] = useState<string | null>(null)

  async function handleSubmit(e: React.FormEvent) {
    e.preventDefault()
    setError(null)
    if (!staff?.id || !staff?.business_id) {
      setError('Choose an active business workspace before submitting an expense.')
      return
    }
    const amount = Number(form.amount)
    if (!Number.isFinite(amount) || amount <= 0) {
      setError('Enter an expense amount greater than zero.')
      return
    }
    const receiptUrls = form.receipt_links.split(/\r?\n|,/).map(value => value.trim()).filter(Boolean)
    if (receiptUrls.some(value => !/^https:\/\//i.test(value))) {
      setError('Receipt links must begin with https://.')
      return
    }
    if (!form.category_id) {
      setError('Choose an expense category.')
      return
    }

    setSubmitting(true)
    try {
      const { data, error } = await supabase.rpc('submit_expense_claim', {
        p_business_id: staff.business_id,
        p_category_id: form.category_id,
        p_amount: amount,
        p_currency: form.currency,
        p_description: form.description.trim(),
        p_expense_date: form.expense_date,
        p_receipt_urls: receiptUrls,
      })
      if (error) throw error
      const result = Array.isArray(data) ? data[0] : data
      if (!result?.claim_id || result.status !== 'pending') {
        throw new Error('The server did not confirm expense submission.')
      }
      onSuccess()
    } catch (e) {
      console.error('Failed to submit:', e)
      setError(e instanceof Error ? e.message : 'That claim could not be submitted. Review the details and try again.')
    } finally {
      setSubmitting(false)
    }
  }

  return (
      <AvenizeOverlay open onOpenChange={(open) => { if (!open && !submitting) onClose() }} kind="modal" side="center" ariaLabel="New Expense Claim">
        <div className="av-modal-panel flex w-full flex-col">
          <div className="flex items-start justify-between gap-4 border-b border-[var(--av-border)] px-6 py-4">
            <h2 className="text-lg font-semibold text-[var(--av-text)]">New Expense Claim</h2>
            <button
              type="button"
              onClick={onClose}
              disabled={submitting}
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
                min="0.01"
                step="0.01"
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

          <div>
            <label className="block text-sm font-medium mb-2">Receipt links</label>
            <textarea
              value={form.receipt_links}
              onChange={e => setForm({ ...form, receipt_links: e.target.value })}
              className="w-full px-4 py-3 rounded-xl border border-[var(--av-border)] resize-none"
              rows={2}
              placeholder="https://… (one secure link per line)"
            />
            <p className="mt-1 text-xs text-[var(--av-text-muted)]">
              Categories that require receipts cannot be submitted without at least one HTTPS receipt link. Avenize stores the link; it does not verify the external file or grant access to it.
            </p>
          </div>

          {error && <div role="alert" className="rounded-lg border border-[var(--av-danger)]/30 bg-[var(--av-danger-soft)] px-3 py-2 text-sm text-[var(--av-danger)]">{error}</div>}

        </form>
        <div className="px-6 pb-5">
          <AvenizeActionFooter
            secondary={{ label: 'Cancel', onClick: onClose, disabled: submitting }}
            primary={{ label: submitting ? 'Submitting…' : 'Submit claim', type: 'submit', form: 'expense-claim-form', loading: submitting, disabled: submitting }}
          />
        </div>
        </div>
      </AvenizeOverlay>
  )
}

function ReimbursementModal({
  claim, onClose, onSuccess,
}: {
  claim: ExpenseClaim
  onClose: () => void
  onSuccess: () => void
}) {
  const [form, setForm] = useState({
    payment_reference: '',
    paid_amount: String(claim.amount),
    currency: claim.currency,
    payment_date: (() => {
      const now = new Date()
      return `${now.getFullYear()}-${String(now.getMonth() + 1).padStart(2, '0')}-${String(now.getDate()).padStart(2, '0')}`
    })(),
    evidence_url: '',
    note: '',
  })
  const [submitting, setSubmitting] = useState(false)
  const [error, setError] = useState<string | null>(null)

  async function handleSubmit(e: React.FormEvent) {
    e.preventDefault()
    setError(null)
    const paidAmount = Number(form.paid_amount)
    if (!form.payment_reference.trim() || form.payment_reference.trim().length < 3) {
      setError('Enter the payment reference shown by your bank or payment provider.')
      return
    }
    if (!Number.isFinite(paidAmount) || paidAmount <= 0) {
      setError('Enter the positive amount that was actually paid.')
      return
    }
    if (!/^[A-Za-z]{3}$/.test(form.currency.trim())) {
      setError('Enter a valid three-letter currency code.')
      return
    }
    if (!form.payment_date || form.payment_date > (() => {
      const now = new Date()
      return `${now.getFullYear()}-${String(now.getMonth() + 1).padStart(2, '0')}-${String(now.getDate()).padStart(2, '0')}`
    })()) {
      setError('Choose a payment date that is today or earlier.')
      return
    }
    if (!/^https:\/\//i.test(form.evidence_url.trim())) {
      setError('Add an HTTPS link to the bank statement or transfer evidence.')
      return
    }

    setSubmitting(true)
    try {
      const { data, error: rpcError } = await supabase.rpc('record_expense_reimbursement', {
        p_claim_id: claim.id,
        p_payment_reference: form.payment_reference.trim(),
        p_paid_amount: paidAmount,
        p_currency: form.currency.trim().toUpperCase(),
        p_payment_date: form.payment_date,
        p_evidence_url: form.evidence_url.trim(),
        p_reconciliation_note: form.note.trim() || null,
      })
      if (rpcError) throw rpcError
      const result = Array.isArray(data) ? data[0] : data
      if (result?.claim_id !== claim.id || result.status !== 'reimbursed' || !result.reimbursement_id) {
        throw new Error('The server did not confirm reimbursement reconciliation.')
      }
      onSuccess()
    } catch (e) {
      setError(e instanceof Error ? e.message : 'The reimbursement could not be recorded. Review the details and try again.')
    } finally {
      setSubmitting(false)
    }
  }

  return (
    <AvenizeOverlay open onOpenChange={(open) => { if (!open && !submitting) onClose() }} kind="modal" side="center" ariaLabel="Record expense reimbursement">
      <div className="av-modal-panel flex w-full flex-col">
        <div className="flex items-start justify-between gap-4 border-b border-[var(--av-border)] px-6 py-4">
          <div>
            <h2 className="text-lg font-semibold text-[var(--av-text)]">Record reimbursement</h2>
            <p className="mt-1 text-sm text-[var(--av-text-muted)]">Reconcile an external payment against this approved claim.</p>
          </div>
          <button type="button" onClick={onClose} disabled={submitting} aria-label="Close" className="inline-flex min-h-[44px] min-w-[44px] shrink-0 items-center justify-center rounded-[var(--av-radius-sm)] text-[var(--av-text-secondary)] transition-colors hover:bg-[var(--av-surface-2)] disabled:opacity-40">
            <X size={18} />
          </button>
        </div>
        <form id="expense-reimbursement-form" onSubmit={handleSubmit} className="min-h-0 flex-1 space-y-4 overflow-y-auto px-6 py-5">
          <div className="rounded-xl border border-[var(--av-border)] bg-[var(--av-surface-2)] p-4">
            <div className="text-xs font-medium uppercase tracking-wide text-[var(--av-text-muted)]">Approved claim</div>
            <div className="mt-1 font-semibold text-[var(--av-text)]">{claim.description}</div>
            <div className="mt-1 text-sm text-[var(--av-text-muted)]">{claim.category?.name || 'Expense'} · {formatDate(claim.expense_date)}</div>
            <div className="mt-2 text-xl font-bold text-[var(--av-text)]">{claim.currency} {formatNumber(claim.amount)}</div>
            <p className="mt-2 text-xs text-[var(--av-text-muted)]">The amount and currency must match the approved claim. Recording this entry does not initiate a transfer.</p>
          </div>

          <div>
            <label htmlFor="reimbursement-reference" className="mb-1.5 block text-sm font-medium text-[var(--av-text)]">Payment reference</label>
            <input id="reimbursement-reference" value={form.payment_reference} onChange={e => setForm({ ...form, payment_reference: e.target.value })} minLength={3} maxLength={120} autoComplete="off" required className="w-full rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] px-4 py-3 text-[var(--av-text)]" placeholder="Bank or provider transaction reference" />
          </div>
          <div className="grid grid-cols-2 gap-3">
            <div>
              <label htmlFor="reimbursement-amount" className="mb-1.5 block text-sm font-medium text-[var(--av-text)]">Amount paid</label>
              <input id="reimbursement-amount" type="number" min="0.01" step="0.01" value={form.paid_amount} onChange={e => setForm({ ...form, paid_amount: e.target.value })} required className="w-full rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] px-4 py-3 text-[var(--av-text)]" />
            </div>
            <div>
              <label htmlFor="reimbursement-currency" className="mb-1.5 block text-sm font-medium text-[var(--av-text)]">Currency</label>
              <input id="reimbursement-currency" value={form.currency} onChange={e => setForm({ ...form, currency: e.target.value.toUpperCase() })} maxLength={3} minLength={3} required className="w-full rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] px-4 py-3 uppercase text-[var(--av-text)]" />
            </div>
          </div>
          <div>
            <label htmlFor="reimbursement-date" className="mb-1.5 block text-sm font-medium text-[var(--av-text)]">Payment date</label>
            <input id="reimbursement-date" type="date" value={form.payment_date} onChange={e => setForm({ ...form, payment_date: e.target.value })} max={(() => { const now = new Date(); return `${now.getFullYear()}-${String(now.getMonth() + 1).padStart(2, '0')}-${String(now.getDate()).padStart(2, '0')}` })()} required className="w-full rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] px-4 py-3 text-[var(--av-text)]" />
          </div>
          <div>
            <label htmlFor="reimbursement-evidence" className="mb-1.5 block text-sm font-medium text-[var(--av-text)]">Payment evidence link</label>
            <input id="reimbursement-evidence" type="url" inputMode="url" value={form.evidence_url} onChange={e => setForm({ ...form, evidence_url: e.target.value })} required className="w-full rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] px-4 py-3 text-[var(--av-text)]" placeholder="https://…" />
            <p className="mt-1 text-xs text-[var(--av-text-muted)]">Use a secure link to the relevant bank statement or transfer record. Avenize stores the link but does not verify the external document or transfer.</p>
          </div>
          <div>
            <label htmlFor="reimbursement-note" className="mb-1.5 block text-sm font-medium text-[var(--av-text)]">Reconciliation note <span className="font-normal text-[var(--av-text-muted)]">(optional)</span></label>
            <textarea id="reimbursement-note" value={form.note} onChange={e => setForm({ ...form, note: e.target.value })} maxLength={1000} rows={3} className="w-full resize-y rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] px-4 py-3 text-[var(--av-text)]" placeholder="Add context about the statement line or reconciliation check." />
          </div>
          {error && <div role="alert" className="rounded-lg border border-[var(--av-danger)]/30 bg-[var(--av-danger-soft)] px-3 py-2 text-sm text-[var(--av-danger)]">{error}</div>}
        </form>
        <div className="px-6 pb-5">
          <AvenizeActionFooter
            secondary={{ label: 'Cancel', onClick: onClose, disabled: submitting }}
            primary={{ label: submitting ? 'Recording…' : 'Record reimbursement', type: 'submit', form: 'expense-reimbursement-form', loading: submitting, disabled: submitting }}
          />
        </div>
      </div>
    </AvenizeOverlay>
  )
}

function ExpenseClaimActionModal({
  action, onClose, onSuccess,
}: {
  action: { type: 'approve' | 'reject' | 'cancel' | 'attach-receipt'; claimId: string }
  onClose: () => void
  onSuccess: () => void
}) {
  const [value, setValue] = useState('')
  const [submitting, setSubmitting] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const config = {
    approve: { title: 'Approve expense claim', description: 'Approve this claim for reimbursement review. This does not transfer money.', label: 'Confirm approval', field: 'none' },
    reject: { title: 'Reject expense claim', description: 'Give the employee a clear reason so they know what needs to change.', label: 'Reject claim', field: 'reason' },
    cancel: { title: 'Cancel expense claim', description: 'This withdraws your pending claim. Add a reason for the audit history.', label: 'Cancel claim', field: 'reason' },
    'attach-receipt': { title: 'Attach receipt link', description: 'Add a secure link to a receipt for this pending claim.', label: 'Attach receipt', field: 'url' },
  }[action.type]

  async function handleSubmit(e: React.FormEvent) {
    e.preventDefault()
    setError(null)
    if (config.field !== 'none' && !value.trim()) {
      setError(config.field === 'url' ? 'Enter the secure receipt link.' : 'A reason is required to continue.')
      return
    }
    if (config.field === 'url' && !/^https:\/\//i.test(value.trim())) {
      setError('Receipt links must begin with https://.')
      return
    }
    setSubmitting(true)
    try {
      let data: any
      let rpcError: any
      if (action.type === 'approve' || action.type === 'reject') {
        const result = await supabase.rpc('decide_expense_claim', {
          p_claim_id: action.claimId,
          p_decision: action.type,
          p_reason: action.type === 'reject' ? value.trim() : null,
        })
        data = result.data
        rpcError = result.error
      } else if (action.type === 'cancel') {
        const result = await supabase.rpc('cancel_expense_claim', {
          p_claim_id: action.claimId,
          p_reason: value.trim(),
        })
        data = result.data
        rpcError = result.error
      } else {
        const result = await supabase.rpc('attach_expense_claim_receipts', {
          p_claim_id: action.claimId,
          p_receipt_urls: [value.trim()],
        })
        data = result.data
        rpcError = result.error
      }
      if (rpcError) throw rpcError
      const result = Array.isArray(data) ? data[0] : data
      if (action.type === 'approve' && (result?.claim_id !== action.claimId || result.status !== 'approved')) {
        throw new Error('The server did not confirm approval.')
      }
      if (action.type === 'reject' && (result?.claim_id !== action.claimId || result.status !== 'rejected')) {
        throw new Error('The server did not confirm rejection.')
      }
      if (action.type === 'cancel' && (result?.claim_id !== action.claimId || result.status !== 'cancelled')) {
        throw new Error('The server did not confirm cancellation.')
      }
      if (action.type === 'attach-receipt' && (result?.claim_id !== action.claimId || typeof result.receipt_count !== 'number')) {
        throw new Error('The server did not confirm the receipt attachment.')
      }
      onSuccess()
    } catch (e) {
      setError(e instanceof Error ? e.message : 'The action could not be completed. Review the details and try again.')
    } finally {
      setSubmitting(false)
    }
  }

  return (
    <AvenizeOverlay open onOpenChange={(open) => { if (!open && !submitting) onClose() }} kind="modal" side="center" ariaLabel={config.title}>
      <div className="av-modal-panel flex w-full flex-col">
        <div className="flex items-start justify-between gap-4 border-b border-[var(--av-border)] px-6 py-4">
          <div>
            <h2 className="text-lg font-semibold text-[var(--av-text)]">{config.title}</h2>
            <p className="mt-1 text-sm text-[var(--av-text-muted)]">{config.description}</p>
          </div>
          <button type="button" onClick={onClose} disabled={submitting} aria-label="Close" className="inline-flex min-h-[44px] min-w-[44px] shrink-0 items-center justify-center rounded-[var(--av-radius-sm)] text-[var(--av-text-secondary)] transition-colors hover:bg-[var(--av-surface-2)] disabled:opacity-40">
            <X size={18} />
          </button>
        </div>
        <form id="expense-claim-action-form" onSubmit={handleSubmit} className="space-y-4 px-6 py-5">
          {config.field === 'reason' && (
            <div>
              <label htmlFor="expense-claim-action-value" className="mb-1.5 block text-sm font-medium text-[var(--av-text)]">{action.type === 'reject' ? 'Rejection reason' : 'Cancellation reason'}</label>
              <textarea id="expense-claim-action-value" value={value} onChange={e => setValue(e.target.value)} minLength={3} maxLength={1000} rows={4} required className="w-full resize-y rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] px-4 py-3 text-[var(--av-text)]" placeholder="Write a clear reason…" />
            </div>
          )}
          {config.field === 'url' && (
            <div>
              <label htmlFor="expense-claim-action-value" className="mb-1.5 block text-sm font-medium text-[var(--av-text)]">HTTPS receipt link</label>
              <input id="expense-claim-action-value" type="url" inputMode="url" value={value} onChange={e => setValue(e.target.value)} required className="w-full rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] px-4 py-3 text-[var(--av-text)]" placeholder="https://…" />
              <p className="mt-1 text-xs text-[var(--av-text-muted)]">Avenize stores this link but does not verify the external file or its access permissions.</p>
            </div>
          )}
          {error && <div role="alert" className="rounded-lg border border-[var(--av-danger)]/30 bg-[var(--av-danger-soft)] px-3 py-2 text-sm text-[var(--av-danger)]">{error}</div>}
        </form>
        <div className="px-6 pb-5">
          <AvenizeActionFooter
            secondary={{ label: 'Back', onClick: onClose, disabled: submitting }}
            primary={{ label: submitting ? 'Saving…' : config.label, type: 'submit', form: 'expense-claim-action-form', loading: submitting, disabled: submitting }}
          />
        </div>
      </div>
    </AvenizeOverlay>
  )
}
