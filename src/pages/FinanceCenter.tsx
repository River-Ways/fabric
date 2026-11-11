import { formatCurrency, formatDate, formatCompactCurrency } from '../lib/format'
import { AvenizeSegmentedControl } from '../components/AvenizeSegmentedControl'
import { AvenizePageHeader } from '../components/AvenizePageHeader'
import { useState, useEffect } from 'react'
import { supabase } from '../lib/supabase'
import { useBusiness } from '../lib/BusinessContext'
import { useToast } from '../components/Toast'
import AvenizeState from '../components/AvenizeState'
import {
  Building2, CreditCard, FileText, Plus, Loader2,
  TrendingUp, TrendingDown, ArrowRight, Receipt, Banknote, CheckCircle2
} from 'lucide-react'

type FinanceTab = 'overview' | 'banking' | 'vat' | 'wht' | 'debtors' | 'creditors'

export default function FinanceCenter() {
  const { activeBusinessId, accessibleBusinesses, loading: businessLoading } = useBusiness()
  const businessId = activeBusinessId ?? undefined
  const canAccessFinance = Boolean(businessId && accessibleBusinesses.some(item => item.business_id === businessId && ['owner', 'admin', 'manager'].includes(item.access_role)))
  const [activeTab, setActiveTab] = useState<FinanceTab>('overview')
  

  const tabs = [
    { id: 'overview', label: 'Overview', icon: TrendingUp },
    { id: 'banking', label: 'Banking', icon: Banknote },
    { id: 'vat', label: 'VAT', icon: FileText },
    { id: 'wht', label: 'WHT', icon: Receipt },
    { id: 'debtors', label: 'Debtors', icon: TrendingDown },
    { id: 'creditors', label: 'Creditors', icon: ArrowRight },
  ]

  if (businessLoading) {
    return <AvenizeState kind="loading" title="Checking business access" description="Confirming the active subsidiary before loading finance records." />
  }
  if (!businessId) {
    return <AvenizeState kind="empty" title="Choose a business workspace" description="Select an active business to view its finance records." />
  }
  if (!canAccessFinance) {
    return <AvenizeState kind="empty" title="Finance access is restricted" description="Bank accounts, tax records, receivables and payables are visible only to active business owners, admins and managers." />
  }

  return (
    <div className="pb-20" data-avenize-surface="finance" data-avenize-perspective="see-understand-decide-act-learn-improve">
      <AvenizePageHeader title="Finance Center" description="Tax, Banking & Receivables" />

      <AvenizeSegmentedControl label="Finance sections" items={tabs} value={activeTab} onChange={(value) => setActiveTab(value as FinanceTab)} className="mb-6" />

      {activeTab === 'overview' && <OverviewTab key={businessId ?? 'no-business'} businessId={businessId} />}
      {activeTab === 'banking' && <BankingTab key={businessId ?? 'no-business'} businessId={businessId} />}
      {activeTab === 'vat' && <VATTab key={businessId ?? 'no-business'} businessId={businessId} />}
      {activeTab === 'wht' && <WHTTab key={businessId ?? 'no-business'} businessId={businessId} />}
      {activeTab === 'debtors' && <DebtorsTab key={businessId ?? 'no-business'} businessId={businessId} />}
      {activeTab === 'creditors' && <CreditorsTab key={businessId ?? 'no-business'} businessId={businessId} />}
    </div>
  )
}

// Overview Tab
function OverviewTab({ businessId }: { businessId?: string }) {
  const [stats, setStats] = useState<any>({
    totalDebtors: 0,
    totalCreditors: 0,
    pendingVAT: 0,
    pendingWHT: 0,
    bankBalance: 0,
  })
  const [loading, setLoading] = useState(true)
  const [loadError, setLoadError] = useState<string | null>(null)

  useEffect(() => {
    if (businessId) void loadStats()
    else {
      setLoadError('Choose a business workspace to view the finance overview.')
      setLoading(false)
    }
  }, [businessId])

  async function loadStats() {
    setLoading(true)
    setLoadError(null)
    try {
      const [debtorsRes, creditorsRes, vatRes, bankRes] = await Promise.all([
        supabase.from('debtors').select('outstanding_amount', { count: 'exact' }).eq('business_id', businessId),
        supabase.from('creditors').select('outstanding_amount', { count: 'exact' }).eq('business_id', businessId),
        supabase.from('vat_records').select('vat_amount', { count: 'exact' }).eq('business_id', businessId).eq('status', 'pending'),
        supabase.from('bank_accounts').select('balance').eq('business_id', businessId),
      ])
      if (debtorsRes.error || creditorsRes.error || vatRes.error || bankRes.error) throw (debtorsRes.error || creditorsRes.error || vatRes.error || bankRes.error)
      setStats({
        totalDebtors: debtorsRes.data?.reduce((sum, d) => sum + (d.outstanding_amount || 0), 0) || 0,
        totalCreditors: creditorsRes.data?.reduce((sum, c) => sum + (c.outstanding_amount || 0), 0) || 0,
        pendingVAT: vatRes.data?.reduce((sum, v) => sum + (v.vat_amount || 0), 0) || 0,
        bankBalance: bankRes.data?.reduce((sum, b) => sum + (b.balance || 0), 0) || 0,
      })
    } catch (err) {
      console.error(err)
      setLoadError('Finance data could not be loaded. Figures are unavailable until the source is reachable.')
    }
    setLoading(false)
  }

  if (loading) return <AvenizeState kind="loading" title="Preparing finance" description="Bringing together the numbers that matter to your business." />
  if (loadError) return <AvenizeState kind="error" title="Finance is unavailable" description={loadError} action={{ label: 'Try again', onClick: loadStats }} />

  return (
    <div>
      <div className="grid grid-cols-2 md:grid-cols-4 gap-4">
        <div className="av-visual-card av-visual-card--signal bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] p-4">
          <div className="flex items-center gap-3 mb-2">
            <div className="w-10 h-10 rounded-xl bg-[var(--av-danger-soft)]/10 flex items-center justify-center">
              <TrendingDown size={20} className="text-[var(--av-danger)]" />
            </div>
            <div>
              <div className="text-2xl font-bold">{formatCompactCurrency(stats.totalDebtors)}</div>
              <div className="text-xs text-[var(--av-text)]">Debtors (Receivable)</div>
            </div>
          </div>
        </div>
        <div className="av-visual-card av-visual-card--signal bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] p-4">
          <div className="flex items-center gap-3 mb-2">
            <div className="w-10 h-10 rounded-xl bg-[var(--av-warning-soft)]/10 flex items-center justify-center">
              <TrendingUp size={20} className="text-[var(--av-warning)]" />
            </div>
            <div>
              <div className="text-2xl font-bold">{formatCompactCurrency(stats.totalCreditors)}</div>
              <div className="text-xs text-[var(--av-text)]">Creditors (Payable)</div>
            </div>
          </div>
        </div>
        <div className="av-visual-card av-visual-card--signal bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] p-4">
          <div className="flex items-center gap-3 mb-2">
            <div className="w-10 h-10 rounded-xl bg-[var(--av-primary-soft)]/10 flex items-center justify-center">
              <FileText size={20} className="text-[var(--av-primary)]500" />
            </div>
            <div>
              <div className="text-2xl font-bold">{formatCompactCurrency(stats.pendingVAT)}</div>
              <div className="text-xs text-[var(--av-text)]">Pending VAT</div>
            </div>
          </div>
        </div>
        <div className="av-visual-card av-visual-card--signal bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] p-4">
          <div className="flex items-center gap-3 mb-2">
            <div className="w-10 h-10 rounded-xl bg-[var(--av-success-soft)]/10 flex items-center justify-center">
              <Banknote size={20} className="text-[var(--av-success)]" />
            </div>
            <div>
              <div className="text-2xl font-bold">{formatCompactCurrency(stats.bankBalance)}</div>
              <div className="text-xs text-[var(--av-text)]">Bank Balance</div>
            </div>
          </div>
        </div>
      </div>

      {/* Net Position */}
      <div className="av-visual-card av-visual-card--signal mt-6 bg-[var(--av-primary)] rounded-2xl p-6 text-white">
        <p className="text-sm opacity-80 mb-2">Net Working Capital</p>
        <h2 className="text-3xl font-bold">{formatCompactCurrency(stats.totalDebtors - stats.totalCreditors)}</h2>
        <p className="text-sm opacity-80 mt-2">Debtors - Creditors</p>
      </div>
    </div>
  )
}

// Banking Tab
function BankingTab({ businessId }: { businessId?: string }) {
  const [accounts, setAccounts] = useState<any[]>([])
  const [loading, setLoading] = useState(true)
  const [loadError, setLoadError] = useState<string | null>(null)
  const [showForm, setShowForm] = useState(false)
  const { showToast } = useToast()

  const [form, setForm] = useState({
    bank_name: '',
    account_name: '',
    account_number: '',
    account_type: 'current',
    balance: '',
  })

  useEffect(() => {
    void loadAccounts()
  }, [businessId])

  async function loadAccounts() {
    if (!businessId) {
      setLoadError('Choose a business workspace to view bank accounts.')
      setLoading(false)
      return
    }
    setLoading(true)
    setLoadError(null)
    try {
      const { data, error } = await supabase.from('bank_accounts').select('*').eq('business_id', businessId).order('created_at', { ascending: false })
      if (error) throw error
      setAccounts(data ?? [])
    } catch (error) {
      console.error('Bank accounts could not be loaded:', error)
      setLoadError('Bank account data could not be loaded. Existing balances have been preserved.')
    } finally {
      setLoading(false)
    }
  }

  async function handleSubmit(e: React.FormEvent) {
    e.preventDefault()
    if (!businessId) return
    // The server creates the bank account and its linked chart-of-accounts
    // entry in one transaction; account numbers never enter the general ledger.
    const { error } = await supabase.rpc('create_bank_account', {
      p_business_id: businessId,
      p_account_name: form.account_name,
      p_bank_name: form.bank_name,
      p_account_number: form.account_number,
      p_account_type: form.account_type || 'current',
      p_balance: parseFloat(form.balance) || 0,
    })
    if (error) { showToast(error.message, 'error'); return }
    showToast('Bank account added!', 'success')
    setShowForm(false)
    await loadAccounts()
  }

  if (loading) return <AvenizeState kind="loading" title="Loading bank accounts" description="Checking bank account balances and details." />
  if (loadError) return <AvenizeState kind="error" title="Bank accounts unavailable" description={loadError} action={{ label: 'Try again', onClick: () => void loadAccounts() }} />

  const totalBalance = accounts.reduce((sum, a) => sum + (a.balance || 0), 0)

  return (
    <div>
      {/* Total Balance */}
      <div className="av-visual-card av-visual-card--signal rounded-2xl p-6 mb-6">
        <p className="text-sm opacity-80">Total Bank Balance</p>
        <h2 className="text-3xl font-bold">{formatCurrency(totalBalance, 'NGN')}</h2>
      </div>

      <div className="flex justify-between items-center mb-4">
        <h2 className="font-medium">Bank Accounts</h2>
        <button onClick={() => setShowForm(!showForm)} className="flex items-center gap-2 px-4 py-2 rounded-xl bg-[var(--av-primary)] text-white text-sm">
          <Plus size={16} /> Add Account
        </button>
      </div>

      {showForm && (
        <form onSubmit={handleSubmit} className="bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] p-4 mb-4 space-y-3">
          <input type="text" placeholder="Bank Name" value={form.bank_name} onChange={(e) => setForm({ ...form, bank_name: e.target.value })} className="w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm" required />
          <input type="text" placeholder="Account Name" value={form.account_name} onChange={(e) => setForm({ ...form, account_name: e.target.value })} className="w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm" required />
          <input type="text" placeholder="Account Number" value={form.account_number} onChange={(e) => setForm({ ...form, account_number: e.target.value })} className="w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm" required />
          <select value={form.account_type} onChange={(e) => setForm({ ...form, account_type: e.target.value })} className="w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm">
            <option value="current">Current</option>
            <option value="savings">Savings</option>
            <option value="domiciliary">Domiciliary</option>
          </select>
          <input type="number" placeholder="Current Balance (₦)" value={form.balance} onChange={(e) => setForm({ ...form, balance: e.target.value })} className="w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm" />
          <button type="submit" className="w-full py-2 rounded-lg bg-[var(--av-primary)] text-white">Add Account</button>
        </form>
      )}

      {loading ? (
        <div className="flex justify-center py-8"><Loader2 className="animate-spin text-[var(--av-text)]" /></div>
      ) : accounts.length === 0 ? (
        <div className="text-center py-12 bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)]">
          <Banknote size={48} className="mx-auto text-[var(--av-text)]/50 mb-3" />
          <p className="text-[var(--av-text)]">No bank accounts added</p>
        </div>
      ) : (
        <div className="space-y-3">
          {accounts.map((account) => (
            <div key={account.id} className="bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] p-4 flex items-center justify-between">
              <div className="flex items-center gap-3">
                <div className="w-12 h-12 rounded-xl bg-[var(--av-primary-soft)]/10 flex items-center justify-center">
                  <Building2 size={24} className="text-[var(--av-primary)]500" />
                </div>
                <div>
                  <h3 className="font-medium">{account.bank_name}</h3>
                  <p className="text-sm text-[var(--av-text)]">{account.account_name} - {account.account_number}</p>
                </div>
              </div>
              <div className="text-right">
                <p className="font-semibold">{formatCurrency(account.balance, 'NGN')}</p>
                <span className="text-xs bg-[var(--av-surface-2)] px-2 py-0.5 rounded capitalize">{account.account_type}</span>
              </div>
            </div>
          ))}
        </div>
      )}
    </div>
  )
}

// VAT Tab
function VATTab({ businessId }: { businessId?: string }) {
  const [records, setRecords] = useState<any[]>([])
  const [loading, setLoading] = useState(true)
  const [loadError, setLoadError] = useState<string | null>(null)
  const [showForm, setShowForm] = useState(false)
  const { showToast } = useToast()

  const [form, setForm] = useState({
    record_type: 'sales',
    invoice_number: '',
    invoice_date: '',
    client_name: '',
    base_amount: '',
    vat_amount: '',
  })

  useEffect(() => {
    void loadRecords()
  }, [businessId])

  async function loadRecords() {
    if (!businessId) {
      setLoadError('Choose a business workspace to view vat records.')
      setLoading(false)
      return
    }
    setLoading(true)
    setLoadError(null)
    try {
      const { data, error } = await supabase.from('vat_records').select('*').eq('business_id', businessId).order('created_at', { ascending: false })
      if (error) throw error
      setRecords(data ?? [])
    } catch (error) {
      console.error('VAT records could not be loaded:', error)
      setLoadError('VAT records could not be loaded. Existing tax data has been preserved.')
    } finally {
      setLoading(false)
    }
  }

  async function handleSubmit(e: React.FormEvent) {
    e.preventDefault()
    if (!businessId) return
    const { error } = await supabase.rpc('create_vat_record', {
      p_business_id: businessId,
      p_record_type: form.record_type,
      p_invoice_number: form.invoice_number,
      p_invoice_date: form.invoice_date,
      p_client_name: form.client_name,
      p_base_amount: parseFloat(form.base_amount),
      p_vat_amount: parseFloat(form.vat_amount),
    })
    if (error) { showToast(error.message, 'error'); return }
    showToast('VAT record added!', 'success')
    setShowForm(false)
    await loadRecords()
  }

  if (loading) return <AvenizeState kind="loading" title="Loading vat records" description="Checking VAT records and filing status." />
  if (loadError) return <AvenizeState kind="error" title="VAT records unavailable" description={loadError} action={{ label: 'Try again', onClick: () => void loadRecords() }} />

  const totalVAT = records.reduce((sum, r) => sum + (r.vat_amount || 0), 0)

  return (
    <div>
      <div className="grid grid-cols-2 gap-4 mb-6">
        <div className="av-visual-card av-visual-card--signal rounded-2xl p-4">
          <p className="text-sm opacity-80">Total VAT</p>
          <h2 className="text-2xl font-bold">{formatCurrency(totalVAT, 'NGN')}</h2>
        </div>
        <div className="av-visual-card av-visual-card--signal bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] p-4">
          <p className="text-sm text-[var(--av-text)]">Pending Filing</p>
          <h2 className="text-2xl font-bold">{records.filter(r => r.status === 'pending').length}</h2>
        </div>
      </div>

      <div className="flex justify-between items-center mb-4">
        <h2 className="font-medium">VAT Records</h2>
        <button onClick={() => setShowForm(!showForm)} className="flex items-center gap-2 px-4 py-2 rounded-xl bg-[var(--av-primary)] text-white text-sm">
          <Plus size={16} /> Add Record
        </button>
      </div>

      {showForm && (
        <form onSubmit={handleSubmit} className="bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] p-4 mb-4 space-y-3">
          <select value={form.record_type} onChange={(e) => setForm({ ...form, record_type: e.target.value })} className="w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm">
            <option value="sales">Sales VAT</option>
            <option value="purchase">Purchase VAT</option>
          </select>
          <div className="grid grid-cols-2 gap-3">
            <input type="text" placeholder="Invoice Number" value={form.invoice_number} onChange={(e) => setForm({ ...form, invoice_number: e.target.value })} className="rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm" required />
            <input type="date" value={form.invoice_date} onChange={(e) => setForm({ ...form, invoice_date: e.target.value })} className="rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm" required />
          </div>
          <input type="text" placeholder="Client Name" value={form.client_name} onChange={(e) => setForm({ ...form, client_name: e.target.value })} className="w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm" required />
          <div className="grid grid-cols-2 gap-3">
            <input type="number" placeholder="Base Amount (₦)" value={form.base_amount} onChange={(e) => setForm({ ...form, base_amount: e.target.value })} className="rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm" required />
            <input type="number" placeholder="VAT Amount (₦)" value={form.vat_amount} onChange={(e) => setForm({ ...form, vat_amount: e.target.value })} className="rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm" required />
          </div>
          <button type="submit" className="w-full py-2 rounded-lg bg-[var(--av-primary)] text-white">Add Record</button>
        </form>
      )}

      {loading ? (
        <div className="flex justify-center py-8"><Loader2 className="animate-spin text-[var(--av-text)]" /></div>
      ) : records.length === 0 ? (
        <div className="text-center py-12 bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)]">
          <FileText size={48} className="mx-auto text-[var(--av-text)]/50 mb-3" />
          <p className="text-[var(--av-text)]">No VAT records</p>
        </div>
      ) : (
        <div className="space-y-3">
          {records.map((record) => (
            <div key={record.id} className="bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] p-4 flex items-center justify-between">
              <div>
                <div className="flex items-center gap-2">
                  <span className={`text-xs px-2 py-0.5 rounded ${record.record_type === 'sales' ? 'bg-[var(--av-success-soft)] text-[var(--av-success)]' : 'bg-[var(--av-primary-soft)] text-[var(--av-primary)]'}`}>
                    {record.record_type}
                  </span>
                  <span className="text-sm text-[var(--av-text)]">{record.invoice_number}</span>
                </div>
                <p className="font-medium mt-1">{record.client_name}</p>
              </div>
              <div className="text-right">
                <p className="font-semibold">{formatCurrency(record.vat_amount, 'NGN')}</p>
                <span className={`text-xs px-2 py-0.5 rounded-full ${record.status === 'filed' ? 'bg-[var(--av-success-soft)] text-[var(--av-success)]' : 'bg-[var(--av-warning-soft)] text-[var(--av-warning)]'}`}>
                  {record.status}
                </span>
              </div>
            </div>
          ))}
        </div>
      )}
    </div>
  )
}

// WHT Tab
function WHTTab({ businessId }: { businessId?: string }) {
  const [records, setRecords] = useState<any[]>([])
  const [loading, setLoading] = useState(true)
  const [loadError, setLoadError] = useState<string | null>(null)
  const [showForm, setShowForm] = useState(false)
  const { showToast } = useToast()

  const [form, setForm] = useState({
    record_type: 'withheld',
    beneficiary_name: '',
    service_type: '',
    gross_amount: '',
    withholding_rate: '',
  })

  useEffect(() => {
    void loadRecords()
  }, [businessId])

  async function loadRecords() {
    if (!businessId) {
      setLoadError('Choose a business workspace to view withholding tax records.')
      setLoading(false)
      return
    }
    setLoading(true)
    setLoadError(null)
    try {
      const { data, error } = await supabase.from('wht_records').select('*').eq('business_id', businessId).order('created_at', { ascending: false })
      if (error) throw error
      setRecords(data ?? [])
    } catch (error) {
      console.error('Withholding tax records could not be loaded:', error)
      setLoadError('Withholding tax records could not be loaded. Existing tax data has been preserved.')
    } finally {
      setLoading(false)
    }
  }

  async function handleSubmit(e: React.FormEvent) {
    e.preventDefault()
    if (!businessId) return
    const { error } = await supabase.rpc('create_wht_record', {
      p_business_id: businessId,
      p_record_type: form.record_type,
      p_beneficiary_name: form.beneficiary_name,
      p_service_type: form.service_type,
      p_gross_amount: parseFloat(form.gross_amount),
      p_withholding_rate: parseFloat(form.withholding_rate),
    })
    if (error) { showToast(error.message, 'error'); return }
    showToast('WHT record added!', 'success')
    setShowForm(false)
    await loadRecords()
  }

  if (loading) return <AvenizeState kind="loading" title="Loading withholding tax records" description="Checking withholding tax records." />
  if (loadError) return <AvenizeState kind="error" title="Withholding tax records unavailable" description={loadError} action={{ label: 'Try again', onClick: () => void loadRecords() }} />

  const totalWHT = records.reduce((sum, r) => sum + (r.withholding_amount || 0), 0)

  return (
    <div>
      <div className="av-visual-card av-visual-card--signal rounded-2xl p-6 mb-6">
        <p className="text-sm opacity-80">Total WHT</p>
        <h2 className="text-3xl font-bold">{formatCurrency(totalWHT, 'NGN')}</h2>
      </div>

      <div className="flex justify-between items-center mb-4">
        <h2 className="font-medium">Withholding Tax Records</h2>
        <button onClick={() => setShowForm(!showForm)} className="flex items-center gap-2 px-4 py-2 rounded-xl bg-[var(--av-primary)] text-white text-sm">
          <Plus size={16} /> Add Record
        </button>
      </div>

      {showForm && (
        <form onSubmit={handleSubmit} className="bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] p-4 mb-4 space-y-3">
          <select value={form.record_type} onChange={(e) => setForm({ ...form, record_type: e.target.value })} className="w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm">
            <option value="withheld">WHT Withheld</option>
            <option value="received">WHT Received</option>
          </select>
          <input type="text" placeholder="Beneficiary Name" value={form.beneficiary_name} onChange={(e) => setForm({ ...form, beneficiary_name: e.target.value })} className="w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm" required />
          <input type="text" placeholder="Service Type (e.g., Rent, Consulting)" value={form.service_type} onChange={(e) => setForm({ ...form, service_type: e.target.value })} className="w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm" required />
          <div className="grid grid-cols-2 gap-3">
            <input type="number" placeholder="Gross Amount (₦)" value={form.gross_amount} onChange={(e) => setForm({ ...form, gross_amount: e.target.value })} className="rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm" required />
            <input type="number" placeholder="WHT Rate (%)" value={form.withholding_rate} onChange={(e) => setForm({ ...form, withholding_rate: e.target.value })} className="rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm" required />
          </div>
          <button type="submit" className="w-full py-2 rounded-lg bg-[var(--av-primary)] text-white">Add Record</button>
        </form>
      )}

      {loading ? (
        <div className="flex justify-center py-8"><Loader2 className="animate-spin text-[var(--av-text)]" /></div>
      ) : records.length === 0 ? (
        <div className="text-center py-12 bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)]">
          <Receipt size={48} className="mx-auto text-[var(--av-text)]/50 mb-3" />
          <p className="text-[var(--av-text)]">No WHT records</p>
        </div>
      ) : (
        <div className="space-y-3">
          {records.map((record) => (
            <div key={record.id} className="bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] p-4 flex items-center justify-between">
              <div>
                <div className="flex items-center gap-2">
                  <span className={`text-xs px-2 py-0.5 rounded ${record.record_type === 'withheld' ? 'bg-[var(--av-warning-soft)] text-[var(--av-warning)]' : 'bg-[var(--av-primary-soft)] text-[var(--av-primary)]'}`}>
                    {record.record_type}
                  </span>
                  <span className="text-sm text-[var(--av-text)]">{record.service_type}</span>
                </div>
                <p className="font-medium mt-1">{record.beneficiary_name}</p>
                <p className="text-sm text-[var(--av-text)]">{formatCurrency(record.gross_amount, 'NGN')} @ {record.withholding_rate}%</p>
              </div>
              <div className="text-right">
                <p className="font-semibold text-[var(--av-warning)]">{formatCurrency(record.withholding_amount, 'NGN')}</p>
                <span className={`text-xs px-2 py-0.5 rounded-full ${record.status === 'remitted' ? 'bg-[var(--av-success-soft)] text-[var(--av-success)]' : 'bg-[var(--av-warning-soft)] text-[var(--av-warning)]'}`}>
                  {record.status}
                </span>
              </div>
            </div>
          ))}
        </div>
      )}
    </div>
  )
}

// Debtors Tab
function DebtorsTab({ businessId }: { businessId?: string }) {
  const [debtors, setDebtors] = useState<any[]>([])
  const [loading, setLoading] = useState(true)
  const [loadError, setLoadError] = useState<string | null>(null)
  const [showForm, setShowForm] = useState(false)
  const { showToast } = useToast()

  const [form, setForm] = useState({
    client_name: '',
    client_email: '',
    client_phone: '',
    invoice_number: '',
    original_amount: '',
    outstanding_amount: '',
    due_date: '',
  })

  useEffect(() => {
    void loadDebtors()
  }, [businessId])

  async function loadDebtors() {
    if (!businessId) {
      setLoadError('Choose a business workspace to view debtors.')
      setLoading(false)
      return
    }
    setLoading(true)
    setLoadError(null)
    try {
      const { data, error } = await supabase.from('debtors').select('*').eq('business_id', businessId).order('created_at', { ascending: false })
      if (error) throw error
      setDebtors(data ?? [])
    } catch (error) {
      console.error('Debtors could not be loaded:', error)
      setLoadError('Debtor records could not be loaded. Existing receivable data has been preserved.')
    } finally {
      setLoading(false)
    }
  }

  async function handleSubmit(e: React.FormEvent) {
    e.preventDefault()
    if (!businessId) return
    const { error } = await supabase.rpc('create_debtor_record', {
      p_business_id: businessId,
      p_client_name: form.client_name,
      p_client_email: form.client_email || null,
      p_client_phone: form.client_phone || null,
      p_invoice_number: form.invoice_number,
      p_original_amount: parseFloat(form.original_amount),
      p_outstanding_amount: parseFloat(form.outstanding_amount),
      p_due_date: form.due_date || null,
    })
    if (error) { showToast(error.message, 'error'); return }
    showToast('Debtor added!', 'success')
    setShowForm(false)
    await loadDebtors()
  }

  if (loading) return <AvenizeState kind="loading" title="Loading debtors" description="Checking receivables and due dates." />
  if (loadError) return <AvenizeState kind="error" title="Debtors unavailable" description={loadError} action={{ label: 'Try again', onClick: () => void loadDebtors() }} />

  const totalOutstanding = debtors.reduce((sum, d) => sum + (d.outstanding_amount || 0), 0)
  const overdueCount = debtors.filter(d => d.days_overdue > 0).length

  return (
    <div>
      <div className="grid grid-cols-2 gap-4 mb-6">
        <div className="bg-[var(--av-danger)] rounded-2xl p-4 text-white">
          <p className="text-sm opacity-80">Total Outstanding</p>
          <h2 className="text-2xl font-bold">{formatCurrency(totalOutstanding, 'NGN')}</h2>
        </div>
        <div className="av-visual-card av-visual-card--signal bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] p-4">
          <p className="text-sm text-[var(--av-text)]">Overdue</p>
          <h2 className="text-2xl font-bold text-[var(--av-danger)]">{overdueCount}</h2>
        </div>
      </div>

      <div className="flex justify-between items-center mb-4">
        <h2 className="font-medium">Debtors (Money Owed to You)</h2>
        <button onClick={() => setShowForm(!showForm)} className="flex items-center gap-2 px-4 py-2 rounded-xl bg-[var(--av-primary)] text-white text-sm">
          <Plus size={16} /> Add Debtor
        </button>
      </div>

      {showForm && (
        <form onSubmit={handleSubmit} className="bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] p-4 mb-4 space-y-3">
          <input type="text" placeholder="Client Name" value={form.client_name} onChange={(e) => setForm({ ...form, client_name: e.target.value })} className="w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm" required />
          <div className="grid grid-cols-2 gap-3">
            <input type="email" placeholder="Email" value={form.client_email} onChange={(e) => setForm({ ...form, client_email: e.target.value })} className="rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm" />
            <input type="tel" placeholder="Phone" value={form.client_phone} onChange={(e) => setForm({ ...form, client_phone: e.target.value })} className="rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm" />
          </div>
          <input type="text" placeholder="Invoice Number" value={form.invoice_number} onChange={(e) => setForm({ ...form, invoice_number: e.target.value })} className="w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm" required />
          <div className="grid grid-cols-2 gap-3">
            <input type="number" placeholder="Original Amount (₦)" value={form.original_amount} onChange={(e) => setForm({ ...form, original_amount: e.target.value })} className="rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm" required />
            <input type="number" placeholder="Outstanding (₦)" value={form.outstanding_amount} onChange={(e) => setForm({ ...form, outstanding_amount: e.target.value })} className="rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm" required />
          </div>
          <input type="date" value={form.due_date} onChange={(e) => setForm({ ...form, due_date: e.target.value })} className="w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm" />
          <button type="submit" className="w-full py-2 rounded-lg bg-[var(--av-primary)] text-white">Add Debtor</button>
        </form>
      )}

      {loading ? (
        <div className="flex justify-center py-8"><Loader2 className="animate-spin text-[var(--av-text)]" /></div>
      ) : debtors.length === 0 ? (
        <div className="text-center py-12 bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)]">
          <CheckCircle2 size={48} className="mx-auto text-[var(--av-success)] mb-3" />
          <p className="text-[var(--av-text)]">No outstanding debtors!</p>
        </div>
      ) : (
        <div className="space-y-3">
          {debtors.map((debtor) => (
            <div key={debtor.id} className="av-visual-card av-visual-card--signal bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] p-4">
              <div className="flex items-center justify-between">
                <div>
                  <h3 className="font-medium">{debtor.client_name}</h3>
                  <p className="text-sm text-[var(--av-text)]">{debtor.invoice_number}</p>
                </div>
                <div className="text-right">
                  <p className="font-semibold text-[var(--av-danger)]">{formatCurrency(debtor.outstanding_amount, 'NGN')}</p>
                  {debtor.days_overdue > 0 ? (
                    <span className="text-xs bg-[var(--av-danger-soft)] text-[var(--av-danger)] px-2 py-0.5 rounded">{debtor.days_overdue} days overdue</span>
                  ) : (
                    <span className="text-xs bg-[var(--av-success-soft)] text-[var(--av-success)] px-2 py-0.5 rounded">On track</span>
                  )}
                </div>
              </div>
              {debtor.due_date && <p className="text-sm text-[var(--av-text)] mt-2">Due: {formatDate(debtor.due_date)}</p>}
            </div>
          ))}
        </div>
      )}
    </div>
  )
}

// Creditors Tab
function CreditorsTab({ businessId }: { businessId?: string }) {
  const [creditors, setCreditors] = useState<any[]>([])
  const [loading, setLoading] = useState(true)
  const [loadError, setLoadError] = useState<string | null>(null)
  const [showForm, setShowForm] = useState(false)
  const { showToast } = useToast()

  const [form, setForm] = useState({
    supplier_name: '',
    supplier_email: '',
    invoice_number: '',
    original_amount: '',
    outstanding_amount: '',
    due_date: '',
  })

  useEffect(() => {
    void loadCreditors()
  }, [businessId])

  async function loadCreditors() {
    if (!businessId) {
      setLoadError('Choose a business workspace to view creditors.')
      setLoading(false)
      return
    }
    setLoading(true)
    setLoadError(null)
    try {
      const { data, error } = await supabase.from('creditors').select('*').eq('business_id', businessId).order('created_at', { ascending: false })
      if (error) throw error
      setCreditors(data ?? [])
    } catch (error) {
      console.error('Creditors could not be loaded:', error)
      setLoadError('Creditor records could not be loaded. Existing payable data has been preserved.')
    } finally {
      setLoading(false)
    }
  }

  async function handleSubmit(e: React.FormEvent) {
    e.preventDefault()
    if (!businessId) return
    const { error } = await supabase.rpc('create_creditor_record', {
      p_business_id: businessId,
      p_supplier_name: form.supplier_name,
      p_supplier_email: form.supplier_email || null,
      p_invoice_number: form.invoice_number,
      p_original_amount: parseFloat(form.original_amount),
      p_outstanding_amount: parseFloat(form.outstanding_amount),
      p_due_date: form.due_date || null,
    })
    if (error) { showToast(error.message, 'error'); return }
    showToast('Creditor added!', 'success')
    setShowForm(false)
    await loadCreditors()
  }

  if (loading) return <AvenizeState kind="loading" title="Loading creditors" description="Checking payables and due dates." />
  if (loadError) return <AvenizeState kind="error" title="Creditors unavailable" description={loadError} action={{ label: 'Try again', onClick: () => void loadCreditors() }} />

  const totalOutstanding = creditors.reduce((sum, c) => sum + (c.outstanding_amount || 0), 0)

  return (
    <div>
      <div className="av-visual-card av-visual-card--signal rounded-2xl p-6 mb-6">
        <p className="text-sm opacity-80">Total Payable</p>
        <h2 className="text-3xl font-bold">{formatCurrency(totalOutstanding, 'NGN')}</h2>
      </div>

      <div className="flex justify-between items-center mb-4">
        <h2 className="font-medium">Creditors (Money You Owe)</h2>
        <button onClick={() => setShowForm(!showForm)} className="flex items-center gap-2 px-4 py-2 rounded-xl bg-[var(--av-primary)] text-white text-sm">
          <Plus size={16} /> Add Creditor
        </button>
      </div>

      {showForm && (
        <form onSubmit={handleSubmit} className="bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] p-4 mb-4 space-y-3">
          <input type="text" placeholder="Supplier Name" value={form.supplier_name} onChange={(e) => setForm({ ...form, supplier_name: e.target.value })} className="w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm" required />
          <input type="email" placeholder="Email" value={form.supplier_email} onChange={(e) => setForm({ ...form, supplier_email: e.target.value })} className="w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm" />
          <input type="text" placeholder="Bill/Invoice Number" value={form.invoice_number} onChange={(e) => setForm({ ...form, invoice_number: e.target.value })} className="w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm" required />
          <div className="grid grid-cols-2 gap-3">
            <input type="number" placeholder="Original Amount (₦)" value={form.original_amount} onChange={(e) => setForm({ ...form, original_amount: e.target.value })} className="rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm" required />
            <input type="number" placeholder="Outstanding (₦)" value={form.outstanding_amount} onChange={(e) => setForm({ ...form, outstanding_amount: e.target.value })} className="rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm" required />
          </div>
          <input type="date" value={form.due_date} onChange={(e) => setForm({ ...form, due_date: e.target.value })} className="w-full rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm" />
          <button type="submit" className="w-full py-2 rounded-lg bg-[var(--av-primary)] text-white">Add Creditor</button>
        </form>
      )}

      {loading ? (
        <div className="flex justify-center py-8"><Loader2 className="animate-spin text-[var(--av-text)]" /></div>
      ) : creditors.length === 0 ? (
        <div className="text-center py-12 bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)]">
          <CreditCard size={48} className="mx-auto text-[var(--av-text)]/50 mb-3" />
          <p className="text-[var(--av-text)]">No creditors</p>
        </div>
      ) : (
        <div className="space-y-3">
          {creditors.map((creditor) => (
            <div key={creditor.id} className="av-visual-card av-visual-card--signal bg-[var(--av-surface-elevated)] rounded-2xl border border-[var(--av-border)] p-4">
              <div className="flex items-center justify-between">
                <div>
                  <h3 className="font-medium">{creditor.supplier_name}</h3>
                  <p className="text-sm text-[var(--av-text)]">{creditor.invoice_number}</p>
                </div>
                <div className="text-right">
                  <p className="font-semibold text-[var(--av-warning)]">{formatCurrency(creditor.outstanding_amount, 'NGN')}</p>
                  {creditor.days_overdue > 0 ? (
                    <span className="text-xs bg-[var(--av-danger-soft)] text-[var(--av-danger)] px-2 py-0.5 rounded">{creditor.days_overdue} days overdue</span>
                  ) : creditor.due_date ? (
                    <span className="text-xs bg-[var(--av-primary-soft)] text-[var(--av-primary)] px-2 py-0.5 rounded">Due {formatDate(creditor.due_date)}</span>
                  ) : null}
                </div>
              </div>
            </div>
          ))}
        </div>
      )}
    </div>
  )
}
