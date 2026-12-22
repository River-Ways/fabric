import { formatCurrency as formatCurrencyI18n, formatDate } from '../lib/format'
import { useEffect, useState } from 'react'
import { supabase } from '../lib/supabase'
import { useAuth } from '../lib/AuthContext'
import { TrendingUp, TrendingDown, DollarSign } from 'lucide-react'
import FeatureSuggestions from '../components/FeatureSuggestions'
import AvenizeState from '../components/AvenizeState'

// `direction` is the ledger vocabulary (`in` / `out`). The page used to read a
// `type` column ('income' / 'expense') that the table never had, so every total
// was zero even when rows existed.
type CashFlowEntry = {
  id: string
  description: string
  amount: number
  direction: 'in' | 'out'
  category: string
  date: string
  source?: string
}

type CashFlowRow = {
  entry_id: string
  entry_date: string
  direction: string | null
  amount: number | string | null
  description: string | null
  category: string | null
  source: string | null
}

function normaliseRow(row: CashFlowRow): CashFlowEntry {
  return {
    id: row.entry_id,
    description: row.description || 'Cash movement',
    amount: Number(row.amount ?? 0),
    direction: row.direction === 'out' ? 'out' : 'in',
    category: row.category || row.source || 'uncategorised',
    date: row.entry_date,
    source: row.source || undefined,
  }
}

export default function CashFlow() {
  const { staff } = useAuth()
  const [entries, setEntries] = useState<CashFlowEntry[]>([])
  const [loading, setLoading] = useState(true)
  const [loadError, setLoadError] = useState<string | null>(null)

  useEffect(() => {
    const loadData = async () => {
      if (!staff?.business_id) {
        setLoading(false)
        return
      }

      setLoading(true)
      setLoadError(null)
      try {
        // Composed server-side from the canonical money records (payments in,
        // approved expense claims out) plus manual cashflow entries. Reading the
        // `cashflow` table alone showed nothing, because Finance records money in
        // its own tables.
        const { data, error } = await supabase.rpc('business_cashflow', {
          p_business_id: staff.business_id,
        })

        if (error) throw error
        setEntries(((data || []) as CashFlowRow[]).map(normaliseRow))
      } catch (error) {
        console.error('Failed to load cashflow:', error)
        setLoadError(error instanceof Error ? error.message : 'Cash flow data could not be loaded.')
      } finally {
        setLoading(false)
      }
    }
    loadData()
  }, [staff?.business_id])

  const totalIncome = entries.filter(e => e.direction === 'in').reduce((sum, e) => sum + (e.amount || 0), 0)
  const totalExpenses = entries.filter(e => e.direction === 'out').reduce((sum, e) => sum + (e.amount || 0), 0)
  const netFlow = totalIncome - totalExpenses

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

      {/* Summary Cards */}
      <div className="grid grid-cols-3 gap-4 mb-6">
        <div className="bg-[var(--av-surface-elevated)] rounded-2xl p-5 border border-[var(--av-border-strong)]/[0.06]">
          <div className="flex items-center gap-3 mb-2">
            <div className="w-10 h-10 rounded-xl bg-[var(--av-success-soft)] flex items-center justify-center">
              <TrendingUp size={20} className="text-[var(--av-success)]" />
            </div>
            <span className="text-sm text-[var(--av-text)]">Income</span>
          </div>
          <div className="text-2xl font-bold text-[var(--av-success)]">{formatCurrency(totalIncome)}</div>
        </div>

        <div className="bg-[var(--av-surface-elevated)] rounded-2xl p-5 border border-[var(--av-border-strong)]/[0.06]">
          <div className="flex items-center gap-3 mb-2">
            <div className="w-10 h-10 rounded-xl bg-[var(--av-danger-soft)] flex items-center justify-center">
              <TrendingDown size={20} className="text-[var(--av-danger)]" />
            </div>
            <span className="text-sm text-[var(--av-text)]">Expenses</span>
          </div>
          <div className="text-2xl font-bold text-[var(--av-danger)]">{formatCurrency(totalExpenses)}</div>
        </div>

        <div className="bg-[var(--av-surface-elevated)] rounded-2xl p-5 border border-[var(--av-border-strong)]/[0.06]">
          <div className="flex items-center gap-3 mb-2">
            <div className="w-10 h-10 rounded-xl bg-[var(--av-primary-soft)] flex items-center justify-center">
              <DollarSign size={20} className="text-[var(--av-primary)]" />
            </div>
            <span className="text-sm text-[var(--av-text)]">Net Flow</span>
          </div>
          <div className={`text-2xl font-bold ${netFlow >= 0 ? 'text-[var(--av-success)]' : 'text-[var(--av-danger)]'}`}>
            {netFlow >= 0 ? '+' : ''}{formatCurrency(netFlow)}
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
            {entries.map(entry => (
              <div key={entry.id} className="px-4 py-3 flex items-center justify-between">
                <div>
                  <div className="font-medium text-sm">{entry.description}</div>
                  <div className="text-xs text-[var(--av-text)]">{entry.category} • {formatDate(entry.date)}</div>
                </div>
                <div className={`font-semibold ${entry.direction === 'in' ? 'text-[var(--av-success)]' : 'text-[var(--av-danger)]'}`}>
                  {entry.direction === 'in' ? '+' : '-'}{formatCurrency(entry.amount)}
                </div>
              </div>
            ))}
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
