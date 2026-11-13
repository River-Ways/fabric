import { formatCurrency as formatCurrencyI18n, formatDate } from '../lib/format'
import { useEffect, useRef, useState } from 'react'
import { supabase } from '../lib/supabase'
import { useBusiness } from '../lib/BusinessContext'
import { TrendingUp, TrendingDown, DollarSign } from 'lucide-react'
import FeatureSuggestions from '../components/FeatureSuggestions'
import AvenizeState from '../components/AvenizeState'

type CashFlowEntry = {
  id: string
  description: string
  amount: number
  type: 'income' | 'expense'
  category: string
  date: string
  created_at: string
}

export default function CashFlow() {
  const { activeBusinessId, loading: businessLoading } = useBusiness()
  const businessId = activeBusinessId
  const requestId = useRef(0)
  const [entries, setEntries] = useState<CashFlowEntry[]>([])
  const [loading, setLoading] = useState(true)
  const [loadError, setLoadError] = useState<string | null>(null)

  useEffect(() => {
    const request = ++requestId.current
    setEntries([])
    if (businessLoading) {
      setLoading(true)
      setLoadError(null)
      return () => { requestId.current++ }
    }
    if (!businessId) {
      setLoading(false)
      setLoadError('Choose a verified business workspace to view cash flow.')
      return () => { requestId.current++ }
    }

    const loadData = async () => {
      setLoading(true)
      setLoadError(null)
      try {
        const { data, error } = await supabase
          .from('cashflow')
          .select('*')
          .eq('business_id', businessId)
          .order('date', { ascending: false })

        if (error) throw error
        if (request === requestId.current) setEntries(data || [])
      } catch (error) {
        if (request !== requestId.current) return
        console.error('Failed to load cashflow:', error)
        setLoadError(error instanceof Error ? error.message : 'Cash flow data could not be loaded.')
      } finally {
        if (request === requestId.current) setLoading(false)
      }
    }
    void loadData()
    return () => { requestId.current++ }
  }, [businessId, businessLoading])

  const totalIncome = entries.filter(e => e.type === 'income').reduce((sum, e) => sum + (e.amount || 0), 0)
  const totalExpenses = entries.filter(e => e.type === 'expense').reduce((sum, e) => sum + (e.amount || 0), 0)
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
                <div className={`font-semibold ${entry.type === 'income' ? 'text-[var(--av-success)]' : 'text-[var(--av-danger)]'}`}>
                  {entry.type === 'income' ? '+' : '-'}{formatCurrency(entry.amount)}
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
