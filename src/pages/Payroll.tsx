import { formatCurrency, formatDate as formatDateLocale } from '../lib/format'
// Payroll Page
// Payroll runs, salary calculations, and payment management

import { useState, useEffect, useMemo } from 'react'
import { useActiveBusinessStaff } from '../lib/useActiveBusinessStaff'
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

interface MyPayslip {
  payroll_run_id: string
  period_start: string
  period_end: string
  paid_at: string
  payment_reference: string | null
  basic_salary: number
  allowances: number
  overtime: number
  bonuses: number
  gross_salary: number
  pension: number
  paye: number
  nhf: number
  nsitf: number
  other_deductions: number
  total_deductions: number
  net_salary: number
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
  const { businessId, activeStaff, loading: membershipLoading } = useActiveBusinessStaff()
  const { showToast } = useToast()

  const [payrollRuns, setPayrollRuns] = useState<PayrollRun[]>([])
  const [myPayslips, setMyPayslips] = useState<MyPayslip[]>([])
  const [payslipLoading, setPayslipLoading] = useState(true)
  const [allStaff,setAllStaff] = useState<Staff[]>([])
  const [loading, setLoading] = useState(true)
  const [searchQuery, setSearchQuery] = useState('')
  const [showModal, setShowModal] = useState(false)
  const [showDetailModal, setShowDetailModal] = useState(false)
  const [selectedRun, setSelectedRun] = useState<PayrollRun | null>(null)
  const [selectedItems, setSelectedItems] = useState<PayrollItem[]>([])
  const [itemForm, setItemForm] = useState({ staff_id: '', basic_salary: '', allowances: '0', overtime: '0', bonuses: '0', pension: '0', paye: '0', nhf: '0', nsitf: '0', other_deductions: '0' })
  const [savingItem, setSavingItem] = useState(false)

  // Form state
  const [formData, setFormData] = useState({
    period_start: '',
    period_end: '',
  })

  const canManage = activeStaff ? hasPermission(activeStaff.role || 'staff', 'payroll', 'manage') : false
  const canApprove = activeStaff ? hasPermission(activeStaff.role || 'staff', 'payroll', 'approve') : false
  const canViewPayrollSummary = activeStaff ? hasPermission(activeStaff.role || 'staff', 'payroll', 'view') : false

  useEffect(() => {
    if (membershipLoading) return
    if (!businessId || !activeStaff) {
      setPayrollRuns([])
      setMyPayslips([])
      setAllStaff([])
      setLoading(false)
      setPayslipLoading(false)
      return
    }
    if (canViewPayrollSummary) void fetchPayrollRuns()
    else {
      setPayrollRuns([])
      setLoading(false)
    }
    void fetchMyPayslips()
    if (canManage) void fetchStaff()
  }, [businessId, activeStaff?.id, canManage, canViewPayrollSummary, membershipLoading])

  async function fetchPayrollRuns() {
    if (!businessId) return

    try {
      setLoading(true)
      const { data, error } = await supabase
        .from('payroll_runs')
        .select(`
          *,
          payroll_items(count)
        `)
        .eq('business_id', businessId)
        .order('created_at', { ascending: false })

      if (error) throw error
      setPayrollRuns(data || [])
    } catch (error) {
      console.error('Error fetching payroll runs:', error)
      showToast('Failed to load payroll runs', 'error')
    } finally {
      setLoading(false)
    }
  }

  async function fetchMyPayslips() {
    try {
      setPayslipLoading(true)
      const { data, error } = await supabase.rpc('get_my_paid_payslips', { p_business_id: businessId })
      if (error) throw error
      setMyPayslips((data || []) as MyPayslip[])
    } catch (error) {
      console.error('Error fetching employee payslips:', error)
      showToast('Failed to load your paid payslips', 'error')
    } finally {
      setPayslipLoading(false)
    }
  }

  async function fetchStaff() {
    if (!businessId) return

    try {
      const { data } = await supabase
        .from('staff')
        .select('id, full_name, email')
        .eq('business_id', businessId)
        .eq('is_active', true)
        .order('full_name')

      if (data) setAllStaff(data)
    } catch (error) {
      console.error('Error fetching staff:', error)
    }
  }

  async function fetchPayrollItems(runId: string) {
    try {
      const { data, error } = await supabase
        .from('payroll_items')
        .select(`
          *,
          staff:staff_id(full_name)
        `)
        .eq('payroll_run_id', runId)

      if (error) throw error

      const itemsWithNames = (data || []).map(item => ({
        ...item,
        staff_name: item.staff?.full_name,
      }))

      setSelectedItems(itemsWithNames)
    } catch (error) {
      console.error('Error fetching payroll items:', error)
      showToast('Failed to load payroll details', 'error')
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
    setSelectedRun(run)
    await fetchPayrollItems(run.id)
    setShowDetailModal(true)
  }

  async function handleSubmit(e: React.FormEvent) {
    e.preventDefault()
    if (!businessId || !activeStaff?.id || !formData.period_start || !formData.period_end || formData.period_end < formData.period_start) {
      showToast('Enter a valid payroll period', 'error')
      return
    }

    try {
      const { error } = await supabase
        .from('payroll_runs')
        .insert({
          business_id: businessId,
          created_by: activeStaff.id,
          period_start: formData.period_start,
          period_end: formData.period_end,
          status: 'draft',
        })

      if (error) throw error
      showToast('Payroll run created', 'success')
      setShowModal(false)
      await fetchPayrollRuns()
    } catch (error) {
      console.error('Error creating payroll run:', error)
      showToast('Failed to create payroll run', 'error')
    }
  }

  async function addPayrollItem(e: React.FormEvent) {
    e.preventDefault()
    if (!selectedRun || selectedRun.status !== 'draft' || !itemForm.staff_id || !itemForm.basic_salary) return
    setSavingItem(true)
    try {
      const amount = (value: string) => Number(value || 0)
      const { error } = await supabase.rpc('add_payroll_item', {
        p_payroll_run_id: selectedRun.id,
        p_staff_id: itemForm.staff_id,
        p_basic_salary: amount(itemForm.basic_salary),
        p_allowances: amount(itemForm.allowances),
        p_overtime: amount(itemForm.overtime),
        p_bonuses: amount(itemForm.bonuses),
        p_pension: amount(itemForm.pension),
        p_paye: amount(itemForm.paye),
        p_nhf: amount(itemForm.nhf),
        p_nsitf: amount(itemForm.nsitf),
        p_other_deductions: amount(itemForm.other_deductions),
      })
      if (error) throw error
      setItemForm({ staff_id: '', basic_salary: '', allowances: '0', overtime: '0', bonuses: '0', pension: '0', paye: '0', nhf: '0', nsitf: '0', other_deductions: '0' })
      await fetchPayrollItems(selectedRun.id)
      showToast('Employee added to payroll', 'success')
    } catch (error) {
      console.error('Error adding payroll item:', error)
      showToast(error instanceof Error ? error.message : 'Failed to add employee to payroll', 'error')
    } finally {
      setSavingItem(false)
    }
  }

  async function updateRunStatus(run: PayrollRun, newStatus: string) {
    const paymentReference = newStatus === 'paid' ? prompt('Enter the bank/payment reference for the completed payroll transfer:') : null
    if (newStatus === 'paid' && !paymentReference?.trim()) return
    const transition = newStatus === 'calculated' ? 'calculate' : newStatus
    try {
      const { error } = await supabase.rpc('transition_payroll_run', {
        p_payroll_run_id: run.id,
        p_transition: transition,
        p_payment_reference: paymentReference?.trim() || null,
      })
      if (error) throw error
      showToast(newStatus === 'paid' ? 'Payroll marked paid with payment reference' : `Payroll ${newStatus}`, 'success')
      await fetchPayrollRuns()
      if (selectedRun?.id === run.id) {
        const { data: refreshed, error: refreshError } = await supabase
          .from('payroll_runs')
          .select('*')
          .eq('id', run.id)
          .eq('business_id', businessId)
          .single()
        if (!refreshError && refreshed) setSelectedRun(refreshed as PayrollRun)
        await fetchPayrollItems(run.id)
      }
    } catch (error) {
      console.error('Error updating payroll run:', error)
      showToast(error instanceof Error ? error.message : 'Payroll transition failed', 'error')
    }
  }

  async function deleteRun(id: string) {
    if (!confirm('Are you sure you want to delete this payroll run?')) return

    try {
      const { error } = await supabase
        .from('payroll_runs')
        .delete()
        .eq('id', id)
        .eq('business_id', businessId)
        .eq('status', 'draft')

      if (error) throw error
      showToast('Payroll run deleted', 'success')
      fetchPayrollRuns()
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
        <section className="bg-[var(--av-surface-elevated)] rounded-xl border border-[var(--av-border)] mb-6">
          <div className="p-4 border-b border-[var(--av-border)]">
            <h2 className="font-semibold text-[var(--av-text)]">My paid payslips</h2>
            <p className="text-xs text-[var(--av-text-muted)] mt-1">Only settled payroll periods belonging to your staff account are shown here.</p>
          </div>
          {payslipLoading ? (
            <div className="p-6 text-sm text-[var(--av-text-muted)]">Loading your payslips…</div>
          ) : myPayslips.length === 0 ? (
            <div className="p-6 text-sm text-[var(--av-text-muted)]">No paid payslips are available yet.</div>
          ) : (
            <div className="divide-y divide-[var(--av-border)]">
              {myPayslips.map(payslip => (
                <div key={payslip.payroll_run_id} className="p-4">
                  <div className="flex flex-wrap items-center justify-between gap-2 mb-3">
                    <p className="text-sm font-medium text-[var(--av-text)]">
                      {formatDateValue(payslip.period_start)} – {formatDateValue(payslip.period_end)}
                    </p>
                    <span className="text-xs text-[var(--av-text-muted)]">
                      Paid {formatDateValue(payslip.paid_at)}
                    </span>
                  </div>
                  <div className="grid grid-cols-2 md:grid-cols-4 gap-3">
                    <div><p className="text-xs text-[var(--av-text-muted)]">Gross pay</p><p className="text-sm font-medium">{formatCurrency(payslip.gross_salary)}</p></div>
                    <div><p className="text-xs text-[var(--av-text-muted)]">Deductions</p><p className="text-sm font-medium text-[var(--av-danger)]">-{formatCurrency(payslip.total_deductions)}</p></div>
                    <div><p className="text-xs text-[var(--av-text-muted)]">Net pay</p><p className="text-sm font-semibold text-[var(--av-success)]">{formatCurrency(payslip.net_salary)}</p></div>
                    <div><p className="text-xs text-[var(--av-text-muted)]">Payment reference</p><p className="text-sm font-medium break-all">{payslip.payment_reference || 'Not provided'}</p></div>
                  </div>
                  <details className="mt-3">
                    <summary className="cursor-pointer text-xs font-medium text-[var(--av-primary)]">View pay breakdown</summary>
                    <div className="grid grid-cols-2 md:grid-cols-4 gap-2 mt-3 text-xs">
                      <p>Basic: {formatCurrency(payslip.basic_salary)}</p>
                      <p>Allowances: {formatCurrency(payslip.allowances)}</p>
                      <p>Overtime: {formatCurrency(payslip.overtime)}</p>
                      <p>Bonuses: {formatCurrency(payslip.bonuses)}</p>
                      <p>Pension: {formatCurrency(payslip.pension)}</p>
                      <p>PAYE: {formatCurrency(payslip.paye)}</p>
                      <p>NHF: {formatCurrency(payslip.nhf)}</p>
                      <p>NSITF: {formatCurrency(payslip.nsitf)}</p>
                      <p>Other deductions: {formatCurrency(payslip.other_deductions)}</p>
                    </div>
                  </details>
                </div>
              ))}
            </div>
          )}
        </section>
        {canViewPayrollSummary && (
        <>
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
                              {canManage ? `${(run as any).payroll_items?.[0]?.count || 0} employees` : 'Individual pay details restricted'}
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
                          {canManage && (
                            <button
                              onClick={() => viewRunDetails(run)}
                              className="p-1.5 text-[var(--av-text-disabled)] hover:text-[var(--av-primary)] hover:bg-[var(--av-primary-soft)] rounded"
                              title="View employee pay details"
                            >
                              <Eye className="w-4 h-4" />
                            </button>
                          )}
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
                            <button
                              onClick={() => updateRunStatus(run, 'paid')}
                              className="p-1.5 text-[var(--av-text-disabled)] hover:text-[var(--av-text)] hover:bg-[var(--av-primary-subtle)] rounded"
                              title="Mark as Paid"
                            >
                              <Wallet className="w-4 h-4" />
                            </button>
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
        </>
        )}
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

              {selectedRun.status === 'draft' && canManage && (
                <form onSubmit={addPayrollItem} className="mb-6 rounded-xl border border-[var(--av-border)] p-4 space-y-3">
                  <h3 className="text-sm font-semibold text-[var(--av-text)]">Add employee payroll line</h3>
                  <div className="grid grid-cols-1 sm:grid-cols-3 gap-3">
                    <label className="text-xs text-[var(--av-text-muted)] sm:col-span-1">Employee
                      <select required value={itemForm.staff_id} onChange={e => setItemForm(v => ({ ...v, staff_id: e.target.value }))} className="mt-1 w-full rounded-lg border border-[var(--av-border)] bg-[var(--av-surface)] p-2 text-sm">
                        <option value="">Select employee</option>
                        {allStaff.map(person => <option key={person.id} value={person.id}>{person.full_name || person.email}</option>)}
                      </select>
                    </label>
                    {([
                      ['basic_salary','Basic salary'],['allowances','Allowances'],['overtime','Overtime'],['bonuses','Bonuses'],
                      ['pension','Pension'],['paye','PAYE'],['nhf','NHF'],['nsitf','NSITF'],['other_deductions','Other deductions']
                    ] as Array<[keyof typeof itemForm,string]>).map(([key,label]) => (
                      <label key={key} className="text-xs text-[var(--av-text-muted)]">{label}
                        <input required={key === 'basic_salary'} type="number" min="0" step="0.01" value={itemForm[key]} onChange={e => setItemForm(v => ({ ...v, [key]: e.target.value }))} className="mt-1 w-full rounded-lg border border-[var(--av-border)] bg-[var(--av-surface)] p-2 text-sm" />
                      </label>
                    ))}
                  </div>
                  <p className="text-xs text-[var(--av-text-muted)]">Enter verified statutory deductions for the employee and period. Avenize records these amounts; it does not currently certify PAYE or pension calculations.</p>
                  <button type="submit" disabled={savingItem} className="px-4 py-2 rounded-lg bg-[var(--av-primary)] text-white text-sm disabled:opacity-50">{savingItem ? 'Adding…' : 'Add employee to payroll'}</button>
                </form>
              )}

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
