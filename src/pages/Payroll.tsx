import { formatCurrency, formatDate as formatDateLocale } from '../lib/format'
// Payroll Page
// Payroll runs, salary calculations, and payment management

import { useState, useEffect, useMemo, useRef } from 'react'
import { useAuth } from '../lib/AuthContext'
import { supabase } from '../lib/supabase'
import { useToast } from '../components/Toast'
import { hasPermission } from '../lib/permissions'
import {
  Wallet, Plus, Search, Calendar, FileText, CheckCircle2, Clock, Trash2, Eye, X
} from 'lucide-react'

interface PayrollRun {
  id: string
  business_id: string
  period_start: string
  period_end: string
  status: 'draft' | 'calculated' | 'approved' | 'paid'
  total_gross: number
  total_deductions: number
  total_net: number
  approved_by?: string
  paid_at?: string
  created_at: string
  payroll_items?: PayrollItem[]
}

interface PayrollItem {
  id: string
  payroll_run_id: string
  staff_id: string
  basic_salary: number
  allowances: number
  overtime: number
  bonuses: number
  gross_salary?: number
  pension: number
  paye: number
  nhf: number
  nsitf: number
  other_deductions: number
  total_deductions?: number
  net_salary?: number
  bank_name?: string
  account_number?: string
  created_at: string
  staff_name?: string
}

interface Staff {
  id: string
  full_name: string
  email: string
}

const STATUS_COLORS = {
  draft: 'bg-[var(--av-surface-2)] text-[var(--av-text-muted)]',
  calculated: 'bg-[var(--av-primary-soft)] text-[var(--av-primary)]',
  approved: 'bg-[var(--av-warning-soft)] text-[var(--av-warning)]',
  paid: 'bg-[var(--av-success-soft)] text-[var(--av-success)]',
}

const STATUS_LABELS = {
  draft: 'Draft',
  calculated: 'Calculated',
  approved: 'Approved',
  paid: 'Paid',
}

export default function PayrollPage() {
  const { staff } = useAuth()
  const { showToast } = useToast()

  const [payrollRuns, setPayrollRuns] = useState<PayrollRun[]>([])
  const [,setAllStaff] = useState<Staff[]>([])
  const [loading, setLoading] = useState(true)
  const [loadError, setLoadError] = useState(false)
  const loadRequestRef = useRef(0)
  const detailRequestRef = useRef(0)
  const [searchQuery, setSearchQuery] = useState('')
  const [showModal, setShowModal] = useState(false)
  const [showDetailModal, setShowDetailModal] = useState(false)
  const [selectedRun, setSelectedRun] = useState<PayrollRun | null>(null)
  const [selectedItems, setSelectedItems] = useState<PayrollItem[]>([])

  // Form state
  const [formData, setFormData] = useState({
    period_start: '',
    period_end: '',
  })

  const canManage = staff ? hasPermission(staff.role || 'staff', 'payroll', 'manage') : false
  const canApprove = staff ? hasPermission(staff.role || 'staff', 'payroll', 'approve') : false

  useEffect(() => {
    loadRequestRef.current += 1
    setPayrollRuns([])
    setSelectedRun(null)
    setSelectedItems([])
    detailRequestRef.current += 1
    if (staff?.business_id) {
      void fetchPayrollRuns()
      void fetchStaff()
    } else {
      setPayrollRuns([])
      setAllStaff([])
      setLoadError(false)
      setLoading(false)
    }
  }, [staff?.business_id, staff?.id, staff?.role])

  async function fetchPayrollRuns() {
    const businessId = staff?.business_id
    if (!businessId) return
    const requestId = ++loadRequestRef.current

    try {
      setLoading(true)
      setLoadError(false)
      const { data, error } = await supabase
        .from('payroll_runs')
        .select(`
          *,
          payroll_items(count)
        `)
        .eq('business_id', businessId)
        .order('created_at', { ascending: false })

      if (error) throw error
      if (requestId !== loadRequestRef.current || staff?.business_id !== businessId) return
      setPayrollRuns(data || [])
    } catch (error) {
      console.error('Error fetching payroll runs:', error)
      if (requestId === loadRequestRef.current) {
        setLoadError(true)
        showToast('Failed to load payroll runs', 'error')
      }
    } finally {
      if (requestId === loadRequestRef.current) setLoading(false)
    }
  }

  async function fetchStaff() {
    const businessId = staff?.business_id
    if (!businessId) return

    try {
      const { data, error } = await supabase
        .from('staff')
        .select('id, full_name, email')
        .eq('business_id', businessId)
        .eq('is_active', true)
        .order('full_name')

      if (error) throw error
      if (staff?.business_id === businessId && data) setAllStaff(data)
    } catch (error) {
      console.error('Error fetching staff:', error)
    }
  }

  async function fetchPayrollItems(runId: string) {
    const businessId = staff?.business_id
    if (!businessId || !payrollRuns.some(run => run.id === runId && run.business_id === businessId)) {
      showToast('This payroll run is not available in the current workspace', 'error')
      return false
    }
    const requestId = ++detailRequestRef.current
    setSelectedItems([])
    try {
      const { data, error } = await supabase
        .from('payroll_items')
        .select(`
          *,
          staff:staff_id(full_name)
        `)
        .eq('payroll_run_id', runId)

      if (error) throw error
      if (requestId !== detailRequestRef.current || staff?.business_id !== businessId) return false
      const itemsWithNames = (data || []).map(item => ({
        ...item,
        staff_name: item.staff?.full_name,
      }))
      setSelectedItems(itemsWithNames)
      return true
    } catch (error) {
      console.error('Error fetching payroll items:', error)
      if (requestId === detailRequestRef.current && staff?.business_id === businessId) {
        showToast('Failed to load payroll details', 'error')
      }
      return false
    }
  }

  // Stats
  const stats = useMemo(() => {
    const totalRuns = payrollRuns.length
    const pendingRuns = payrollRuns.filter(r => r.status === 'draft' || r.status === 'calculated').length
    const paidRuns = payrollRuns.filter(r => r.status === 'paid').length
    const totalPaid = payrollRuns
      .filter(r => r.status === 'paid')
      .reduce((sum, r) => sum + (r.total_net || 0), 0)

    return { totalRuns, pendingRuns, paidRuns, totalPaid }
  }, [payrollRuns])

  function openModal(run?: PayrollRun) {
    if (run) {
      setFormData({
        period_start: run.period_start,
        period_end: run.period_end,
      })
    } else {
      // Default to current month
      const now = new Date()
      const start = new Date(now.getFullYear(), now.getMonth(), 1)
      const end = new Date(now.getFullYear(), now.getMonth() + 1, 0)
      setFormData({
        period_start: start.toISOString().split('T')[0],
        period_end: end.toISOString().split('T')[0],
      })
    }
    setShowModal(true)
  }

  async function viewRunDetails(run: PayrollRun) {
    if (run.business_id !== staff?.business_id) return
    setSelectedRun(run)
    const loaded = await fetchPayrollItems(run.id)
    if (loaded) setShowDetailModal(true)
  }

  async function handleSubmit(e: React.FormEvent) {
    e.preventDefault()
    if (!staff?.business_id || !canManage) return
    if (!formData.period_start || !formData.period_end || formData.period_start > formData.period_end) {
      showToast('Choose a valid payroll period: the end date must be on or after the start date.', 'error')
      return
    }

    try {
      const { data: overlapping, error: overlapError } = await supabase
        .from('payroll_runs')
        .select('id')
        .eq('business_id', staff.business_id)
        .lte('period_start', formData.period_end)
        .gte('period_end', formData.period_start)
        .limit(1)
      if (overlapError) throw overlapError
      if (overlapping?.length) {
        showToast('A payroll run already exists for an overlapping period in this workspace.', 'error')
        return
      }
      const { error } = await supabase
        .from('payroll_runs')
        .insert({
          business_id: staff.business_id,
          period_start: formData.period_start,
          period_end: formData.period_end,
          status: 'draft',
        })

      if (error) throw error
      showToast('Payroll run created', 'success')
      setShowModal(false)
      fetchPayrollRuns()
    } catch (error) {
      console.error('Error creating payroll run:', error)
      showToast('Failed to create payroll run', 'error')
    }
  }

  async function updateRunStatus(run: PayrollRun, newStatus: string) {
    if (!staff?.business_id || run.business_id !== staff.business_id) return
    // "Paid" is a financial assertion. Until a payment provider/bank reconciliation
    // flow exists, the UI must not let a user mark an approved run as paid.
    const allowed = run.status === 'draft' && newStatus === 'calculated' && canManage
      || run.status === 'calculated' && newStatus === 'approved' && canApprove
    if (!allowed) {
      showToast('You cannot make this payroll status transition.', 'error')
      return
    }

    try {
      const updateData: Record<string, unknown> = { status: newStatus }
      if (newStatus === 'approved') updateData.approved_by = staff.id

      const { data, error } = await supabase
        .from('payroll_runs')
        .update(updateData)
        .eq('id', run.id)
        .eq('business_id', staff.business_id)
        .eq('status', run.status)
        .select('id')
        .maybeSingle()

      if (error) throw error
      if (!data) {
        showToast('This payroll run changed before the action completed. Refresh and review its status.', 'error')
        await fetchPayrollRuns()
        return
      }
      showToast(`Payroll ${newStatus}`, 'success')
      await fetchPayrollRuns()
    } catch (error) {
      console.error('Error updating payroll run:', error)
      showToast('Failed to update payroll run', 'error')
    }
  }

  async function deleteRun(id: string) {
    if (!staff?.business_id || !canManage) return
    const target = payrollRuns.find(run => run.id === id && run.business_id === staff.business_id)
    if (!target || target.status !== 'draft') {
      showToast('Only draft payroll runs in this workspace can be deleted.', 'error')
      return
    }
    if (!confirm('Are you sure you want to delete this payroll run?')) return

    try {
      const { data, error } = await supabase
        .from('payroll_runs')
        .delete()
        .eq('id', id)
        .eq('business_id', staff.business_id)
        .eq('status', 'draft')
        .select('id')
        .maybeSingle()

      if (error) throw error
      if (!data) {
        showToast('This payroll run is no longer a draft or is unavailable. Refresh and review its status.', 'error')
        await fetchPayrollRuns()
        return
      }
      showToast('Payroll run deleted', 'success')
      await fetchPayrollRuns()
    } catch (error) {
      console.error('Error deleting payroll run:', error)
      showToast('Failed to delete payroll run', 'error')
    }
  }

  function formatDateValue(dateStr: string): string { return formatDateLocale(dateStr) }

  return (
    <div className="min-h-screen bg-gray-50">
      {/* Header */}
      <div className="bg-[var(--av-surface)] border-b border-[var(--av-border)] px-6 py-4">
        <div className="flex items-center justify-between">
          <div>
            <h1 className="text-xl font-semibold text-[var(--av-text)]">Payroll</h1>
            <p className="text-sm text-[var(--av-text-muted)] mt-0.5">
              Manage payroll runs and salary payments
            </p>
          </div>
          {canManage && (
            <button
              onClick={() => openModal()}
              className="px-4 py-2 bg-[var(--av-primary)] text-white rounded-lg text-sm font-medium hover:bg-[var(--av-primary-hover)] flex items-center gap-2"
            >
              <Plus className="w-4 h-4" />
              New Payroll Run
            </button>
          )}
        </div>
      </div>

      <div className="p-6">
        {/* Stats */}
        <div className="grid grid-cols-2 md:grid-cols-4 gap-4 mb-6">
          <div className="bg-[var(--av-surface-elevated)] rounded-xl p-4 border border-[var(--av-border)]">
            <div className="flex items-center gap-3">
              <div className="p-2 rounded-lg bg-[var(--av-primary-soft)]">
                <FileText className="w-5 h-5 text-[var(--av-primary)]" />
              </div>
              <div>
                <p className="text-2xl font-bold text-[var(--av-text)]">{stats.totalRuns}</p>
                <p className="text-sm text-[var(--av-text-muted)]">Total Runs</p>
              </div>
            </div>
          </div>
          <div className="bg-[var(--av-surface-elevated)] rounded-xl p-4 border border-[var(--av-border)]">
            <div className="flex items-center gap-3">
              <div className="p-2 rounded-lg bg-amber-100">
                <Clock className="w-5 h-5 text-[var(--av-warning)]" />
              </div>
              <div>
                <p className="text-2xl font-bold text-[var(--av-text)]">{stats.pendingRuns}</p>
                <p className="text-sm text-[var(--av-text-muted)]">Pending</p>
              </div>
            </div>
          </div>
          <div className="bg-[var(--av-surface-elevated)] rounded-xl p-4 border border-[var(--av-border)]">
            <div className="flex items-center gap-3">
              <div className="p-2 rounded-lg bg-[var(--av-success-soft)]">
                <CheckCircle2 className="w-5 h-5 text-[var(--av-success)]" />
              </div>
              <div>
                <p className="text-2xl font-bold text-[var(--av-text)]">{stats.paidRuns}</p>
                <p className="text-sm text-[var(--av-text-muted)]">Paid</p>
              </div>
            </div>
          </div>
          <div className="bg-[var(--av-surface-elevated)] rounded-xl p-4 border border-[var(--av-border)]">
            <div className="flex items-center gap-3">
              <div className="p-2 rounded-lg bg-[var(--av-primary-soft)]">
                <Wallet className="w-5 h-5 text-[var(--av-text)]" />
              </div>
              <div>
                <p className="text-2xl font-bold text-[var(--av-text)]">{formatCurrency(stats.totalPaid)}</p>
                <p className="text-sm text-[var(--av-text-muted)]">Total Paid</p>
              </div>
            </div>
          </div>
        </div>

        {loadError && (
          <div role="alert" className="mb-4 rounded-xl border border-[var(--av-danger)]/30 p-4 text-sm">
            Payroll history could not be loaded. No payroll action is available until the records can be verified.
            <button type="button" onClick={() => void fetchPayrollRuns()} className="ml-2 font-semibold text-[var(--av-primary)]">Retry</button>
          </div>
        )}

        {/* Payroll Runs List */}
        <div className="bg-[var(--av-surface-elevated)] rounded-xl border border-[var(--av-border)]">
          <div className="p-4 border-b border-[var(--av-border)]">
            <div className="flex items-center gap-4">
              <div className="flex-1 relative">
                <Search className="absolute left-3 top-1/2 -translate-y-1/2 w-4 h-4 text-[var(--av-text-disabled)]" />
                <input
                  type="text"
                  placeholder="Search payroll runs..."
                  value={searchQuery}
                  onChange={(e) => setSearchQuery(e.target.value)}
                  className="w-full pl-10 pr-4 py-2 border border-[var(--av-border)] rounded-lg text-sm focus:outline-none focus:ring-2 focus:ring-blue-500"
                />
              </div>
            </div>
          </div>

          <div className="overflow-x-auto">
            <table className="w-full">
              <thead className="bg-gray-50 border-b border-[var(--av-border)]">
                <tr>
                  <th className="px-4 py-3 text-left text-xs font-medium text-[var(--av-text-muted)] uppercase">Period</th>
                  <th className="px-4 py-3 text-left text-xs font-medium text-[var(--av-text-muted)] uppercase">Status</th>
                  <th className="px-4 py-3 text-left text-xs font-medium text-[var(--av-text-muted)] uppercase">Gross</th>
                  <th className="px-4 py-3 text-left text-xs font-medium text-[var(--av-text-muted)] uppercase">Deductions</th>
                  <th className="px-4 py-3 text-left text-xs font-medium text-[var(--av-text-muted)] uppercase">Net</th>
                  <th className="px-4 py-3 text-left text-xs font-medium text-[var(--av-text-muted)] uppercase">Actions</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-gray-200">
                {loading ? (
                  <tr>
                    <td colSpan={6} className="px-4 py-8 text-center">
                      <div className="animate-spin w-8 h-8 border-2 border-[var(--av-primary)] border-t-transparent rounded-full mx-auto"></div>
                    </td>
                  </tr>
                ) : payrollRuns.length === 0 ? (
                  <tr>
                    <td colSpan={6} className="px-4 py-8 text-center text-[var(--av-text-muted)]">
                      No payroll runs found
                    </td>
                  </tr>
                ) : (
                  payrollRuns.map((run) => (
                    <tr key={run.id} className="hover:bg-gray-50">
                      <td className="px-4 py-3">
                        <div className="flex items-center gap-2">
                          <Calendar className="w-4 h-4 text-[var(--av-text-disabled)]" />
                          <div>
                            <p className="text-sm font-medium text-[var(--av-text)]">
                              {formatDateValue(run.period_start)} - {formatDateValue(run.period_end)}
                            </p>
                            <p className="text-xs text-[var(--av-text-muted)]">
                              {(run as any).payroll_items?.[0]?.count || 0} employees
                            </p>
                          </div>
                        </div>
                      </td>
                      <td className="px-4 py-3">
                        <span className={`px-2 py-1 text-xs rounded-full ${STATUS_COLORS[run.status]}`}>
                          {STATUS_LABELS[run.status]}
                        </span>
                      </td>
                      <td className="px-4 py-3 text-sm text-[var(--av-text)]">
                        {formatCurrency(run.total_gross || 0)}
                      </td>
                      <td className="px-4 py-3 text-sm text-[var(--av-danger)]">
                        -{formatCurrency(run.total_deductions || 0)}
                      </td>
                      <td className="px-4 py-3 text-sm font-medium text-[var(--av-text)]">
                        {formatCurrency(run.total_net || 0)}
                      </td>
                      <td className="px-4 py-3">
                        <div className="flex items-center gap-2">
                          <button
                            onClick={() => viewRunDetails(run)}
                            className="p-1.5 text-[var(--av-text-disabled)] hover:text-[var(--av-primary)] hover:bg-[var(--av-primary-soft)] rounded"
                            title="View details"
                          >
                            <Eye className="w-4 h-4" />
                          </button>
                          {run.status === 'draft' && canManage && (
                            <button
                              onClick={() => updateRunStatus(run, 'calculated')}
                              className="p-1.5 text-[var(--av-text-disabled)] hover:text-[var(--av-warning)] hover:bg-[var(--av-warning-soft)] rounded"
                              title="Calculate"
                            >
                              <FileText className="w-4 h-4" />
                            </button>
                          )}
                          {run.status === 'calculated' && canApprove && (
                            <button
                              onClick={() => updateRunStatus(run, 'approved')}
                              className="p-1.5 text-[var(--av-text-disabled)] hover:text-[var(--av-success)] hover:bg-[var(--av-success-soft)] rounded"
                              title="Approve"
                            >
                              <CheckCircle2 className="w-4 h-4" />
                            </button>
                          )}
                          {run.status === 'approved' && canManage && (
                            <span
                              className="inline-flex items-center gap-1 rounded-md px-2 py-1 text-xs text-[var(--av-text-muted)]"
                              title="Payment confirmation is unavailable until bank or payment-provider reconciliation is connected."
                            >
                              <Wallet className="h-3.5 w-3.5" />
                              Payment verification required
                            </span>
                          )}
                          {run.status === 'draft' && canManage && (
                            <button
                              onClick={() => deleteRun(run.id)}
                              className="p-1.5 text-[var(--av-text-disabled)] hover:text-[var(--av-danger)] hover:bg-[var(--av-danger-soft)] rounded"
                              title="Delete"
                            >
                              <Trash2 className="w-4 h-4" />
                            </button>
                          )}
                        </div>
                      </td>
                    </tr>
                  ))
                )}
              </tbody>
            </table>
          </div>
        </div>
      </div>

      {/* New Payroll Modal */}
      {showModal && (
        <div className="fixed inset-0 bg-black/50 flex items-center justify-center z-50 p-4">
          <div className="bg-[var(--av-surface-elevated)] rounded-xl max-w-md w-full">
            <div className="p-6 border-b border-[var(--av-border)]">
              <h2 className="text-lg font-semibold">New Payroll Run</h2>
            </div>
            <form onSubmit={handleSubmit} className="p-6 space-y-4">
              <div>
                <label className="block text-sm font-medium text-[var(--av-text-secondary)] mb-1">Period Start</label>
                <input
                  type="date"
                  required
                  value={formData.period_start}
                  onChange={(e) => setFormData({ ...formData, period_start: e.target.value })}
                  className="w-full px-3 py-2 border border-[var(--av-border)] rounded-lg text-sm focus:outline-none focus:ring-2 focus:ring-blue-500"
                />
              </div>
              <div>
                <label className="block text-sm font-medium text-[var(--av-text-secondary)] mb-1">Period End</label>
                <input
                  type="date"
                  required
                  value={formData.period_end}
                  onChange={(e) => setFormData({ ...formData, period_end: e.target.value })}
                  className="w-full px-3 py-2 border border-[var(--av-border)] rounded-lg text-sm focus:outline-none focus:ring-2 focus:ring-blue-500"
                />
              </div>
              <div className="flex justify-end gap-3 pt-4">
                <button
                  type="button"
                  onClick={() => setShowModal(false)}
                  className="px-4 py-2 border border-[var(--av-border)] rounded-lg text-sm hover:bg-gray-50"
                >
                  Cancel
                </button>
                <button
                  type="submit"
                  className="px-4 py-2 bg-[var(--av-primary)] text-white rounded-lg text-sm hover:bg-[var(--av-primary-hover)]"
                >
                  Create Run
                </button>
              </div>
            </form>
          </div>
        </div>
      )}

      {/* Payroll Detail Modal */}
      {showDetailModal && selectedRun && (
        <div className="fixed inset-0 bg-black/50 flex items-center justify-center z-50 p-4">
          <div className="bg-[var(--av-surface-elevated)] rounded-xl max-w-4xl w-full max-h-[90vh] overflow-y-auto">
            <div className="p-6 border-b border-[var(--av-border)] flex items-center justify-between">
              <div>
                <h2 className="text-lg font-semibold">Payroll Details</h2>
                <p className="text-sm text-[var(--av-text-muted)]">
                  {formatDateValue(selectedRun.period_start)} - {formatDateValue(selectedRun.period_end)}
                </p>
              </div>
              <button aria-label="Close"
                onClick={() => setShowDetailModal(false)}
                className="p-2 hover:bg-[var(--av-surface-2)] rounded-lg"
              >
                <X className="w-5 h-5" />
              </button>
            </div>

            <div className="p-6">
              {/* Summary */}
              <div className="grid grid-cols-3 gap-4 mb-6">
                <div className="bg-gray-50 rounded-lg p-4">
                  <p className="text-xs text-[var(--av-text-muted)] uppercase">Gross Pay</p>
                  <p className="text-xl font-bold text-[var(--av-text)]">{formatCurrency(selectedRun.total_gross || 0)}</p>
                </div>
                <div className="bg-[var(--av-danger-soft)] rounded-lg p-4">
                  <p className="text-xs text-[var(--av-text-muted)] uppercase">Deductions</p>
                  <p className="text-xl font-bold text-[var(--av-danger)]">-{formatCurrency(selectedRun.total_deductions || 0)}</p>
                </div>
                <div className="bg-[var(--av-success-soft)] rounded-lg p-4">
                  <p className="text-xs text-[var(--av-text-muted)] uppercase">Net Pay</p>
                  <p className="text-xl font-bold text-[var(--av-success)]">{formatCurrency(selectedRun.total_net || 0)}</p>
                </div>
              </div>

              {/* Items Table */}
              <h3 className="text-sm font-medium text-[var(--av-text-secondary)] mb-3">Employee Breakdown</h3>
              <div className="border border-[var(--av-border)] rounded-lg overflow-hidden">
                <table className="w-full">
                  <thead className="bg-gray-50">
                    <tr>
                      <th className="px-4 py-2 text-left text-xs font-medium text-[var(--av-text-muted)] uppercase">Employee</th>
                      <th className="px-4 py-2 text-right text-xs font-medium text-[var(--av-text-muted)] uppercase">Basic</th>
                      <th className="px-4 py-2 text-right text-xs font-medium text-[var(--av-text-muted)] uppercase">Allowances</th>
                      <th className="px-4 py-2 text-right text-xs font-medium text-[var(--av-text-muted)] uppercase">Gross</th>
                      <th className="px-4 py-2 text-right text-xs font-medium text-[var(--av-text-muted)] uppercase">Deductions</th>
                      <th className="px-4 py-2 text-right text-xs font-medium text-[var(--av-text-muted)] uppercase">Net</th>
                    </tr>
                  </thead>
                  <tbody className="divide-y divide-gray-200">
                    {selectedItems.length === 0 ? (
                      <tr>
                        <td colSpan={6} className="px-4 py-4 text-center text-[var(--av-text-muted)]">
                          No employees in this payroll run
                        </td>
                      </tr>
                    ) : (
                      selectedItems.map((item) => (
                        <tr key={item.id}>
                          <td className="px-4 py-3 text-sm font-medium text-[var(--av-text)]">
                            {item.staff_name || 'Unknown'}
                          </td>
                          <td className="px-4 py-3 text-sm text-[var(--av-text-muted)] text-right">
                            {formatCurrency(item.basic_salary)}
                          </td>
                          <td className="px-4 py-3 text-sm text-[var(--av-text-muted)] text-right">
                            {formatCurrency(item.allowances + item.overtime + item.bonuses)}
                          </td>
                          <td className="px-4 py-3 text-sm text-[var(--av-text)] text-right font-medium">
                            {formatCurrency(item.gross_salary || 0)}
                          </td>
                          <td className="px-4 py-3 text-sm text-[var(--av-danger)] text-right">
                            -{formatCurrency(item.total_deductions || 0)}
                          </td>
                          <td className="px-4 py-3 text-sm text-[var(--av-success)] text-right font-medium">
                            {formatCurrency(item.net_salary || 0)}
                          </td>
                        </tr>
                      ))
                    )}
                  </tbody>
                </table>
              </div>
            </div>
          </div>
        </div>
      )}
    </div>
  )
}
