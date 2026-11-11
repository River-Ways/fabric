// ============================================
// BUDGET MANAGEMENT PAGE
// Budget vs Actual tracking for departments/cost centers
// ============================================

import { useState, useEffect, useRef } from 'react'
import { useActiveWorkspaceStaff } from '../lib/useActiveWorkspaceStaff'
import { supabase } from '../lib/supabase'
import { useToast } from '../components/Toast'
import { AvenizeState } from '../components/AvenizeState'
import { AvenizePageHeader } from '../components/AvenizePageHeader'
import { formatCurrency, formatNumber } from '../lib/format'
import { AvenizeActionFooter, AvenizeOverlay } from '../components/ui'
import {
  Wallet, TrendingUp, Plus, ChevronDown,
  ChevronRight, Target, PieChart, Edit2, Trash2, AlertTriangle, CheckCircle2, X
} from 'lucide-react'

interface Budget {
  id: string
  name: string
  fiscal_year: number
  period_type: 'monthly' | 'quarterly' | 'yearly'
  total_amount: number
  allocated_amount: number
  spent_amount: number
  status: 'draft' | 'active' | 'closed' | 'overbudget'
  start_date: string
  end_date: string
  department_id: string | null
  cost_center_id: string | null
  department_name?: string
  cost_center_name?: string
}

interface Department {
  id: string
  name: string
}

interface CostCenter {
  id: string
  name: string
  code: string
}

export default function Budgets() {
  const { businessId, activeStaffId, loading: workspaceStaffLoading, error: workspaceStaffError } = useActiveWorkspaceStaff()
  const requestIdRef = useRef(0)
  const { showToast } = useToast()
  const [budgets, setBudgets] = useState<Budget[]>([])
  const [departments, setDepartments] = useState<Department[]>([])
  const [costCenters, setCostCenters] = useState<CostCenter[]>([])
  const [loading, setLoading] = useState(true)
  const [loadError, setLoadError] = useState<string | null>(null)
  const [expandedYears, setExpandedYears] = useState<Set<number>>(new Set())
  const [showModal, setShowModal] = useState(false)
  const [editingBudget, setEditingBudget] = useState<Budget | null>(null)
  const [selectedYear, setSelectedYear] = useState(new Date().getFullYear())

  const [form, setForm] = useState({
    name: '',
    fiscal_year: new Date().getFullYear(),
    period_type: 'yearly' as 'monthly' | 'quarterly' | 'yearly',
    total_amount: 0,
    department_id: '',
    cost_center_id: '',
    start_date: '',
    end_date: '',
  })

  useEffect(() => {
    setBudgets([])
    setDepartments([])
    setCostCenters([])
    void loadData()
    return () => { requestIdRef.current += 1 }
  }, [businessId])

  async function loadData() {
    const requestId = ++requestIdRef.current
    const targetBusinessId = businessId
    if (!targetBusinessId) {
      setLoadError('Choose a business workspace to view budgets.')
      setLoading(false)
      return
    }
    setLoading(true)
    setLoadError(null)

    try {
      // Load budgets
      const { data: budgetData, error: budgetError } = await supabase
        .from('budgets')
        .select(`
          *,
          departments:department_id (name),
          cost_centers:cost_center_id (name)
        `)
        .eq('business_id', targetBusinessId)
        .order('fiscal_year', { ascending: false })
      if (requestId !== requestIdRef.current) return
      if (budgetError) throw budgetError

      if (budgetData) {
        const formattedBudgets = budgetData.map(b => ({
          ...b,
          department_name: (b as any).departments?.name,
          cost_center_name: (b as any).cost_centers?.name,
        }))
        setBudgets(formattedBudgets)
        
        // Expand current year by default
        const currentYear = new Date().getFullYear()
        setExpandedYears(new Set([currentYear]))
      }

      // Load departments
      const { data: deptData, error: deptError } = await supabase
        .from('departments')
        .select('id, name')
        .eq('business_id', targetBusinessId)
        .eq('is_active', true)
      if (requestId !== requestIdRef.current) return
      if (deptError) throw deptError
      if (deptData) setDepartments(deptData)

      // Load cost centers
      const { data: ccData, error: ccError } = await supabase
        .from('cost_centers')
        .select('id, name, code')
        .eq('business_id', targetBusinessId)
        .eq('is_active', true)
      if (requestId !== requestIdRef.current) return
      if (ccError) throw ccError
      if (ccData) setCostCenters(ccData)

    } catch (error) {
      if (requestId !== requestIdRef.current) return
      console.error('Error loading budget data:', error)
      setLoadError('Budgets, departments or cost centres could not be loaded. The page will not present missing financial data as zero.')
      showToast('Failed to load budget data', 'error')
    } finally {
      if (requestId === requestIdRef.current) setLoading(false)
    }
  }

  // Group budgets by fiscal year
  const budgetsByYear = budgets.reduce((acc, budget) => {
    const year = budget.fiscal_year
    if (!acc[year]) acc[year] = []
    acc[year].push(budget)
    return acc
  }, {} as Record<number, Budget[]>)

  // Calculate totals for a year
  const getYearTotals = (yearBudgets: Budget[]) => {
    return yearBudgets.reduce((acc, b) => ({
      total: acc.total + Number(b.total_amount),
      allocated: acc.allocated + Number(b.allocated_amount),
      spent: acc.spent + Number(b.spent_amount),
    }), { total: 0, allocated: 0, spent: 0 })
  }

  const toggleYear = (year: number) => {
    const newExpanded = new Set(expandedYears)
    if (newExpanded.has(year)) {
      newExpanded.delete(year)
    } else {
      newExpanded.add(year)
    }
    setExpandedYears(newExpanded)
  }

  const openCreateModal = () => {
    setEditingBudget(null)
    setForm({
      name: '',
      fiscal_year: selectedYear,
      period_type: 'yearly',
      total_amount: 0,
      department_id: '',
      cost_center_id: '',
      start_date: '',
      end_date: '',
    })
    setShowModal(true)
  }

  const openEditModal = (budget: Budget) => {
    setEditingBudget(budget)
    setForm({
      name: budget.name,
      fiscal_year: budget.fiscal_year,
      period_type: budget.period_type,
      total_amount: Number(budget.total_amount),
      department_id: budget.department_id || '',
      cost_center_id: budget.cost_center_id || '',
      start_date: budget.start_date || '',
      end_date: budget.end_date || '',
    })
    setShowModal(true)
  }

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault()
    if (!businessId || !activeStaffId) return

    try {
      const budgetData = {
        name: form.name,
        fiscal_year: form.fiscal_year,
        period_type: form.period_type,
        total_amount: form.total_amount,
        allocated_amount: 0,
        spent_amount: 0,
        status: 'draft',
        department_id: form.department_id || null,
        cost_center_id: form.cost_center_id || null,
        start_date: form.start_date || null,
        end_date: form.end_date || null,
        business_id: businessId,
        created_by: activeStaffId,
      }

      if (editingBudget) {
        const { error } = await supabase
          .from('budgets')
          .update(budgetData)
          .eq('id', editingBudget.id).eq('business_id', businessId)
        
        if (error) throw error
        showToast('Budget updated successfully', 'success')
      } else {
        const { error } = await supabase
          .from('budgets')
          .insert(budgetData)
        
        if (error) throw error
        showToast('Budget created successfully', 'success')
      }

      setShowModal(false)
      loadData()
    } catch (error) {
      console.error('Error saving budget:', error)
      showToast('Failed to save budget', 'error')
    }
  }

  const toggleBudgetStatus = async (budget: Budget) => {
    const newStatus = budget.status === 'active' ? 'closed' : 'active'
    
    try {
      const { error } = await supabase
        .from('budgets')
        .update({ status: newStatus })
        .eq('id', budget.id).eq('business_id', businessId)
      
      if (error) throw error
      showToast(`Budget ${newStatus === 'active' ? 'activated' : 'closed'}`, 'success')
      loadData()
    } catch  {
      showToast('Failed to update budget status', 'error')
    }
  }

  const deleteBudget = async (budget: Budget) => {
    if (!confirm(`Delete budget "${budget.name}"? This cannot be undone.`)) return

    try {
      const { error } = await supabase
        .from('budgets')
        .delete()
        .eq('id', budget.id).eq('business_id', businessId)
      
      if (error) throw error
      showToast('Budget deleted', 'success')
      loadData()
    } catch  {
      showToast('Failed to delete budget', 'error')
    }
  }

  const getStatusColor = (status: string) => {
    switch (status) {
      case 'active': return 'text-[var(--av-success)] bg-[var(--av-success-soft)]'
      case 'draft': return 'text-[var(--av-warning)] bg-[var(--av-warning-soft)]'
      case 'closed': return 'text-[var(--av-text-muted)] bg-[var(--av-surface-2)]'
      case 'overbudget': return 'text-[var(--av-danger)] bg-[var(--av-danger-soft)]'
      default: return 'text-[var(--av-text-muted)] bg-[var(--av-surface-2)]'
    }
  }

  const getUtilizationPercent = (spent: number, total: number) => {
    if (total === 0) return 0
    return Math.min(100, (spent / total) * 100)
  }

  const getUtilizationColor = (percent: number) => {
    if (percent >= 100) return 'bg-[var(--av-danger)]'
    if (percent >= 80) return 'bg-[var(--av-warning)]'
    return 'bg-[var(--av-success)]'
  }

  if (loading) return <div className="p-6"><AvenizeState kind="loading" title="Loading budgets" description="Checking budgets, departments and cost centres." /></div>
  if (loadError) return <div className="p-6"><AvenizeState kind="error" title="Budget data is unavailable" description={loadError} action={{ label: 'Try again', onClick: () => void loadData() }} /></div>

  const years = Object.keys(budgetsByYear).map(Number).sort((a, b) => b - a)
  const allYears = years.length > 0 ? years : [selectedYear]

  return (
    <div className="p-6">
      {!workspaceStaffLoading && (workspaceStaffError || !activeStaffId) && <p role="status" className="mb-4 rounded-xl border border-[var(--av-border)] px-4 py-3 text-sm text-[var(--av-text-secondary)]">{workspaceStaffError ?? 'A workspace employee profile is required to create and manage budgets. You can still review existing budget data.'}</p>}
      <AvenizePageHeader title="Budget Management" description="Track and manage departmental budgets">
        <button
          onClick={openCreateModal} disabled={workspaceStaffLoading || !activeStaffId}
          className="min-h-11 flex items-center gap-2 px-4 py-2 bg-[var(--av-primary)] text-[var(--av-on-primary)] rounded-lg hover:bg-[var(--av-primary-hover)] transition"
        >
          <Plus size={20} />
          Create Budget
        </button>
      </AvenizePageHeader>

      {/* Summary Cards */}
      <div className="grid grid-cols-1 md:grid-cols-3 gap-4 mb-6">
        <SummaryCard
          title="Total Budget"
          value={budgets.reduce((sum, b) => sum + Number(b.total_amount), 0)}
          icon={<Wallet className="text-[var(--av-primary)]" />}
          color="blue"
        />
        <SummaryCard
          title="Total Allocated"
          value={budgets.reduce((sum, b) => sum + Number(b.allocated_amount), 0)}
          icon={<PieChart className="text-[var(--av-text)]" />}
          color="neutral"
        />
        <SummaryCard
          title="Total Spent"
          value={budgets.reduce((sum, b) => sum + Number(b.spent_amount), 0)}
          icon={<TrendingUp className="text-[var(--av-success)]" />}
          color="green"
          subtitle={`${getUtilizationPercent(
            budgets.reduce((sum, b) => sum + Number(b.spent_amount), 0),
            budgets.reduce((sum, b) => sum + Number(b.total_amount), 0)
          ).toFixed(1)}% utilized`}
        />
      </div>

      {/* Budget List by Year */}
      <div className="space-y-4">
        {allYears.map(year => {
          const yearBudgets = budgetsByYear[year] || []
          const totals = yearBudgets.length > 0 ? getYearTotals(yearBudgets) : { total: 0, allocated: 0, spent: 0 }
          const isExpanded = expandedYears.has(year)

          return (
            <div key={year} className="bg-[var(--av-surface-elevated)] rounded-xl border border-[var(--av-border)] overflow-hidden">
              {/* Year Header */}
              <button
                onClick={() => toggleYear(year)}
                className="w-full flex items-center justify-between p-4 hover:bg-[var(--av-surface-2)] transition"
              >
                <div className="flex items-center gap-3">
                  {isExpanded ? (
                    <ChevronDown size={20} className="text-[var(--av-text-disabled)]" />
                  ) : (
                    <ChevronRight size={20} className="text-[var(--av-text-disabled)]" />
                  )}
                  <span className="text-lg font-semibold">{year}</span>
                  <span className="text-sm text-[var(--av-text-muted)]">
                    {yearBudgets.length} budget{yearBudgets.length !== 1 ? 's' : ''}
                  </span>
                </div>
                <div className="flex items-center gap-6 text-sm">
                  <div className="text-right">
                    <p className="text-[var(--av-text-muted)]">Total</p>
                    <p className="font-semibold">{formatCurrency(totals.total, 'NGN')}</p>
                  </div>
                  <div className="text-right">
                    <p className="text-[var(--av-text-muted)]">Spent</p>
                    <p className="font-semibold">{formatCurrency(totals.spent, 'NGN')}</p>
                  </div>
                  <div className="w-24">
                    <div className="flex justify-between text-xs text-[var(--av-text-muted)] mb-1">
                      <span>Utilization</span>
                      <span>{formatNumber(totals.total > 0 ? (totals.spent / totals.total) * 100 : 0, { maximumFractionDigits: 0 })}%</span>
                    </div>
                    <div className="h-2 bg-[var(--av-surface-3)] rounded-full overflow-hidden">
                      <div
                        className={`h-full ${getUtilizationColor(totals.total > 0 ? (totals.spent / totals.total) * 100 : 0)}`}
                        style={{ width: `${totals.total > 0 ? Math.min(100, (totals.spent / totals.total) * 100) : 0}%` }}
                      />
                    </div>
                  </div>
                </div>
              </button>

              {/* Year Budgets */}
              {isExpanded && (
                <div className="border-t border-[var(--av-border)]">
                  {yearBudgets.length === 0 ? (
                    <div className="p-8 text-center text-[var(--av-text-muted)]">
                      <Target className="mx-auto mb-2 text-[var(--av-text-disabled)]" size={40} />
                      <p>No budgets for {year}</p>
                      <button
                        onClick={() => {
                          setSelectedYear(year)
                          openCreateModal()
                        }}
                        className="mt-2 text-[var(--av-primary)] hover:underline"
                      >
                        Create one
                      </button>
                    </div>
                  ) : (
                    <div className="divide-y divide-gray-100">
                      {yearBudgets.map(budget => {
                        const utilization = getUtilizationPercent(
                          Number(budget.spent_amount),
                          Number(budget.total_amount)
                        )
                        
                        return (
                          <div key={budget.id} className="p-4 hover:bg-[var(--av-surface-2)] transition">
                            <div className="flex items-center justify-between">
                              <div className="flex-1">
                                <div className="flex items-center gap-2">
                                  <h3 className="font-medium">{budget.name}</h3>
                                  <span className={`px-2 py-0.5 rounded text-xs font-medium ${getStatusColor(budget.status)}`}>
                                    {budget.status}
                                  </span>
                                </div>
                                <div className="flex items-center gap-4 mt-1 text-sm text-[var(--av-text-muted)]">
                                  {budget.department_name && (
                                    <span>{budget.department_name}</span>
                                  )}
                                  {budget.cost_center_name && (
                                    <span>• {budget.cost_center_name}</span>
                                  )}
                                  <span>• {budget.period_type}</span>
                                </div>
                              </div>

                              <div className="flex items-center gap-6">
                                <div className="text-right">
                                  <p className="text-sm text-[var(--av-text-muted)]">Budget</p>
                                  <p className="font-semibold">{formatCurrency(Number(budget.total_amount), 'NGN')}</p>
                                </div>
                                <div className="text-right">
                                  <p className="text-sm text-[var(--av-text-muted)]">Spent</p>
                                  <p className="font-semibold">{formatCurrency(Number(budget.spent_amount), 'NGN')}</p>
                                </div>
                                <div className="text-right">
                                  <p className="text-sm text-[var(--av-text-muted)]">Remaining</p>
                                  <p className={`font-semibold ${Number(budget.total_amount) - Number(budget.spent_amount) < 0 ? 'text-[var(--av-danger)]' : 'text-[var(--av-success)]'}`}>
                                    {formatCurrency(Number(budget.total_amount) - Number(budget.spent_amount), 'NGN')}
                                  </p>
                                </div>
                                <div className="w-20">
                                  <div className="h-2 bg-[var(--av-surface-3)] rounded-full overflow-hidden">
                                    <div
                                      className={`h-full ${getUtilizationColor(utilization)} transition-all`}
                                      style={{ width: `${utilization}%` }}
                                    />
                                  </div>
                                  <p className="text-xs text-center mt-1">{formatNumber(utilization, { maximumFractionDigits: 0 })}%</p>
                                </div>
                                <div className="flex items-center gap-2">
                                  <button
                                    onClick={() => toggleBudgetStatus(budget)}
                                    className={`p-2 rounded-lg ${budget.status === 'active' ? 'text-[var(--av-success)] hover:bg-[var(--av-success-soft)]' : 'text-[var(--av-text-disabled)] hover:bg-[var(--av-surface-2)]'}`}
                                    title={budget.status === 'active' ? 'Close Budget' : 'Activate Budget'}
                                  >
                                    <CheckCircle2 size={18} />
                                  </button>
                                  <button
                                    onClick={() => openEditModal(budget)}
                                    className="p-2 text-[var(--av-text-disabled)] hover:text-[var(--av-primary)] hover:bg-[var(--av-primary-soft)] rounded-lg"
                                  >
                                    <Edit2 size={18} />
                                  </button>
                                  <button
                                    onClick={() => deleteBudget(budget)}
                                    className="p-2 text-[var(--av-text-disabled)] hover:text-[var(--av-danger)] hover:bg-[var(--av-danger-soft)] rounded-lg"
                                  >
                                    <Trash2 size={18} />
                                  </button>
                                </div>
                              </div>
                            </div>

                            {utilization >= 80 && (
                              <div className="mt-3 flex items-center gap-2 text-sm text-[var(--av-warning)]">
                                <AlertTriangle size={16} />
                                <span>
                                  {utilization >= 100 
                                    ? 'Budget exceeded! Consider reviewing expenses.'
                                    : 'Approaching budget limit. Consider reviewing expenses.'}
                                </span>
                              </div>
                            )}
                          </div>
                        )
                      })}
                    </div>
                  )}
                </div>
              )}
            </div>
          )
        })}
      </div>

      {/* Create/Edit Modal */}
      {showModal && (
        <AvenizeOverlay open onOpenChange={(open) => { if (!open) setShowModal(false) }} kind="modal" side="center" ariaLabel={editingBudget ? 'Edit Budget' : 'Create Budget'}>
          <div className="av-modal-panel flex w-full flex-col">
            <div className="flex items-center justify-between gap-4 border-b border-[var(--av-border)] px-6 py-4">
              <h2 className="text-xl font-semibold text-[var(--av-text)]">
                {editingBudget ? 'Edit Budget' : 'Create Budget'}
              </h2>
              <button type="button" onClick={() => setShowModal(false)} aria-label="Close" className="inline-flex min-h-[44px] min-w-[44px] shrink-0 items-center justify-center rounded-[var(--av-radius-sm)] text-[var(--av-text-secondary)] transition-colors hover:bg-[var(--av-surface-2)] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)]"><X size={18} /></button>
            </div>
            <form id="budget-form" onSubmit={handleSubmit} className="min-h-0 flex-1 overflow-y-auto">
            <div className="p-6 space-y-4">
              <div>
                <label className="block text-sm font-medium text-[var(--av-text-secondary)] mb-1">Budget Name</label>
                <input
                  type="text"
                  required
                  value={form.name}
                  onChange={e => setForm({ ...form, name: e.target.value })}
                  className="w-full px-4 py-2 border border-[var(--av-border-strong)] rounded-lg focus:ring-2 focus:ring-blue-500 focus:border-[var(--av-primary)]"
                  placeholder="e.g., Marketing Budget 2025"
                />
              </div>

              <div className="grid grid-cols-2 gap-4">
                <div>
                  <label className="block text-sm font-medium text-[var(--av-text-secondary)] mb-1">Fiscal Year</label>
                  <select
                    value={form.fiscal_year}
                    onChange={e => setForm({ ...form, fiscal_year: Number(e.target.value) })}
                    className="w-full px-4 py-2 border border-[var(--av-border-strong)] rounded-lg focus:ring-2 focus:ring-blue-500"
                  >
                    {[2024, 2025, 2026, 2027, 2028].map(year => (
                      <option key={year} value={year}>{year}</option>
                    ))}
                  </select>
                </div>
                <div>
                  <label className="block text-sm font-medium text-[var(--av-text-secondary)] mb-1">Period</label>
                  <select
                    value={form.period_type}
                    onChange={e => setForm({ ...form, period_type: e.target.value as any })}
                    className="w-full px-4 py-2 border border-[var(--av-border-strong)] rounded-lg focus:ring-2 focus:ring-blue-500"
                  >
                    <option value="yearly">Yearly</option>
                    <option value="quarterly">Quarterly</option>
                    <option value="monthly">Monthly</option>
                  </select>
                </div>
              </div>

              <div>
                <label className="block text-sm font-medium text-[var(--av-text-secondary)] mb-1">Total Budget Amount</label>
                <input
                  type="number"
                  required
                  min="0"
                  value={form.total_amount}
                  onChange={e => setForm({ ...form, total_amount: Number(e.target.value) })}
                  className="w-full px-4 py-2 border border-[var(--av-border-strong)] rounded-lg focus:ring-2 focus:ring-blue-500"
                  placeholder="0.00"
                />
              </div>

              <div className="grid grid-cols-2 gap-4">
                <div>
                  <label className="block text-sm font-medium text-[var(--av-text-secondary)] mb-1">Department (Optional)</label>
                  <select
                    value={form.department_id}
                    onChange={e => setForm({ ...form, department_id: e.target.value })}
                    className="w-full px-4 py-2 border border-[var(--av-border-strong)] rounded-lg focus:ring-2 focus:ring-blue-500"
                  >
                    <option value="">No department</option>
                    {departments.map(d => (
                      <option key={d.id} value={d.id}>{d.name}</option>
                    ))}
                  </select>
                </div>
                <div>
                  <label className="block text-sm font-medium text-[var(--av-text-secondary)] mb-1">Cost Center (Optional)</label>
                  <select
                    value={form.cost_center_id}
                    onChange={e => setForm({ ...form, cost_center_id: e.target.value })}
                    className="w-full px-4 py-2 border border-[var(--av-border-strong)] rounded-lg focus:ring-2 focus:ring-blue-500"
                  >
                    <option value="">No cost center</option>
                    {costCenters.map(cc => (
                      <option key={cc.id} value={cc.id}>{cc.name} ({cc.code})</option>
                    ))}
                  </select>
                </div>
              </div>

            </div>
            </form>
            <div className="px-6 pb-6">
              <AvenizeActionFooter
                secondary={{ label: 'Cancel', onClick: () => setShowModal(false) }}
                primary={{ label: editingBudget ? 'Save Changes' : 'Create Budget', type: 'submit', form: 'budget-form' }}
              />
            </div>
          </div>
        </AvenizeOverlay>
      )}
    </div>
  )
}

// Summary Card Component
function SummaryCard({
  title,
  value,
  icon,
  color,
  subtitle
}: {
  title: string
  value: number
  icon: React.ReactNode
  color: 'blue' | 'neutral' | 'green'
  subtitle?: string
}) {
  const colorClasses = {
    blue: 'bg-[var(--av-primary-soft)] border-[var(--av-primary-soft)]',
    neutral: 'bg-[var(--av-primary-subtle)] border-[var(--av-border)]',
    green: 'bg-[var(--av-success-soft)] border-[var(--av-success-soft)]',
  }

  return (
    <div className={`p-4 rounded-xl border ${colorClasses[color]}`}>
      <div className="flex items-center justify-between">
        <div>
          <p className="text-sm text-[var(--av-text-muted)]">{title}</p>
          <p className="text-2xl font-bold mt-1">{formatCurrency(value, 'NGN')}</p>
          {subtitle && <p className="text-sm text-[var(--av-text-muted)] mt-1">{subtitle}</p>}
        </div>
        <div className="p-3 bg-[var(--av-surface-elevated)] rounded-lg shadow-sm">
          {icon}
        </div>
      </div>
    </div>
  )
}
