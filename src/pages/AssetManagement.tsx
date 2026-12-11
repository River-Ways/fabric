import { formatDate, formatNumber, formatCurrency } from '../lib/format'
import { useState, useEffect, useRef, type ReactNode } from 'react'
import {
  Package, Plus, Wrench, MapPin, User, RefreshCw, Search, ChevronDown, CheckCircle, Clock, X
} from 'lucide-react'
import { useAuth } from '../lib/AuthContext'
import { supabase } from '../lib/supabase'
import { AvenizeActionFooter, AvenizeOverlay } from '../components/ui'
import { Avatar } from '../components/ImageComponents'

interface AssetCategory {
  id: string
  name: string
  code: string
}

interface Asset {
  id: string
  name: string
  description: string
  serial_number: string
  barcode: string
  category: AssetCategory
  category_id: string
  status: string
  location: string
  assigned_to: { full_name: string; email: string | null; avatar_url: string | null } | null
  assigned_date: string
  purchase_date: string
  purchase_cost: number
  current_value: number
  condition: string
  maintenance_count: number
  next_maintenance: string
  created_at: string
}

export default function AssetManagementPage() {
  const { staff } = useAuth()
  const isAdmin = staff?.role === 'owner' || staff?.role === 'admin'
  const [assets, setAssets] = useState<Asset[]>([])
  const [categories, setCategories] = useState<AssetCategory[]>([])
  const [loading, setLoading] = useState(true)
  const [loadError, setLoadError] = useState(false)
  const [showModal, setShowModal] = useState(false)
  const [search, setSearch] = useState('')
  const [filterStatus, setFilterStatus] = useState<string>('all')
  const [filterCategory, setFilterCategory] = useState<string>('all')
  const requestVersion = useRef(0)

  useEffect(() => {
    const version = ++requestVersion.current
    // Never display the previous workspace's assets while the next tenant loads.
    setAssets([])
    setCategories([])
    setLoadError(false)
    setLoading(Boolean(staff?.business_id))
    void loadData(version)
    return () => { requestVersion.current += 1 }
  }, [staff?.business_id])

  async function loadData(version = requestVersion.current) {
    if (!staff?.business_id) {
      setAssets([])
      setCategories([])
      setLoadError(false)
      setLoading(false)
      return
    }
    setLoading(true)
    setLoadError(false)

    try {
      const { data: cats, error: categoriesError } = await supabase
        .from('asset_categories')
        .select('*')
        .eq('business_id', staff.business_id)
        .eq('is_active', true)
      if (categoriesError) throw categoriesError

      const { data: asts, error: assetsError } = await supabase
        .from('assets')
        .select('*, category:asset_categories(*), assigned_to:staff(full_name, email, avatar_url)')
        .eq('business_id', staff.business_id)
        .order('name')
      if (assetsError) throw assetsError

      if (version !== requestVersion.current) return
      const assetsWithCats: Asset[] = (asts || []).map(a => ({
        ...a,
        category: cats?.find(c => c.id === a.category_id) || a.category,
      }))

      setAssets(assetsWithCats)
      setCategories(cats || [])
    } catch (e) {
      if (version === requestVersion.current) {
        console.error('Failed to load assets:', e)
        setAssets([])
        setCategories([])
        setLoadError(true)
      }
    } finally {
      if (version === requestVersion.current) setLoading(false)
    }
  }

  const filteredAssets = assets.filter(a => {
    const matchesSearch = !search || 
      a.name.toLowerCase().includes(search.toLowerCase()) ||
      a.serial_number?.toLowerCase().includes(search.toLowerCase()) ||
      a.barcode?.toLowerCase().includes(search.toLowerCase())
    const matchesStatus = filterStatus === 'all' || a.status === filterStatus
    const matchesCategory = filterCategory === 'all' || a.category_id === filterCategory
    return matchesSearch && matchesStatus && matchesCategory
  })

  const statusConfig: Record<string, { bg: string; text: string }> = {
    active: { bg: 'bg-green-100', text: 'text-[var(--av-success)]' },
    in_maintenance: { bg: 'bg-amber-100', text: 'text-[var(--av-warning)]' },
    retired: { bg: 'bg-white', text: 'text-black' },
    disposed: { bg: 'bg-red-100', text: 'text-[var(--av-danger)]' },
    lost: { bg: 'bg-red-100', text: 'text-[var(--av-danger)]' },
  }

  // Stats
  const totalAssets = assets.length
  const activeAssets = assets.filter(a => a.status === 'active').length
  const inMaintenance = assets.filter(a => a.status === 'in_maintenance').length
  const totalValue = assets.reduce((sum, a) => sum + (a.current_value || a.purchase_cost || 0), 0)

  return (
    <div className="max-w-6xl mx-auto pb-20">
      {/* Header */}
      <div className="flex items-center justify-between mb-6">
        <div className="flex items-center gap-3">
          <div className="w-12 h-12 rounded-xl bg-[var(--av-primary)] flex items-center justify-center">
            <Package size={24} className="text-white" />
          </div>
          <div>
            <h1 className="text-2xl font-bold text-black">Asset Management</h1>
            <p className="text-sm text-black">Track and manage company assets</p>
          </div>
        </div>
        {isAdmin && (
          <button
            onClick={() => setShowModal(true)}
            className="flex items-center gap-2 px-4 py-2 rounded-lg bg-[var(--av-primary, var(--av-primary))] text-white text-sm"
          >
            <Plus size={16} />
            Add Asset
          </button>
        )}
      </div>

      {loadError && (
        <div role="alert" className="mb-4 rounded-lg border border-[var(--av-danger)]/30 bg-[var(--av-danger-soft)] p-3 text-sm text-[var(--av-text)]">
          <div className="flex items-center justify-between gap-3">
            <span>Assets could not be loaded. Check your connection and try again.</span>
            <button type="button" onClick={() => void loadData()} className="shrink-0 font-semibold underline">Retry</button>
          </div>
        </div>
      )}

      {/* Stats */}
      <div className="grid grid-cols-2 md:grid-cols-4 gap-4 mb-6">
        <StatCard title="Total Assets" value={totalAssets.toString()} icon={<Package size={18} />} color="bg-[var(--av-primary)]" />
        <StatCard title="Active" value={activeAssets.toString()} icon={<CheckCircle size={18} />} color="bg-[var(--av-success-soft)]" />
        <StatCard title="In Maintenance" value={inMaintenance.toString()} icon={<Wrench size={18} />} color="bg-[var(--av-warning-soft)]" />
        <StatCard title="Total Value" value={formatCurrency(totalValue)} icon={<Package size={18} />} color="bg-[var(--av-primary-soft)]" />
      </div>

      {/* Search and Filters */}
      <div className="flex flex-wrap gap-4 mb-6">
        <div className="flex-1 min-w-[200px] relative">
          <Search size={16} className="absolute left-3 top-1/2 -translate-y-1/2 text-black" />
          <input
            type="text"
            placeholder="Search assets..."
            value={search}
            onChange={e => setSearch(e.target.value)}
            className="w-full pl-10 pr-4 py-2 rounded-lg border border-black/10"
          />
        </div>
        <select
          value={filterStatus}
          onChange={e => setFilterStatus(e.target.value)}
          className="px-4 py-2 rounded-lg border border-black/10"
        >
          <option value="all">All Status</option>
          <option value="active">Active</option>
          <option value="in_maintenance">In Maintenance</option>
          <option value="retired">Retired</option>
        </select>
        <select
          value={filterCategory}
          onChange={e => setFilterCategory(e.target.value)}
          className="px-4 py-2 rounded-lg border border-black/10"
        >
          <option value="all">All Categories</option>
          {categories.map(cat => (
            <option key={cat.id} value={cat.id}>{cat.name}</option>
          ))}
        </select>
      </div>

      {/* Assets Grid */}
      <div className="grid md:grid-cols-2 lg:grid-cols-3 gap-4">
        {loading ? (
          <div className="col-span-full text-center py-12 text-black">
            <RefreshCw size={24} className="mx-auto animate-spin mb-2" />
            Loading...
          </div>
        ) : filteredAssets.length === 0 ? (
          <div className="col-span-full text-center py-12 text-black bg-white rounded-2xl ">
            <Package size={48} className="mx-auto mb-4 text-black/50" />
            <p className="font-medium mb-2">No assets found</p>
            <p className="text-sm">Add your first asset to get started</p>
          </div>
        ) : (
          filteredAssets.map(asset => (
            <AssetCard
              key={asset.id}
              asset={asset}
              statusConfig={statusConfig}
              isAdmin={isAdmin}
              businessId={staff?.business_id ?? ''}
              onUpdate={() => loadData()}
            />
          ))
        )}
      </div>

      {/* Add Asset Modal */}
      {showModal && (
        <AssetModal
          categories={categories}
          onClose={() => setShowModal(false)}
          onSuccess={() => { setShowModal(false); loadData() }}
        />
      )}
    </div>
  )
}

interface StatCardProps {
  title: string
  value: string
  icon: ReactNode
  color: string
}

function StatCard({ title, value, icon, color }: StatCardProps) {
  return (
    <div className="bg-white rounded-xl  p-4">
      <div className={`w-10 h-10 rounded-lg ${color} flex items-center justify-center text-white mb-3`}>
        {icon}
      </div>
      <div className="text-2xl font-bold">{value}</div>
      <div className="text-sm text-black">{title}</div>
    </div>
  )
}

function AssetCard({ 
  asset, statusConfig, isAdmin, businessId, onUpdate 
}: { 
  asset: Asset
  statusConfig: Record<string, { bg: string; text: string }>
  isAdmin: boolean
  businessId: string
  onUpdate: () => void
}) {
  const status = statusConfig[asset.status] || statusConfig.active
  const [showMenu, setShowMenu] = useState(false)

  async function handleStatusChange(newStatus: string) {
    // Dead try/catch: the builder resolves with { error } instead of throwing,
    // so a failed status change closed the menu as though it had applied.
    if (!businessId) return
    const { error } = await supabase.from('assets').update({ status: newStatus }).eq('id', asset.id).eq('business_id', businessId)
    if (error) {
      console.error('Failed to update status:', error)
      alert('That status could not be saved — please try again.')
      return
    }
    onUpdate()
    setShowMenu(false)
  }

  return (
    <div className="bg-white rounded-xl  overflow-hidden hover:shadow-lg transition">
      {/* Header */}
      <div className="p-4 bg-[var(--av-primary)]/5">
        <div className="flex items-start justify-between">
          <div>
            <div className="flex items-center gap-2 mb-1">
              <span className={`px-2 py-0.5 rounded text-xs font-medium capitalize ${status.bg} ${status.text}`}>
                {asset.status.replace('_', ' ')}
              </span>
            </div>
            <h3 className="font-semibold">{asset.name}</h3>
            <div className="text-sm text-black">{asset.category?.name}</div>
          </div>
          {isAdmin && (
            <div className="relative">
              <button 
                onClick={() => setShowMenu(!showMenu)}
                className="p-1.5 rounded hover:bg-black/10"
              >
                <ChevronDown size={16} />
              </button>
              {showMenu && (
                <div className="absolute right-0 top-full mt-1 bg-white rounded-lg shadow-lg py-1 z-10 min-w-[140px]">
                  {asset.status !== 'active' && (
                    <button onClick={() => handleStatusChange('active')} className="w-full px-3 py-2 text-left text-sm hover:bg-black/10">
                      Mark Active
                    </button>
                  )}
                  {asset.status !== 'in_maintenance' && (
                    <button onClick={() => handleStatusChange('in_maintenance')} className="w-full px-3 py-2 text-left text-sm hover:bg-black/10">
                      Send to Maintenance
                    </button>
                  )}
                  {asset.status !== 'retired' && (
                    <button onClick={() => handleStatusChange('retired')} className="w-full px-3 py-2 text-left text-sm hover:bg-black/10">
                      Retire Asset
                    </button>
                  )}
                </div>
              )}
            </div>
          )}
        </div>
      </div>

      {/* Details */}
      <div className="p-4 space-y-3">
        {asset.serial_number && (
          <div className="flex items-center gap-2 text-sm">
            <span className="text-black">S/N:</span>
            <span className="font-mono">{asset.serial_number}</span>
          </div>
        )}
        {asset.location && (
          <div className="flex items-center gap-2 text-sm">
            <MapPin size={14} className="text-black" />
            <span>{asset.location}</span>
          </div>
        )}
        {asset.assigned_to && (
          <div className="flex items-center gap-2 text-sm">
            <Avatar name={asset.assigned_to.full_name} src={asset.assigned_to.avatar_url ?? undefined} size={28} />
            <span>{asset.assigned_to.full_name}</span>
          </div>
        )}
        {(asset.purchase_cost || asset.current_value) && (
          <div className="flex items-center gap-2 text-sm">
            <span className="text-black">Value:</span>
            <span className="font-medium">
              {formatCurrency(asset.current_value || asset.purchase_cost || 0)}
            </span>
          </div>
        )}
      </div>

      {/* Footer */}
      <div className="px-4 py-3 bg-black/[0.02] flex items-center justify-between text-xs text-black">
        <span>Added {formatDate(new Date(asset.created_at))}</span>
        {asset.next_maintenance && (
          <span className="flex items-center gap-1 text-[var(--av-warning)]">
            <Clock size={12} />
            Maintenance due
          </span>
        )}
      </div>
    </div>
  )
}

function AssetModal({
  categories, onClose, onSuccess
}: {
  categories: AssetCategory[]
  onClose: () => void
  onSuccess: () => void
}) {
  const { staff } = useAuth()
  const [form, setForm] = useState({
    name: '',
    category_id: categories[0]?.id || '',
    serial_number: '',
    barcode: '',
    location: '',
    description: '',
    purchase_date: '',
    purchase_cost: '',
    status: 'active',
  })
  const [submitting, setSubmitting] = useState(false)

  async function handleSubmit(e: React.FormEvent) {
    e.preventDefault()
    if (!staff?.business_id) return

    setSubmitting(true)
    try {
      const { error } = await supabase.from('assets').insert({
        ...form,
        business_id: staff.business_id,
        purchase_cost: form.purchase_cost ? parseFloat(form.purchase_cost) : null,
        current_value: form.purchase_cost ? parseFloat(form.purchase_cost) : null,
      })
      if (error) throw error
      onSuccess()
    } catch (e) {
      console.error('Failed to add asset:', e)
      alert('That asset could not be saved — please try again.')
    } finally {
      setSubmitting(false)
    }
  }

  return (
      <AvenizeOverlay open onOpenChange={(open) => { if (!open) onClose() }} kind="modal" side="center" ariaLabel="Add New Asset">
        <div className="av-modal-panel flex w-full flex-col">
          <div className="flex items-start justify-between gap-4 border-b border-[var(--av-border)] px-6 py-4">
            <h2 className="text-lg font-semibold text-[var(--av-text)]">Add New Asset</h2>
            <button
              type="button"
              onClick={onClose}
              aria-label="Close"
              className="inline-flex min-h-[44px] min-w-[44px] shrink-0 items-center justify-center rounded-[var(--av-radius-sm)] text-[var(--av-text-secondary)] transition-colors hover:bg-[var(--av-surface-2)] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--av-primary)]"
            >
              <X size={18} />
            </button>
          </div>
        <form id="asset-form" onSubmit={handleSubmit} className="min-h-0 flex-1 space-y-4 overflow-y-auto px-6 py-5">
          <div>
            <label className="block text-sm font-medium mb-2">Asset Name *</label>
            <input
              type="text"
              value={form.name}
              onChange={e => setForm({ ...form, name: e.target.value })}
              className="w-full px-4 py-3 rounded-xl border border-black/10"
              placeholder="e.g., MacBook Pro 16"
              required
            />
          </div>

          <div>
            <label className="block text-sm font-medium mb-2">Category</label>
            <select
              value={form.category_id}
              onChange={e => setForm({ ...form, category_id: e.target.value })}
              className="w-full px-4 py-3 rounded-xl border border-black/10"
            >
              {categories.map(cat => (
                <option key={cat.id} value={cat.id}>{cat.name}</option>
              ))}
            </select>
          </div>

          <div className="grid grid-cols-2 gap-4">
            <div>
              <label className="block text-sm font-medium mb-2">Serial Number</label>
              <input
                type="text"
                value={form.serial_number}
                onChange={e => setForm({ ...form, serial_number: e.target.value })}
                className="w-full px-4 py-3 rounded-xl border border-black/10"
              />
            </div>
            <div>
              <label className="block text-sm font-medium mb-2">Barcode</label>
              <input
                type="text"
                value={form.barcode}
                onChange={e => setForm({ ...form, barcode: e.target.value })}
                className="w-full px-4 py-3 rounded-xl border border-black/10"
              />
            </div>
          </div>

          <div>
            <label className="block text-sm font-medium mb-2">Location</label>
            <input
              type="text"
              value={form.location}
              onChange={e => setForm({ ...form, location: e.target.value })}
              className="w-full px-4 py-3 rounded-xl border border-black/10"
              placeholder="e.g., Lagos Office, Room 201"
            />
          </div>

          <div className="grid grid-cols-2 gap-4">
            <div>
              <label className="block text-sm font-medium mb-2">Purchase Date</label>
              <input
                type="date"
                value={form.purchase_date}
                onChange={e => setForm({ ...form, purchase_date: e.target.value })}
                className="w-full px-4 py-3 rounded-xl border border-black/10"
              />
            </div>
            <div>
              <label className="block text-sm font-medium mb-2">Purchase Cost (₦)</label>
              <input
                type="number"
                value={form.purchase_cost}
                onChange={e => setForm({ ...form, purchase_cost: e.target.value })}
                className="w-full px-4 py-3 rounded-xl border border-black/10"
              />
            </div>
          </div>

          <div>
            <label className="block text-sm font-medium mb-2">Description</label>
            <textarea
              value={form.description}
              onChange={e => setForm({ ...form, description: e.target.value })}
              className="w-full px-4 py-3 rounded-xl border border-black/10 resize-none"
              rows={3}
            />
          </div>

        </form>
        <div className="px-6 pb-5">
          <AvenizeActionFooter
            secondary={{ label: 'Cancel', onClick: onClose, disabled: submitting }}
            primary={{ label: 'Add Asset', type: 'submit', form: 'asset-form', loading: submitting }}
          />
        </div>
        </div>
      </AvenizeOverlay>
  )
}
