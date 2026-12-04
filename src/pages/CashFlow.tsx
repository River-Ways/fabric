import { formatCurrency as formatCurrencyI18n, formatDate } from '../lib/format'
import { useEffect, useState } from 'react'
import { fetchPaginatedCashflowEntries } from '../lib/executiveCashflow'
import { supabase } from '../lib/supabase'
import { useAuth } from '../lib/AuthContext'
import { TrendingUp, TrendingDown, DollarSign } from 'lucide-react'
import FeatureSuggestions from '../components/FeatureSuggestions'
import AvenizeState from '../components/AvenizeState'

type CashFlowEntry = {
  id: string
  description: string | null
  amount: number | string
  type: 'income' | 'expense'
  category: string | null
  date: string
  created_at: string
}

const parseCashAmount = (value: number | string | null | undefined): number | null => {
  if (typeof value === 'number') return Number.isFinite(value) ? value : null
  if (typeof value !== 'string') return null
  const normalized = value.trim().replace(/,/g, '')
  if (!/^-?(?:\d+(?:\.\d*)?|\.\d+)$/.test(normalized)) return null
  const parsed = Number(normalized)
  return Number.isFinite(parsed) ? parsed : null
}

export default function CashFlow() {
  const { staff, loading: authLoading } = useAuth()
  const [entries, setEntries] = useState<CashFlowEntry[]>([])
  const [loading, setLoading] = useState(true)
  const [loadError, setLoadError] = useState<string | null>(null)

  useEffect(() => {
    let active = true

    if (authLoading) {
      setLoading(true)
      return () => { active = false }
    }

    const businessId = staff?.business_id
    if (!businessId) {
      setEntries([])
      setLoadError('No active business workspace is available for this account.')
      setLoading(false)
      return () => { active = false }
    }

    setLoading(true)
    setLoadError(null)
    setEntries([])
    void fetchPaginatedCashflowEntries(async (from, to) => await supabase
      .from('cashflow_entries')
      .select('id, description, amount, type, category, date, created_at')
      .eq('business_id', businessId)
      .order('date', { ascending: false })
      .range(from, to))
      .then(data => {
        if (active) setEntries(data as CashFlowEntry[])
      })
      .catch(error => {
        if (!active) return
        console.error('Failed to load cashflow:', error)
        setLoadError(error instanceof Error ? error.message : 'Cash flow data could not be loaded.')
      })
      .finally(() => {
        if (active) setLoading(false)
      })

    return () => { active = false }
  }, [staff?.business_id, authLoading])

  const incomeAmounts = entries.filter(e => e.type === 'income').map(e => parseCashAmount(e.amount))
  const expenseAmounts = entries.filter(e => e.type === 'expense').map(e => parseCashAmount(e.amount))
  const totalIncome = incomeAmounts.every(value => value !== null)
    ? incomeAmounts.reduce<number>((sum, value) => sum + (value ?? 0), 0)
    : null
  const totalExpenses = expenseAmounts.every(value => value !== null)
    ? expenseAmounts.reduce<number>((sum, value) => sum + (value ?? 0), 0)
    : null
  const netFlow = totalIncome === null || totalExpenses === null ? null : totalIncome - totalExpenses
  const invalidAmountCount = entries.filter(entry => parseCashAmount(entry.amount) === null).length

  const formatCurrency = (value: number) => {
    if (Math.abs(value) >= 1000000) return `\u20a6${(value / 1000000).toFixed(1)}M`
    if (Math.abs(value) >= 1000) return `\u20a6${(value / 1000).toFixed(1)}K`
    return formatCurrencyI18n(value, 'NGN')
  }

  if (loading) return <AvenizeState kind="loading" title="Preparing cash flow" description="Bringing income and expenses together." />
  if (loadError) return <AvenizeState kind="error" title="Cash flow is unavailable" description={loadError} action={{ label: 'Try again', onClick: () => window.location.reload() }} />

  return (
    <div className="max-w-5xl">
      <h1 className="text-xl font-medium text-[var(--av-text)] mb-6">Cash Flow</h1>

      {invalidAmountCount > 0 && <div role="status" className="mb-4 rounded-xl border border-amber-500/30 bg-amber-500/10 px-4 py-3 text-sm text-[var(--av-text)]">{invalidAmountCount} transaction amount(s) could not be parsed. Affected totals are marked unavailable rather than reported as zero.</div>}
      {/* Summary Cards */}
      <div className="grid grid-cols-3 gap-4 mb-6">
        <div className="bg-[var(--av-surface-elevated)] rounded-2xl p-5 border border-[var(--av-border-strong)]/[0.06]">
          <div className="flex items-center gap-3 mb-2">
            <div className="w-10 h-10 rounded-xl bg-[var(--av-success-soft)] flex items-center justify-center">
              <TrendingUp size={20} className="text-[var(--av-success)]" />
            </div>
            <span className="text-sm text-[var(--av-text)]">Income</span>
          </div>
          <div className="text-2xl font-bold text-[var(--av-success)]">{totalIncome === null ? 'Unavailable' : formatCurrency(totalIncome)}</div>
        </div>

        <div className="bg-[var(--av-surface-elevated)] rounded-2xl p-5 border border-[var(--av-border-strong)]/[0.06]">
          <div className="flex items-center gap-3 mb-2">
            <div className="w-10 h-10 rounded-xl bg-[var(--av-danger-soft)] flex items-center justify-center">
              <TrendingDown size={20} className="text-[var(--av-danger)]" />
            </div>
            <span className="text-sm text-[var(--av-text)]">Expenses</span>
          </div>
          <div className="text-2xl font-bold text-[var(--av-danger)]">{totalExpenses === null ? 'Unavailable' : formatCurrency(totalExpenses)}</div>
        </div>

        <div className="bg-[var(--av-surface-elevated)] rounded-2xl p-5 border border-[var(--av-border-strong)]/[0.06]">
          <div className="flex items-center gap-3 mb-2">
            <div className="w-10 h-10 rounded-xl bg-[var(--av-primary-soft)] flex items-center justify-center">
              <DollarSign size={20} className="text-[var(--av-primary)]" />
            </div>
            <span className="text-sm text-[var(--av-text)]">Net Flow</span>
          </div>
          <div className={`text-2xl font-bold ${netFlow !== null && netFlow >= 0 ? 'text-[var(--av-success)]' : 'text-[var(--av-danger)]'}`}>
            {netFlow === null ? 'Unavailable' : `${netFlow >= 0 ? '+' : ''}${formatCurrency(netFlow)}`}
          </div>
        </div>
      </div>

      {/* Entries List */}
      <div className="bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border-strong)]/[0.06] overflow-hidden">
        <div className="px-4 py-3 border-b border-[var(--av-border-strong)]/[0.06]">
          <h2 className="font-semibold">Recent Transactions</h2>
        </div>
        {entries.length === 0 ? (
          <AvenizeState kind="first-use" title="No transactions yet" description="Record income and expenses to see your cash position here." />
        ) : (
          <div className="divide-y divide-black/[0.06]">
            {entries.map(entry => {
              const amount = parseCashAmount(entry.amount)
              return (
                <div key={entry.id} className="px-4 py-3 flex items-center justify-between">
                  <div>
                    <div className="font-medium text-sm">{entry.description || 'Cashflow entry'}</div>
                    <div className="text-xs text-[var(--av-text)]">{entry.category || 'Uncategorized'} • {formatDate(entry.date)}</div>
                  </div>
                  <div className={`font-semibold ${entry.type === 'income' ? 'text-[var(--av-success)]' : 'text-[var(--av-danger)]'}`}>
                    {amount === null ? 'Amount unavailable' : `${entry.type === 'income' ? '+' : '-'}${formatCurrency(amount)}`}
                  </div>
                </div>
              )
            })}
          </div>
        )}
      </div>

      <FeatureSuggestions suggestions={[
        { label: 'Finance', path: '/app/finance', description: 'View financial reports' },
        { label: 'Invoices', path: '/app/e-invoicing', description: 'Manage invoices' },
      ]} />
    </div>
  )
}
