import { formatCurrency, formatDate as formatDateLocale } from '../lib/format'
import { AvenizePageHeader } from '../components/AvenizePageHeader'
import AvenizeState from '../components/AvenizeState'
// Payroll Page
// Payroll runs, salary calculations, and payment management

import { useState, useEffect, useMemo } from 'react'
import { useActiveWorkspaceStaff } from '../lib/useActiveWorkspaceStaff'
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
  paid: 'Paid · unverified',
}

export default function PayrollPage() {
  const { businessId, activeStaffId, activeRole, loading: workspaceStaffLoading, error: workspaceStaffError } = useActiveWorkspaceStaff()
  const { showToast } = useToast()

  const [payrollRuns, setPayrollRuns] = useState<PayrollRun[]>([])
  const [, setAllStaff] = useState<Staff[]>([])
  const [loading, setLoading] = useState(true)
  const [loadError, setLoadError] = useState<string | null>(null)
  const [staffLoadError, setStaffLoadError] = useState<string | null>(null)
  const [itemsLoading, setItemsLoading] = useState(false)
  const [itemsError, setItemsError] = useState<string | null>(null)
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

  const canViewPayroll = ['owner', 'admin', 'manager'].includes(activeRole || '')
  const canManage = hasPermission(activeRole || 'staff', 'payroll', 'manage')
  const canApprove = hasPermission(activeRole || 'staff', 'payroll', 'approve')

  useEffect(() => {
    setPayrollRuns([])
    setAllStaff([])
    setSelectedRun(null)
    setSelectedItems([])
    if (workspaceStaffLoading) {
      setLoading(true)
      return
    }
    if (businessId && canViewPayroll) {
      void fetchPayrollRuns()
      if (canManage) void fetchStaff()
    } else if (businessId) {
      setPayrollRuns([])
      setLoading(false)
      setLoadError(null)
      setStaffLoadError(null)
    } else {
      setLoadError('Choose a business workspace to view payroll records.')
      setLoading(false)
      setStaffLoadError('An active business workspace is required to load staff for payroll.')
    }
  }, [businessId, activeRole, canViewPayroll, canManage, workspaceStaffLoading])

  async function fetchPayrollRuns() {
    if (!businessId || !canViewPayroll) {
      setLoadError('Choose a business workspace to view payroll records.')
      setLoading(false)
      return
    }

    try {
      setLoading(true)
      setLoadError(null)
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
      setLoadError('Payroll runs could not be loaded. Existing payroll records have been preserved.')
      showToast('Failed to load payroll runs', 'error')
    } finally {
      setLoading(false)
    }
  }

  async function fetchStaff() {
    if (!businessId || !canManage) {
      setStaffLoadError('An active business workspace is required to load staff for payroll.')
      return
    }

    setStaffLoadError(null)
    try {
      const { data, error } = await supabase
        .from('staff')
        .select('id, full_name, email')
        .eq('business_id', businessId)
        .eq('is_active', true)
        .order('full_name')
      if (error) throw error
      setAllStaff(data ?? [])
      if (!data?.length) setStaffLoadError('No active staff records are available. Payroll runs cannot be created until staff records are configured.')
    } catch (error) {
      console.error('Error fetching staff:', error)
      setStaffLoadError('Active staff records could not be loaded. Creating a payroll run is disabled until the staff source is available.')
    }
  }

  async function fetchPayrollItems(runId: string) {
    if (!canViewPayroll) return
    setItemsLoading(true)
    setItemsError(null)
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

      const itemsWithNames = (data || []).map(item => ({
        ...item,
        staff_name: item.staff?.full_name,
      }))

      setSelectedItems(itemsWithNames)
    } catch (error) {
      console.error('Error fetching payroll items:', error)
      setItemsError('Payroll line items could not be loaded. The run totals are not enough to verify employee-level pay.')
      showToast('Failed to load payroll details', 'error')
    } finally {
      setItemsLoading(false)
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

  if (workspaceStaffLoading) return <AvenizeState kind="loading" title="Checking payroll access" description="Confirming your employee profile in the active subsidiary." />
  if (businessId && !canViewPayroll) {
    return (
      <div className="pb-20">
        <AvenizePageHeader title="Payroll" description="Restricted workforce compensation workspace." />
        <AvenizeState
          kind="empty"
          title="Payroll access is restricted"
          description="Payroll runs contain salary totals, employee pay lines and bank details. Only owners, admins and managers can view this workspace. Ask an authorized business administrator if you need payroll access."
        />
      </div>
    )
  }

  if (loading) return <div className="pb-20"><AvenizePageHeader title="Payroll" description="Run payroll, review employee pay and track approvals." /><AvenizeState kind="loading" title="Loading payroll" description="Checking payroll runs and active staff records." /></div>
  if (loadError) return <div className="pb-20"><AvenizePageHeader title="Payroll" description="Run payroll, review employee pay and track approvals." /><AvenizeState kind="error" title="Payroll records are unavailable" description={loadError} action={{ label: 'Try again', onClick: () => void fetchPayrollRuns() }} /></div>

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
    if (!businessId) return

    try {
      if (!formData.period_start || !formData.period_end || formData.period_end < formData.period_start) {
        showToast('Choose a valid payroll period. The end date must be on or after the start date.', 'error')
        return
      }
      const { data, error } = await supabase.rpc('create_payroll_run', {
        p_business_id: businessId,
        p_period_start: formData.period_start,
        p_period_end: formData.period_end,
      })

      if (error) throw error
      const result = Array.isArray(data) ? data[0] : data
      if (!result?.run_id || result.status !== 'draft') {
        throw new Error('The server did not confirm payroll run creation.')
      }
      showToast('Draft payroll run created', 'success')
      setShowModal(false)
      fetchPayrollRuns()
    } catch (error) {
      console.error('Error creating payroll run:', error)
      showToast('Failed to create payroll run', 'error')
    }
  }

  async function updateRunStatus(run: PayrollRun, newStatus: string) {
    if (!businessId || !activeStaffId || newStatus !== 'approved' || run.status !== 'calculated' || !canApprove) {
      showToast('This payroll transition is unavailable until its calculation and approval controls are verified.', 'error')
      return
    }

    try {
      const { data, error } = await supabase.rpc('approve_payroll_run', {
        p_run_id: run.id,
      })

      if (error) throw error
      const result = Array.isArray(data) ? data[0] : data
      if (result?.run_id !== run.id || result.status !== 'approved') {
        throw new Error('The server did not confirm payroll approval.')
      }
      showToast('Payroll run approved after employee-line and total reconciliation.', 'success')
      await fetchPayrollRuns()
    } catch (error) {
      console.error('Error updating payroll run:', error)
      showToast('Payroll run was not approved. Resolve the reconciliation or authorization issue and retry.', 'error')
    }
  }

  async function deleteRun(id: string) {
    if (!businessId || !activeStaffId) return
    if (!confirm('Are you sure you want to delete this payroll run?')) return

    try {
      const { data, error } = await supabase.rpc('delete_draft_payroll_run', {
        p_run_id: id,
      })
      if (error) throw error
      const result = Array.isArray(data) ? data[0] : data
      if (result?.run_id !== id || result.status !== 'deleted') {
        throw new Error('The server did not confirm payroll draft deletion.')
      }
      showToast('Draft payroll run deleted', 'success')
      fetchPayrollRuns()
    } catch (error) {
      console.error('Error deleting payroll run:', error)
      showToast('Failed to delete payroll run', 'error')
    }
  }

  function formatDateValue(dateStr: string): string { return formatDateLocale(dateStr) }

  return (
    <div className="min-h-screen bg-[var(--av-surface-2)]">
      {(workspaceStaffError || !activeStaffId) && <p role="status" className="mx-6 mt-4 rounded-xl border border-[var(--av-border)] px-4 py-3 text-sm text-[var(--av-text-secondary)]">{workspaceStaffError ?? 'Your employee profile is not linked to this workspace. Payroll can be reviewed, but payroll actions are paused until an authorised employee profile is available.'}</p>}
      {/* Header */}
      <div className="bg-[var(--av-surface)] border-b border-[var(--av-border)] px-6 py-4">
        <AvenizePageHeader className="av-page-header--flush" title="Payroll" description="Manage payroll runs and salary payments">
          {canManage && <button disabled={!!staffLoadError || !!workspaceStaffError || !activeStaffId} title={staffLoadError || workspaceStaffError || (!activeStaffId ? 'An employee profile in this workspace is required to create payroll.' : undefined)} onClick={() => openModal()} className="px-4 py-2 bg-[var(--av-primary)] text-white rounded-lg text-sm font-medium hover:bg-[var(--av-primary-hover)] disabled:opacity-50 disabled:cursor-not-allowed flex items-center gap-2"><Plus className="w-4 h-4" />New Payroll Run</button>}
        </AvenizePageHeader>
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
                <p className="text-sm text-[var(--av-text-muted)]">Historical paid labels · unverified</p>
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
                <p className="text-sm text-[var(--av-text-muted)]">Net on runs marked paid · unverified</p>
              </div>
            </div>
          </div>
        </div>

        <div className="mb-4 rounded-xl border border-[var(--av-warning)]/30 bg-[var(--av-warning-soft)] px-4 py-3 text-sm text-[var(--av-text)]">
          Payroll calculation and payment execution are not connected in this workflow. Draft runs cannot be marked calculated, and approved runs cannot be marked paid without verified payment evidence. Existing Paid statuses are historical labels, not proof of settlement.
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
              <thead className="bg-[var(--av-surface-2)] border-b border-[var(--av-border)]">
                <tr>
                  <th className="px-4 py-3 text-left text-xs font-medium text-[var(--av-text-muted)] uppercase">Period</th>
                  <th className="px-4 py-3 text-left text-xs font-medium text-[var(--av-text-muted)] uppercase">Status</th>
                  <th className="px-4 py-3 text-left text-xs font-medium text-[var(--av-text-muted)] uppercase">Gross</th>
                  <th className="px-4 py-3 text-left text-xs font-medium text-[var(--av-text-muted)] uppercase">Deductions</th>
                  <th className="px-4 py-3 text-left text-xs font-medium text-[var(--av-text-muted)] uppercase">Net</th>
                  <th className="px-4 py-3 text-left text-xs font-medium text-[var(--av-text-muted)] uppercase">Actions</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-[var(--av-border)]">
                {loading ? (
                  <tr><td colSpan={6} className="px-4 py-8"><AvenizeState kind="loading" title="Loading payroll runs" description="Checking the latest payroll periods and approval status." compact /></td></tr>
                ) : payrollRuns.length === 0 ? (
                  <tr>
                    <td colSpan={6} className="px-4 py-10">
                      <div className="mx-auto flex max-w-lg flex-col items-center text-center">
                        <div className="mb-3 flex h-12 w-12 items-center justify-center rounded-2xl bg-[var(--av-primary-soft)]">
                          <FileText className="h-6 w-6 text-[var(--av-primary)]" />
                        </div>
                        <p className="font-semibold text-[var(--av-text)]">No payroll runs yet</p>
                        <p className="mt-1 max-w-sm text-sm text-[var(--av-text-secondary)]">
                          Create a payroll run to review employee pay, deductions and approvals in one place.
                        </p>
                        {canManage && (
                          <button type="button" onClick={() => openModal()} disabled={!!staffLoadError || !!workspaceStaffError || !activeStaffId}
                            title={staffLoadError || workspaceStaffError || (!activeStaffId ? 'An employee profile in this workspace is required to create payroll.' : 'Start your first payroll run')}
                            className="mt-4 inline-flex items-center gap-2 rounded-lg bg-[var(--av-primary)] px-4 py-2.5 text-sm font-semibold text-white disabled:cursor-not-allowed disabled:opacity-50">
                            <Plus className="h-4 w-4" /> New payroll run
                          </button>
                        )}
                        {staffLoadError && <p className="mt-2 text-xs text-[var(--av-warning)]">{staffLoadError}</p>}
                      </div>
                    </td>
                  </tr>
                ) : (
                  payrollRuns.map((run) => (
                    <tr key={run.id} className="hover:bg-[var(--av-surface-2)]">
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
                            <span className="px-2 py-1 text-xs text-[var(--av-text-muted)]" title="Payroll calculation is not implemented in this workflow.">
                              Calculation unavailable
                            </span>
                          )}
                          {run.status === 'calculated' && canApprove && (
                            <button
                              onClick={() => updateRunStatus(run, 'approved')}
                              className="p-1.5 text-[var(--av-text-disabled)] hover:text-[var(--av-success)] hover:bg-[var(--av-success-soft)] rounded"
                              title="Approve after payroll reconciliation" aria-label="Approve after payroll reconciliation"
                            >
                              <CheckCircle2 className="w-4 h-4" />
                            </button>
                          )}
                          {run.status === 'approved' && canManage && (
                            <span className="px-2 py-1 text-xs text-[var(--av-text-muted)]" title="A verified payment event is required before a run can be marked paid.">
                              Awaiting verified payment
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
                  className="px-4 py-2 border border-[var(--av-border)] rounded-lg text-sm hover:bg-[var(--av-surface-2)]"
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
                <div className="bg-[var(--av-surface-2)] rounded-lg p-4">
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
                  <thead className="bg-[var(--av-surface-2)]">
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
                    {itemsLoading ? (
                      <tr><td colSpan={6} className="p-3"><AvenizeState compact kind="loading" title="Loading employee pay lines" description="Checking each employee's salary and deductions." /></td></tr>
                    ) : itemsError ? (
                      <tr><td colSpan={6} className="p-3"><AvenizeState compact kind="error" title="Employee pay details unavailable" description={itemsError} action={{ label: 'Retry', onClick: () => selectedRun && void fetchPayrollItems(selectedRun.id) }} /></td></tr>
                    ) : selectedItems.length === 0 ? (
                      <tr>
                        <td colSpan={6} className="px-4 py-4 text-center text-[var(--av-text-muted)]">
                          No employee pay lines are recorded for this run.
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
