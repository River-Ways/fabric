import { formatDate, formatNumber } from '../lib/format'
import { useState, useEffect } from 'react'
import {
  DollarSign, RefreshCw, TrendingUp, ArrowRightLeft, Calculator, Trash2,
  ChevronDown
} from 'lucide-react'
import { useAuth } from '../lib/AuthContext'
import { supabase } from '../lib/supabase'
import { isEffectiveExchangeRate } from '../lib/exchangeRateValidity'

interface ExchangeRate {
  id: string
  base_currency: string
  target_currency: string
  rate: number
  source: string
  effective_from: string
  effective_to?: string
  created_at: string
}

const CURRENCIES = [
  { code: 'NGN', name: 'Nigerian Naira', symbol: '₦', flag: '🇳🇬' },
  { code: 'USD', name: 'US Dollar', symbol: '$', flag: '🇺🇸' },
  { code: 'EUR', name: 'Euro', symbol: '€', flag: '🇪🇺' },
  { code: 'GBP', name: 'British Pound', symbol: '£', flag: '🇬🇧' },
  { code: 'CNY', name: 'Chinese Yuan', symbol: '¥', flag: '🇨🇳' },
  { code: 'JPY', name: 'Japanese Yen', symbol: '¥', flag: '🇯🇵' },
  { code: 'INR', name: 'Indian Rupee', symbol: '₹', flag: '🇮🇳' },
  { code: 'ZAR', name: 'South African Rand', symbol: 'R', flag: '🇿🇦' },
  { code: 'GHS', name: 'Ghanaian Cedi', symbol: '₵', flag: '🇬🇭' },
  { code: 'KES', name: 'Kenyan Shilling', symbol: 'KSh', flag: '🇰🇪' },
]

export default function CurrencyExchangePage() {
  const { staff } = useAuth()
  const isAdmin = staff?.role === 'owner' || staff?.role === 'admin'
  const [rates, setRates] = useState<ExchangeRate[]>([])
  const [loading, setLoading] = useState(true)
  const [ratesLoadError, setRatesLoadError] = useState(false)
  const [showAddModal, setShowAddModal] = useState(false)
  const [selectedBase, setSelectedBase] = useState('USD')
  
  // Converter state
  const [amount, setAmount] = useState(1000)
  const [fromCurrency, setFromCurrency] = useState('USD')
  const [toCurrency, setToCurrency] = useState('NGN')
  const [convertedAmount, setConvertedAmount] = useState<number | null>(null)

  // Form state
  const [newRate, setNewRate] = useState({
    base_currency: 'USD',
    target_currency: 'NGN',
    rate: 0,
    source: 'manual',
  })

  useEffect(() => {
    loadRates()
  }, [staff?.business_id])

  async function loadRates() {
    if (!staff?.business_id) {
      // A missing business context must not leave a spinner running or retain
      // another business's rates after a workspace switch.
      setRates([])
      setConvertedAmount(null)
      setRatesLoadError(false)
      setLoading(false)
      return
    }
    setLoading(true)
    // Never show the previous business's snapshot or converted value while the next one loads.
    setRates([])
    setConvertedAmount(null)

    try {
      const { data, error } = await supabase
        .from('exchange_rates')
        .select('*')
        .order('base_currency')
        .order('target_currency')

      if (error) throw error
      setRates(data || [])
      setRatesLoadError(false)
    } catch (e) {
      // Do not keep displaying or applying a stale snapshot after a failed refresh.
      setRates([])
      setConvertedAmount(null)
      setRatesLoadError(true)
      console.error('Failed to load rates:', e)
    } finally {
      setLoading(false)
    }
  }

  // Auto-calculate conversion
  useEffect(() => {
    calculateConversion()
  }, [amount, fromCurrency, toCurrency, rates])

  function calculateConversion() {
    if (fromCurrency === toCurrency) {
      setConvertedAmount(amount)
      return
    }

    const asOf = new Date().toISOString().slice(0, 10)
    const rate = rates.find(r =>
      r.base_currency === fromCurrency && r.target_currency === toCurrency && isEffectiveExchangeRate(r, asOf)
    )

    if (rate) {
      setConvertedAmount(amount * Number(rate.rate))
    } else {
      // Try inverse
      const inverseRate = rates.find(r =>
        r.base_currency === toCurrency && r.target_currency === fromCurrency && isEffectiveExchangeRate(r, asOf)
      )
      if (inverseRate) {
        setConvertedAmount(amount / Number(inverseRate.rate))
      } else {
        setConvertedAmount(null)
      }
    }
  }

  async function handleAddRate() {
    if (!staff?.business_id) return
    if (!Number.isFinite(newRate.rate) || newRate.rate <= 0) {
      alert('Enter an exchange rate greater than zero.')
      return
    }
    if (newRate.base_currency === newRate.target_currency) {
      alert('Choose two different currencies for an exchange rate.')
      return
    }

    try {
      const { error } = await supabase
        .from('exchange_rates')
        .insert({
          base_currency: newRate.base_currency,
          target_currency: newRate.target_currency,
          rate: newRate.rate,
          source: newRate.source,
          effective_from: new Date().toISOString().split('T')[0],
        })

      if (error) throw error

      setShowAddModal(false)
      setNewRate({ base_currency: 'USD', target_currency: 'NGN', rate: 0, source: 'manual' })
      loadRates()
    } catch (e) {
      console.error('Failed to add rate:', e)
      alert('That exchange rate could not be saved — please try again.')
    }
  }

  async function handleDeleteRate(id: string) {
    if (!confirm('Delete this exchange rate?')) return

    const { error } = await supabase.from('exchange_rates').delete().eq('id', id)
    if (error) {
      console.error('Failed to delete rate:', error)
      alert('That rate could not be deleted — please try again.')
      return
    }
    loadRates()
  }

  function swapCurrencies() {
    setFromCurrency(toCurrency)
    setToCurrency(fromCurrency)
  }

  
  const toCurrencyData = CURRENCIES.find(c => c.code === toCurrency)

  // Group rates by base currency
  const groupedRates = rates.filter(rate => isEffectiveExchangeRate(rate)).reduce((acc, rate) => {
    if (!acc[rate.base_currency]) {
      acc[rate.base_currency] = []
    }
    acc[rate.base_currency].push(rate)
    return acc
  }, {} as Record<string, ExchangeRate[]>)

  return (
    <div className="max-w-5xl mx-auto pb-20">
      {/* Header */}
      <div className="flex items-center justify-between mb-6">
        <div className="flex items-center gap-3">
          <div className="w-12 h-12 rounded-xl bg-[var(--av-success)] flex items-center justify-center">
            <DollarSign size={24} className="text-white" />
          </div>
          <div>
            <h1 className="text-2xl font-bold text-[var(--av-text)]">Currency Exchange</h1>
            <p className="text-sm text-[var(--av-text)]">Manage exchange rates and convert currencies</p>
          </div>
        </div>
        {isAdmin && (
          <button
            onClick={() => setShowAddModal(true)}
            className="flex items-center gap-2 px-4 py-2 rounded-lg bg-[var(--av-primary, #4285F4)] text-white text-sm"
          >
            <TrendingUp size={16} />
            Add Rate
          </button>
        )}
      </div>

      {/* Currency Converter */}
      <div className="bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] p-6 mb-6">
        <h2 className="font-semibold mb-4 flex items-center gap-2">
          <Calculator size={18} />
          Currency Converter
        </h2>

        <div className="grid md:grid-cols-3 gap-6">
          {/* From */}
          <div>
            <label className="block text-sm font-medium text-[var(--av-text)] mb-2">From</label>
            <div className="relative">
              <select
                value={fromCurrency}
                onChange={(e) => setFromCurrency(e.target.value)}
                className="w-full px-4 py-3 rounded-xl border border-[var(--av-border)] appearance-none"
              >
                {CURRENCIES.map(c => (
                  <option key={c.code} value={c.code}>{c.flag} {c.code} - {c.name}</option>
                ))}
              </select>
              <ChevronDown size={16} className="absolute right-3 top-1/2 -translate-y-1/2 text-[var(--av-text)] pointer-events-none" />
            </div>
            <input
              type="number"
              value={amount}
              onChange={(e) => setAmount(Number(e.target.value))}
              className="w-full mt-2 px-4 py-3 rounded-xl border border-[var(--av-border)] text-2xl font-bold"
              placeholder="0.00"
            />
          </div>

          {/* Swap Button */}
          <div className="flex items-center justify-center">
            <button
              onClick={swapCurrencies}
              className="w-12 h-12 rounded-full bg-[var(--av-primary, #4285F4)] text-white flex items-center justify-center hover:scale-110 transition"
            >
              <ArrowRightLeft size={20} />
            </button>
          </div>

          {/* To */}
          <div>
            <label className="block text-sm font-medium text-[var(--av-text)] mb-2">To</label>
            <div className="relative">
              <select
                value={toCurrency}
                onChange={(e) => setToCurrency(e.target.value)}
                className="w-full px-4 py-3 rounded-xl border border-[var(--av-border)] appearance-none"
              >
                {CURRENCIES.map(c => (
                  <option key={c.code} value={c.code}>{c.flag} {c.code} - {c.name}</option>
                ))}
              </select>
              <ChevronDown size={16} className="absolute right-3 top-1/2 -translate-y-1/2 text-[var(--av-text)] pointer-events-none" />
            </div>
            <div className="mt-2 px-4 py-3 rounded-xl border border-[var(--av-border)] text-2xl font-bold bg-[var(--av-surface-2)]">
              {convertedAmount !== null ? (
                <span className="text-emerald-600">
                  {toCurrencyData?.symbol}{formatNumber(convertedAmount, { minimumFractionDigits: 2, maximumFractionDigits: 2 })}
                </span>
              ) : (
                <span className="text-[var(--av-text)]">Rate not available</span>
              )}
            </div>
          </div>
        </div>

        {/* Current Rate */}
        {convertedAmount !== null && rates.find(r => r.base_currency === fromCurrency && r.target_currency === toCurrency && isEffectiveExchangeRate(r)) && (
          <div className="mt-4 p-3 bg-[var(--av-surface-2)] rounded-lg text-sm text-[var(--av-text)]">
            1 {fromCurrency} = {rates.find(r => r.base_currency === fromCurrency && r.target_currency === toCurrency && isEffectiveExchangeRate(r))?.rate} {toCurrency}
          </div>
        )}
      </div>

      {/* Exchange Rates Table */}
      {ratesLoadError && (
        <div role="alert" className="mb-4 rounded-xl border border-red-200 bg-red-50 p-4 text-sm text-red-800">
          Exchange rates could not be loaded. Check your connection and try again; no conversion rate has been assumed.
          <button type="button" onClick={() => void loadRates()} className="ml-2 underline font-medium">Retry</button>
        </div>
      )}
      <div className="bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] overflow-hidden">
        <div className="p-4 border-b border-[var(--av-border)]">
          <h2 className="font-semibold">Current Exchange Rates</h2>
          <p className="text-sm text-[var(--av-text)]">Base currency: {selectedBase}</p>
        </div>

        {/* Currency Tabs */}
        <div className="flex overflow-x-auto border-b border-[var(--av-border)]">
          {Object.keys(groupedRates).map(currency => (
            <button
              key={currency}
              onClick={() => setSelectedBase(currency)}
              className={`px-4 py-3 text-sm font-medium whitespace-nowrap border-b-2 ${
                selectedBase === currency 
                  ? 'border-[var(--av-primary, #4285F4)] text-[var(--av-primary, #4285F4)]' 
                  : 'border-transparent text-[var(--av-text)] hover:text-[var(--av-text-secondary)]'
              }`}
            >
              {currency}
            </button>
          ))}
        </div>

        {loading ? (
          <div className="p-12 text-center text-[var(--av-text)]">
            <RefreshCw size={24} className="mx-auto animate-spin mb-2" />
            Loading rates...
          </div>
        ) : !groupedRates[selectedBase] || groupedRates[selectedBase].length === 0 ? (
          <div className="p-12 text-center text-[var(--av-text)]">
            <DollarSign size={32} className="mx-auto mb-2" />
            <p>No rates configured for {selectedBase}</p>
          </div>
        ) : (
          <div className="divide-y divide-black/[0.06]">
            {groupedRates[selectedBase].map(rate => {
              const targetData = CURRENCIES.find(c => c.code === rate.target_currency)
              return (
                <div key={rate.id} className="p-4 flex items-center justify-between hover:bg-[var(--av-surface-2)]">
                  <div className="flex items-center gap-3">
                    <div className="w-10 h-10 rounded-lg bg-[var(--av-surface-2)] flex items-center justify-center text-lg">
                      {targetData?.flag || '💱'}
                    </div>
                    <div>
                      <div className="font-medium">
                        {rate.target_currency}
                        <span className="text-[var(--av-text)] ml-2">{targetData?.name}</span>
                      </div>
                      <div className="text-xs text-[var(--av-text)]">
                        Updated {formatDate(new Date(rate.created_at))}
                        {rate.source !== 'manual' && ` • Source: ${rate.source}`}
                      </div>
                    </div>
                  </div>
                  <div className="flex items-center gap-4">
                    <div className="text-right">
                      <div className="text-xl font-bold">{Number(rate.rate).toFixed(4)}</div>
                      <div className="text-xs text-[var(--av-text)]">1 {rate.base_currency}</div>
                    </div>
                    {isAdmin && (
                      <button
                        onClick={() => handleDeleteRate(rate.id)}
                        className="p-2 rounded-lg hover:bg-[var(--av-danger-soft)] text-[var(--av-danger)]"
                      >
                        <Trash2 size={16} />
                      </button>
                    )}
                  </div>
                </div>
              )
            })}
          </div>
        )}
      </div>

      {/* Add Rate Modal */}
      {showAddModal && (
        <div className="fixed inset-0 z-50 bg-[var(--av-surface-2)] flex items-center justify-center p-4">
          <div className="bg-[var(--av-surface-elevated)] rounded-2xl shadow-2xl w-full max-w-md">
            <div className="p-6 border-b border-[var(--av-border)]">
              <h2 className="text-lg font-bold">Add Exchange Rate</h2>
            </div>
            <div className="p-6 space-y-4">
              <div>
                <label className="block text-sm font-medium mb-2">Base Currency</label>
                <select
                  value={newRate.base_currency}
                  onChange={(e) => setNewRate({ ...newRate, base_currency: e.target.value })}
                  className="w-full px-4 py-3 rounded-xl border border-[var(--av-border)]"
                >
                  {CURRENCIES.map(c => (
                    <option key={c.code} value={c.code}>{c.code}</option>
                  ))}
                </select>
              </div>
              <div>
                <label className="block text-sm font-medium mb-2">Target Currency</label>
                <select
                  value={newRate.target_currency}
                  onChange={(e) => setNewRate({ ...newRate, target_currency: e.target.value })}
                  className="w-full px-4 py-3 rounded-xl border border-[var(--av-border)]"
                >
                  {CURRENCIES.map(c => (
                    <option key={c.code} value={c.code}>{c.code}</option>
                  ))}
                </select>
              </div>
              <div>
                <label className="block text-sm font-medium mb-2">Exchange Rate</label>
                <input
                  type="number"
                  min="0.00000001"
                  step="0.0001"
                  value={newRate.rate || ''}
                  onChange={(e) => setNewRate({ ...newRate, rate: Number(e.target.value) })}
                  className="w-full px-4 py-3 rounded-xl border border-[var(--av-border)]"
                  placeholder="e.g., 1550.00"
                />
                <p className="text-xs text-[var(--av-text)] mt-1">
                  1 {newRate.base_currency} = {newRate.rate || '?'} {newRate.target_currency}
                </p>
              </div>
              <div>
                <label className="block text-sm font-medium mb-2">Source</label>
                <select
                  value={newRate.source}
                  onChange={(e) => setNewRate({ ...newRate, source: e.target.value })}
                  className="w-full px-4 py-3 rounded-xl border border-[var(--av-border)]"
                >
                  <option value="manual">Manual</option>
                  <option value="cbn">Central Bank</option>
                  <option value="xe.com">XE.com</option>
                  <option value="openexchangerates">Open Exchange Rates</option>
                </select>
              </div>
            </div>
            <div className="p-6 border-t border-[var(--av-border)] flex gap-3">
              <button
                onClick={() => setShowAddModal(false)}
                className="flex-1 px-4 py-3 rounded-xl border border-[var(--av-border)] font-medium"
              >
                Cancel
              </button>
              <button
                onClick={handleAddRate}
                disabled={!newRate.rate}
                className="flex-1 px-4 py-3 rounded-xl bg-[var(--av-primary, #4285F4)] text-white font-medium disabled:opacity-50"
              >
                Save Rate
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  )
}
