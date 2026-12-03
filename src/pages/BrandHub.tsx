import { useCallback, useEffect, useMemo, useState } from 'react'
import {
  Activity, AlertTriangle, Archive, ArrowUpRight, BadgeCheck, BookOpen, Check,
  CheckCircle2, CircleHelp, FileImage, FileText, FolderOpen, Image, Lock,
  Palette, Plus, ShieldCheck, Sparkles, Trash2, Upload, X,
} from 'lucide-react'
import { supabase } from '../lib/supabase'
import { useAuth } from '../lib/AuthContext'
import { useBusiness } from '../lib/BusinessContext'
import { useBranding } from '../lib/BrandingContext'
import { useToast } from '../components/Toast'
import BrandingSettings from './BrandingSettings'

type AssetType = 'logo' | 'banner' | 'avatar' | 'font' | 'color' | 'template'
type ApprovalStatus = 'draft' | 'in_review' | 'approved' | 'rejected'
type LicenseStatus = 'unknown' | 'owned' | 'licensed' | 'public_domain' | 'restricted'
type BrandAsset = {
  id: string
  business_id: string
  name: string
  asset_type: AssetType
  file_url: string | null
  storage_path: string | null
  color_hex: string | null
  description: string | null
  file_size: number | null
  mime_type: string | null
  tags: string[] | null
  version: number | null
  previous_version_id: string | null
  is_primary: boolean | null
  approval_status: ApprovalStatus
  approved_by: string | null
  approved_at: string | null
  rejection_reason: string | null
  license_status: LicenseStatus
  license_source: string | null
  license_expires_at: string | null
  created_at: string
}

const TABS = [
  { id: 'overview', label: 'Overview', icon: Activity },
  { id: 'assets', label: 'Asset library', icon: FolderOpen },
  { id: 'guidelines', label: 'Voice & guidelines', icon: BookOpen },
  { id: 'templates', label: 'Templates', icon: FileText },
  { id: 'compliance', label: 'Compliance', icon: ShieldCheck },
  { id: 'appearance', label: 'Appearance', icon: Palette },
] as const

const ASSET_TYPES: { value: AssetType; label: string }[] = [
  { value: 'logo', label: 'Logo' },
  { value: 'banner', label: 'Banner' },
  { value: 'avatar', label: 'Avatar' },
  { value: 'font', label: 'Font' },
  { value: 'template', label: 'Template' },
]

const APPROVAL_LABELS: Record<ApprovalStatus, string> = {
  draft: 'Draft',
  in_review: 'In review',
  approved: 'Approved',
  rejected: 'Rejected',
}

function formatBytes(value: number | null | undefined) {
  if (!value) return '—'
  if (value < 1024) return value + ' B'
  if (value < 1024 * 1024) return (value / 1024).toFixed(1) + ' KB'
  return (value / (1024 * 1024)).toFixed(1) + ' MB'
}

function isHexColor(value: string) {
  return /^#[0-9a-f]{6}$/i.test(value)
}

function luminance(hex: string) {
  const channels = hex.replace('#', '').match(/.{2}/g)?.map(v => parseInt(v, 16) / 255) ?? [0, 0, 0]
  const linear = channels.map(v => v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4))
  return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
}

function contrastRatio(foreground: string, background: string) {
  if (!isHexColor(foreground) || !isHexColor(background)) return 0
  const a = luminance(foreground)
  const b = luminance(background)
  return (Math.max(a, b) + 0.05) / (Math.min(a, b) + 0.05)
}

export default function BrandHub() {
  const { staff } = useAuth()
  const { activeBusinessId, accessibleBusinesses } = useBusiness()
  const { branding, loading: brandingLoading, updateBranding, saveBranding } = useBranding()
  const { showToast } = useToast()
  const activeBusiness = accessibleBusinesses.find(item => item.business_id === activeBusinessId)
  const accessRole = activeBusiness?.access_role || staff?.role || ''
  const canManage = ['owner', 'manager', 'group_owner', 'group_admin'].includes(accessRole)
  const [tab, setTab] = useState<(typeof TABS)[number]['id']>('overview')
  const [assets, setAssets] = useState<BrandAsset[]>([])
  const [loading, setLoading] = useState(true)
  const [uploading, setUploading] = useState(false)
  const [assetType, setAssetType] = useState<AssetType>('logo')
  const [assetName, setAssetName] = useState('')
  const [search, setSearch] = useState('')
  const [colorName, setColorName] = useState('')
  const [colorValue, setColorValue] = useState('#C9FA00')
  const [brandVoice, setBrandVoice] = useState(branding.brand_voice || '')
  const [brandGuidelines, setBrandGuidelines] = useState(branding.brand_guidelines || '')
  const [pillarsText, setPillarsText] = useState((branding.messaging_pillars || []).join('\n'))

  useEffect(() => {
    setBrandVoice(branding.brand_voice || '')
    setBrandGuidelines(branding.brand_guidelines || '')
    setPillarsText((branding.messaging_pillars || []).join('\n'))
  }, [branding.brand_voice, branding.brand_guidelines, branding.messaging_pillars])

  const loadAssets = useCallback(async () => {
    if (!activeBusinessId) {
      setAssets([])
      setLoading(false)
      return
    }
    setLoading(true)
    const { data, error } = await supabase
      .from('brand_assets')
      .select('*')
      .eq('business_id', activeBusinessId)
      .order('created_at', { ascending: false })
    if (error) {
      setAssets([])
      showToast('Could not load brand assets: ' + error.message, 'error')
    } else {
      setAssets((data || []) as BrandAsset[])
    }
    setLoading(false)
  }, [activeBusinessId, showToast])

  useEffect(() => { void loadAssets() }, [loadAssets])

  const approvedAssets = assets.filter(asset => asset.approval_status === 'approved')
  const templateAssets = assets.filter(asset => asset.asset_type === 'template')
  const visibleAssets = useMemo(() => assets.filter(asset => {
    const query = search.trim().toLowerCase()
    return !query || asset.name.toLowerCase().includes(query) ||
      asset.asset_type.includes(query) || (asset.tags || []).some(tag => tag.toLowerCase().includes(query))
  }), [assets, search])

  const contrast = contrastRatio(branding.text_color, branding.background_color)
  const checks = [
    { label: 'Brand name and tagline', detail: 'A clear identity for customer-facing materials', passed: Boolean(branding.brand_name?.trim() && branding.tagline?.trim()) },
    { label: 'Approved logo', detail: 'At least one approved logo asset or configured logo', passed: Boolean(branding.logo_url || approvedAssets.some(asset => asset.asset_type === 'logo')) },
    { label: 'Colour system', detail: 'Valid primary and accent colour values', passed: isHexColor(branding.primary_color) && isHexColor(branding.accent_color) },
    { label: 'Typography', detail: 'A defined font family for branded materials', passed: Boolean(branding.font_family?.trim()) },
    { label: 'Brand voice', detail: 'A written voice description and messaging guidance', passed: Boolean(branding.brand_voice?.trim()) },
    { label: 'Usage guidelines', detail: 'Documented rules for correct logo and asset use', passed: Boolean(branding.brand_guidelines?.trim()) },
    { label: 'Asset rights', detail: 'Every active asset has a known usage-rights status', passed: assets.length > 0 && assets.every(asset => asset.license_status !== 'unknown' && asset.license_status !== 'restricted') },
    { label: 'Accessible text contrast', detail: 'At least 4.5:1 between text and background', passed: contrast >= 4.5 },
  ]
  const readiness = Math.round((checks.filter(check => check.passed).length / checks.length) * 100)

  const saveGuidelines = async () => {
    const pillars = pillarsText.split('\n').map(value => value.trim()).filter(Boolean).slice(0, 12)
    await updateBranding({
      brand_voice: brandVoice.trim() || null,
      brand_guidelines: brandGuidelines.trim() || null,
      messaging_pillars: pillars,
    })
    const saved = await saveBranding()
    if (!saved) {
      showToast('Brand guidelines could not be saved. Check your permissions and try again.', 'error')
      return
    }
    showToast('Brand guidelines saved', 'success')
  }

  const uploadAsset = async (event: React.ChangeEvent<HTMLInputElement>) => {
    const file = event.target.files?.[0]
    event.target.value = ''
    if (!file || !activeBusinessId) return
    if (!canManage) {
      showToast('Only business owners, managers and group administrators can upload brand assets.', 'error')
      return
    }
    if (file.size > 10 * 1024 * 1024) {
      showToast('Brand assets must be 10 MB or smaller.', 'error')
      return
    }
    const fontFile = assetType === 'font' && /\.(woff2?|ttf|otf)$/i.test(file.name)
    const imageFile = ['logo', 'banner', 'avatar'].includes(assetType) && file.type.startsWith('image/')
    const templateFile = assetType === 'template' && (file.type.startsWith('image/') || file.type === 'application/pdf')
    if (!fontFile && !imageFile && !templateFile) {
      showToast('Choose a supported image, font or PDF file for this asset type.', 'error')
      return
    }

    setUploading(true)
    const safeName = file.name.replace(/[^a-zA-Z0-9._-]/g, '-').slice(0, 120)
    const storagePath = activeBusinessId + '/' + crypto.randomUUID() + '-' + safeName
    const upload = await supabase.storage.from('brand-assets').upload(storagePath, file, {
      upsert: false,
      cacheControl: '3600',
      contentType: file.type || undefined,
    })
    if (upload.error) {
      setUploading(false)
      showToast('Asset upload failed: ' + upload.error.message, 'error')
      return
    }

    const { data: previous } = await supabase.from('brand_assets')
      .select('id, version')
      .eq('business_id', activeBusinessId)
      .eq('name', assetName.trim() || file.name)
      .eq('asset_type', assetType)
      .order('version', { ascending: false })
      .limit(1)
      .maybeSingle()
    const publicUrl = supabase.storage.from('brand-assets').getPublicUrl(storagePath).data.publicUrl
    const insert = await supabase.from('brand_assets').insert({
      business_id: activeBusinessId,
      name: assetName.trim() || file.name,
      asset_type: assetType,
      file_url: publicUrl,
      storage_path: storagePath,
      file_size: file.size,
      mime_type: file.type || null,
      description: null,
      tags: [],
      version: (previous?.version || 0) + 1,
      previous_version_id: previous?.id || null,
      approval_status: 'draft',
      license_status: 'unknown',
      is_primary: false,
    })
    if (insert.error) {
      await supabase.storage.from('brand-assets').remove([storagePath])
      setUploading(false)
      showToast('Asset metadata could not be saved: ' + insert.error.message, 'error')
      return
    }
    setAssetName('')
    setUploading(false)
    showToast('Asset uploaded as a new version and queued for approval.', 'success')
    await loadAssets()
  }

  const addColorAsset = async () => {
    if (!activeBusinessId || !canManage || !colorName.trim() || !isHexColor(colorValue)) {
      showToast('Enter a colour name and a valid six-digit hex value.', 'error')
      return
    }
    const { error } = await supabase.from('brand_assets').insert({
      business_id: activeBusinessId,
      name: colorName.trim(),
      asset_type: 'color',
      color_hex: colorValue.toUpperCase(),
      approval_status: 'draft',
      license_status: 'owned',
      tags: ['brand-token'],
    })
    if (error) {
      showToast('Could not add colour token: ' + error.message, 'error')
      return
    }
    setColorName('')
    showToast('Colour token added.', 'success')
    await loadAssets()
  }

  const setApproval = async (asset: BrandAsset, status: ApprovalStatus) => {
    if (!activeBusinessId || !canManage) return
    let reason: string | null = null
    if (status === 'rejected') {
      reason = window.prompt('Reason for rejecting this asset?')?.trim() || ''
      if (!reason) return
    }
    const { data } = await supabase.auth.getUser()
    const { error } = await supabase.from('brand_assets').update({
      approval_status: status,
      approved_by: status === 'approved' ? data.user?.id || null : null,
      approved_at: status === 'approved' ? new Date().toISOString() : null,
      rejection_reason: reason,
    }).eq('id', asset.id).eq('business_id', activeBusinessId)
    if (error) {
      showToast('Asset status could not be updated: ' + error.message, 'error')
      return
    }
    showToast('Asset status updated.', 'success')
    await loadAssets()
  }

  const updateLicense = async (asset: BrandAsset, status: LicenseStatus) => {
    if (!activeBusinessId || !canManage) return
    const { error } = await supabase.from('brand_assets')
      .update({ license_status: status })
      .eq('id', asset.id).eq('business_id', activeBusinessId)
    if (error) {
      showToast('Asset rights could not be updated: ' + error.message, 'error')
      return
    }
    await loadAssets()
  }

  const deleteAsset = async (asset: BrandAsset) => {
    if (!activeBusinessId || !canManage) return
    if (!window.confirm('Delete this asset and its stored file?')) return
    if (asset.storage_path) {
      const { error } = await supabase.storage.from('brand-assets').remove([asset.storage_path])
      if (error) {
        showToast('Stored file could not be removed: ' + error.message, 'error')
        return
      }
    }
    const { error } = await supabase.from('brand_assets').delete()
      .eq('id', asset.id).eq('business_id', activeBusinessId)
    if (error) {
      showToast('Asset record could not be deleted: ' + error.message, 'error')
      return
    }
    showToast('Asset deleted.', 'success')
    await loadAssets()
  }

  if (!activeBusinessId) {
    return <div className="rounded-2xl border border-[var(--av-border)] p-8 text-center"><h1 className="text-xl font-semibold">Brand Hub</h1><p className="mt-2 text-sm text-[var(--av-text-muted)]">Choose a business workspace to manage its brand.</p></div>
  }

  if (brandingLoading) return <div className="animate-pulse space-y-4"><div className="h-8 w-48 rounded bg-[var(--av-surface-2)]" /><div className="h-56 rounded-2xl bg-[var(--av-surface-2)]" /></div>

  return (
    <div className="mx-auto max-w-7xl space-y-6 pb-20">
      <header className="flex flex-col gap-4 md:flex-row md:items-end md:justify-between">
        <div>
          <div className="mb-2 flex items-center gap-2 text-xs font-semibold uppercase tracking-[0.18em] text-[var(--av-text-muted)]"><Sparkles size={14} /> Brand governance</div>
          <h1 className="text-3xl font-semibold tracking-tight text-[var(--av-text)]">Brand Hub</h1>
          <p className="mt-1 text-sm text-[var(--av-text-muted)]">{activeBusiness?.name || 'Active business'} · One governed home for identity, assets, voice and approvals.</p>
        </div>
        <div className="flex items-center gap-3 rounded-2xl border border-[var(--av-border)] bg-[var(--av-surface)] px-4 py-3">
          <div className="h-12 w-12 rounded-xl border border-[var(--av-border)] bg-[var(--av-surface-2)] p-2">
            {branding.logo_url ? <img src={branding.logo_url} alt="Business logo" className="h-full w-full object-contain" /> : <Image className="h-full w-full text-[var(--av-text-muted)]" />}
          </div>
          <div><p className="text-sm font-semibold text-[var(--av-text)]">{branding.brand_name || activeBusiness?.name || 'Your brand'}</p><p className="text-xs text-[var(--av-text-muted)]">{branding.tagline || 'Tagline not set'}</p></div>
        </div>
      </header>

      <section className="rounded-2xl border border-[var(--av-border)] bg-[var(--av-surface)] p-4 md:p-5">
        <div className="flex flex-wrap gap-2">
          {TABS.map(item => {
            const Icon = item.icon
            return <button key={item.id} onClick={() => setTab(item.id)} className={`inline-flex items-center gap-2 rounded-xl px-3 py-2 text-sm font-medium transition ${tab === item.id ? 'bg-[var(--av-primary)] text-[var(--av-action-text)]' : 'text-[var(--av-text-secondary)] hover:bg-[var(--av-surface-2)]'}`}><Icon size={15} />{item.label}</button>
          })}
        </div>
      </section>

      {tab === 'overview' && (
        <div className="space-y-6">
          <section className="grid gap-4 sm:grid-cols-2 xl:grid-cols-4">
            {[
              { label: 'Brand readiness', value: readiness + '%', detail: checks.filter(item => item.passed).length + ' of ' + checks.length + ' checks passed', icon: BadgeCheck },
              { label: 'Assets', value: String(assets.length), detail: approvedAssets.length + ' approved', icon: FolderOpen },
              { label: 'Templates', value: String(templateAssets.length), detail: 'Reusable brand files', icon: FileText },
              { label: 'Needs review', value: String(assets.filter(item => item.approval_status === 'draft' || item.approval_status === 'in_review').length), detail: 'Draft or in review', icon: AlertTriangle },
            ].map(item => { const Icon = item.icon; return <div key={item.label} className="rounded-2xl border border-[var(--av-border)] bg-[var(--av-surface)] p-5"><div className="flex items-center justify-between"><span className="text-sm text-[var(--av-text-muted)]">{item.label}</span><Icon size={18} className="text-[var(--av-text-muted)]" /></div><p className="mt-3 text-3xl font-semibold text-[var(--av-text)]">{item.value}</p><p className="mt-1 text-xs text-[var(--av-text-muted)]">{item.detail}</p></div> })}
          </section>
          <section className="grid gap-5 lg:grid-cols-[1.1fr_.9fr]">
            <div className="rounded-2xl border border-[var(--av-border)] bg-[var(--av-surface)] p-5">
              <div className="mb-4 flex items-center justify-between"><h2 className="font-semibold text-[var(--av-text)]">Brand standards</h2><span className="text-xs text-[var(--av-text-muted)]">Avenize product identity</span></div>
              <div className="grid grid-cols-3 gap-3">
                {[['Obsidian','#08070C'],['Electric Lime','#C9FA00'],['Soft White','#F5F5F0']].map(([name,color]) => <div key={name} className="overflow-hidden rounded-xl border border-[var(--av-border)]"><div className="h-16" style={{backgroundColor:color}} /><div className="p-2"><p className="text-xs font-semibold text-[var(--av-text)]">{name}</p><p className="font-mono text-[10px] text-[var(--av-text-muted)]">{color}</p></div></div>)}
              </div>
              <p className="mt-4 text-sm text-[var(--av-text-muted)]">Avenize's interface identity is fixed. Your business colours and logo are applied to approved customer-facing assets and exports, not to the Avenize product chrome.</p>
            </div>
            <div className="rounded-2xl border border-[var(--av-border)] bg-[var(--av-surface)] p-5">
              <div className="mb-4 flex items-center justify-between"><h2 className="font-semibold text-[var(--av-text)]">Readiness checks</h2><button onClick={() => setTab('compliance')} className="text-xs font-semibold text-[var(--av-primary)]">View all</button></div>
              <div className="space-y-3">{checks.slice(0,5).map(check => <div key={check.label} className="flex items-start gap-3"><span className={check.passed ? 'text-emerald-600' : 'text-amber-600'}>{check.passed ? <CheckCircle2 size={17} /> : <AlertTriangle size={17} />}</span><div><p className="text-sm font-medium text-[var(--av-text)]">{check.label}</p><p className="text-xs text-[var(--av-text-muted)]">{check.detail}</p></div></div>)}</div>
            </div>
          </section>
        </div>
      )}

      {tab === 'assets' && (
        <div className="space-y-5">
          <section className="rounded-2xl border border-[var(--av-border)] bg-[var(--av-surface)] p-5">
            <div className="mb-4 flex items-center justify-between"><div><h2 className="font-semibold text-[var(--av-text)]">Add to the asset library</h2><p className="text-xs text-[var(--av-text-muted)]">New uploads are versioned and require approval before use.</p></div><Upload size={18} className="text-[var(--av-text-muted)]" /></div>
            <div className="grid gap-3 md:grid-cols-[160px_1fr_1.5fr_auto]">
              <select value={assetType} onChange={event => setAssetType(event.target.value as AssetType)} disabled={!canManage} className="rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] px-3 py-2 text-sm">{ASSET_TYPES.map(type => <option key={type.value} value={type.value}>{type.label}</option>)}</select>
              <input value={assetName} onChange={event => setAssetName(event.target.value)} placeholder="Asset name (optional)" disabled={!canManage} className="rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] px-3 py-2 text-sm" />
              <label className="flex cursor-pointer items-center justify-center gap-2 rounded-xl border border-dashed border-[var(--av-border-strong)] px-3 py-2 text-sm text-[var(--av-text-secondary)] hover:bg-[var(--av-surface-2)]">{uploading ? 'Uploading…' : 'Choose file'}<input type="file" className="sr-only" disabled={!canManage || uploading} accept={assetType === 'font' ? '.woff,.woff2,.ttf,.otf' : assetType === 'template' ? 'image/*,.pdf' : 'image/*'} onChange={uploadAsset} /></label>
              <span className="self-center text-xs text-[var(--av-text-muted)]">10 MB max</span>
            </div>
            {!canManage && <p className="mt-3 text-xs text-[var(--av-text-muted)]">Asset changes are limited to owners, managers and group administrators.</p>}
          </section>

          <section className="rounded-2xl border border-[var(--av-border)] bg-[var(--av-surface)] p-5">
            <div className="mb-4 flex flex-col gap-3 sm:flex-row sm:items-center sm:justify-between"><div><h2 className="font-semibold text-[var(--av-text)]">Library</h2><p className="text-xs text-[var(--av-text-muted)]">{assets.length} assets · {approvedAssets.length} approved</p></div><input value={search} onChange={event => setSearch(event.target.value)} placeholder="Search assets and tags" className="rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] px-3 py-2 text-sm sm:w-64" /></div>
            {loading ? <p className="py-8 text-center text-sm text-[var(--av-text-muted)]">Loading assets…</p> : visibleAssets.length === 0 ? <div className="py-10 text-center"><Archive size={28} className="mx-auto text-[var(--av-text-muted)]" /><p className="mt-3 text-sm font-medium text-[var(--av-text)]">No matching assets yet</p><p className="mt-1 text-xs text-[var(--av-text-muted)]">Upload a logo, banner, font or template to start the library.</p></div> : <div className="grid gap-3 sm:grid-cols-2 xl:grid-cols-3">{visibleAssets.map(asset => <article key={asset.id} className="overflow-hidden rounded-xl border border-[var(--av-border)]"><div className="flex h-36 items-center justify-center bg-[var(--av-surface-2)]">{asset.color_hex ? <div className="h-full w-full" style={{backgroundColor:asset.color_hex}} /> : asset.file_url && asset.mime_type?.startsWith('image/') ? <img src={asset.file_url} alt={asset.name} className="h-full w-full object-contain p-4" /> : asset.asset_type === 'font' ? <span className="text-3xl font-semibold text-[var(--av-text)]">Aa</span> : <FileImage size={32} className="text-[var(--av-text-muted)]" />}</div><div className="space-y-3 p-4"><div className="flex items-start justify-between gap-3"><div><p className="text-sm font-semibold text-[var(--av-text)]">{asset.name}</p><p className="text-xs capitalize text-[var(--av-text-muted)]">{asset.asset_type} · v{asset.version || 1} · {formatBytes(asset.file_size)}</p></div><span className={`rounded-full px-2 py-1 text-[10px] font-semibold ${asset.approval_status === 'approved' ? 'bg-emerald-500/10 text-emerald-700' : asset.approval_status === 'rejected' ? 'bg-red-500/10 text-red-700' : 'bg-amber-500/10 text-amber-700'}`}>{APPROVAL_LABELS[asset.approval_status]}</span></div>{asset.rejection_reason && <p className="text-xs text-red-600">{asset.rejection_reason}</p>}<div className="flex flex-wrap gap-2">{asset.file_url && <a href={asset.file_url} target="_blank" rel="noreferrer" className="inline-flex items-center gap-1 text-xs font-medium text-[var(--av-primary)]">Open <ArrowUpRight size={12}/></a>}{canManage && asset.approval_status !== 'approved' && <button onClick={() => void setApproval(asset,'approved')} className="text-xs font-semibold text-emerald-700">Approve</button>}{canManage && asset.approval_status !== 'in_review' && <button onClick={() => void setApproval(asset,'in_review')} className="text-xs font-semibold text-[var(--av-text-secondary)]">Request review</button>}{canManage && asset.approval_status !== 'rejected' && <button onClick={() => void setApproval(asset,'rejected')} className="text-xs font-semibold text-red-600">Reject</button>}{canManage && <button onClick={() => void deleteAsset(asset)} className="ml-auto text-xs text-red-600"><Trash2 size={14}/></button>}</div></div></article>)}</div>}
          </section>

          <section className="rounded-2xl border border-[var(--av-border)] bg-[var(--av-surface)] p-5">
            <h2 className="mb-3 font-semibold text-[var(--av-text)]">Brand colour tokens</h2>
            <div className="grid gap-3 sm:grid-cols-[1fr_160px_auto]"><input value={colorName} onChange={event => setColorName(event.target.value)} placeholder="Token name (e.g. Primary)" disabled={!canManage} className="rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] px-3 py-2 text-sm"/><div className="flex gap-2"><input type="color" value={colorValue} onChange={event => setColorValue(event.target.value)} disabled={!canManage} className="h-10 w-12 rounded border border-[var(--av-border)]"/><input value={colorValue} onChange={event => setColorValue(event.target.value)} disabled={!canManage} className="min-w-0 flex-1 rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] px-3 py-2 font-mono text-sm"/></div><button onClick={() => void addColorAsset()} disabled={!canManage} className="rounded-xl bg-[var(--av-primary)] px-4 py-2 text-sm font-semibold text-[var(--av-action-text)] disabled:opacity-40">Add colour</button></div>
            <div className="mt-4 flex flex-wrap gap-2">{assets.filter(asset => asset.asset_type === 'color').map(asset => <div key={asset.id} className="flex items-center gap-2 rounded-lg border border-[var(--av-border)] px-3 py-2"><span className="h-5 w-5 rounded" style={{backgroundColor:asset.color_hex || '#000000'}}/><span className="text-xs text-[var(--av-text)]">{asset.name}</span><code className="text-[10px] text-[var(--av-text-muted)]">{asset.color_hex}</code></div>)}</div>
          </section>
        </div>
      )}

      {tab === 'guidelines' && (
        <section className="space-y-5 rounded-2xl border border-[var(--av-border)] bg-[var(--av-surface)] p-5">
          <div><h2 className="font-semibold text-[var(--av-text)]">Voice and messaging</h2><p className="text-xs text-[var(--av-text-muted)]">Keep every customer touchpoint recognisably on-brand.</p></div>
          <label className="block"><span className="mb-1 block text-sm font-medium text-[var(--av-text)]">Brand voice</span><textarea rows={4} value={brandVoice} onChange={event => setBrandVoice(event.target.value)} disabled={!canManage} placeholder="Describe the personality, tone, vocabulary and writing style your team should use." className="w-full rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] p-3 text-sm disabled:opacity-60"/></label>
          <label className="block"><span className="mb-1 block text-sm font-medium text-[var(--av-text)]">Usage guidelines</span><textarea rows={6} value={brandGuidelines} onChange={event => setBrandGuidelines(event.target.value)} disabled={!canManage} placeholder="Logo clear space, minimum sizes, colour usage, image rules, prohibited treatments and approval requirements." className="w-full rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] p-3 text-sm disabled:opacity-60"/></label>
          <label className="block"><span className="mb-1 block text-sm font-medium text-[var(--av-text)]">Messaging pillars</span><textarea rows={4} value={pillarsText} onChange={event => setPillarsText(event.target.value)} disabled={!canManage} placeholder="One messaging pillar per line" className="w-full rounded-xl border border-[var(--av-border)] bg-[var(--av-surface)] p-3 text-sm disabled:opacity-60"/></label>
          <div className="flex justify-end"><button onClick={() => void saveGuidelines()} disabled={!canManage} className="rounded-xl bg-[var(--av-primary)] px-5 py-2.5 text-sm font-semibold text-[var(--av-action-text)] disabled:opacity-40">Save brand guidelines</button></div>
        </section>
      )}

      {tab === 'templates' && (
        <section className="rounded-2xl border border-[var(--av-border)] bg-[var(--av-surface)] p-5">
          <div className="mb-4"><h2 className="font-semibold text-[var(--av-text)]">Approved templates</h2><p className="text-xs text-[var(--av-text-muted)]">Reusable documents and creative files for the team.</p></div>
          {templateAssets.length === 0 ? <div className="py-12 text-center"><FileText size={30} className="mx-auto text-[var(--av-text-muted)]"/><p className="mt-3 text-sm text-[var(--av-text)]">No templates uploaded yet</p><p className="mt-1 text-xs text-[var(--av-text-muted)]">Add a Template asset from the Asset Library.</p><button onClick={() => setTab('assets')} className="mt-4 text-sm font-semibold text-[var(--av-primary)]">Open asset library</button></div> : <div className="grid gap-3 sm:grid-cols-2 xl:grid-cols-3">{templateAssets.map(asset => <div key={asset.id} className="rounded-xl border border-[var(--av-border)] p-4"><div className="flex items-center justify-between"><FileText size={20} className="text-[var(--av-text-muted)]"/><span className="text-xs text-[var(--av-text-muted)]">{APPROVAL_LABELS[asset.approval_status]}</span></div><p className="mt-3 text-sm font-semibold text-[var(--av-text)]">{asset.name}</p><p className="mt-1 text-xs text-[var(--av-text-muted)]">Version {asset.version || 1} · {formatBytes(asset.file_size)}</p>{asset.file_url && <a href={asset.file_url} target="_blank" rel="noreferrer" className="mt-3 inline-flex items-center gap-1 text-xs font-semibold text-[var(--av-primary)]">Open template <ArrowUpRight size={12}/></a>}</div>)}</div>}
        </section>
      )}

      {tab === 'compliance' && (
        <div className="space-y-5">
          <section className="rounded-2xl border border-[var(--av-border)] bg-[var(--av-surface)] p-5">
            <div className="flex flex-wrap items-center justify-between gap-4"><div><h2 className="font-semibold text-[var(--av-text)]">Brand readiness</h2><p className="text-xs text-[var(--av-text-muted)]">A practical checklist for consistent and safe brand use.</p></div><div className="text-3xl font-semibold text-[var(--av-text)]">{readiness}%</div></div>
            <div className="mt-4 h-2 overflow-hidden rounded-full bg-[var(--av-surface-2)]"><div className="h-full rounded-full bg-[var(--av-primary)]" style={{width:readiness+'%'}}/></div>
            <div className="mt-5 grid gap-3 md:grid-cols-2">{checks.map(check => <div key={check.label} className="flex gap-3 rounded-xl border border-[var(--av-border)] p-3"><span className={check.passed?'text-emerald-600':'text-amber-600'}>{check.passed?<CheckCircle2 size={18}/>:<AlertTriangle size={18}/>}</span><div><p className="text-sm font-medium text-[var(--av-text)]">{check.label}</p><p className="text-xs text-[var(--av-text-muted)]">{check.detail}</p></div></div>)}</div>
          </section>
          <section className="rounded-2xl border border-[var(--av-border)] bg-[var(--av-surface)] p-5">
            <h2 className="mb-3 font-semibold text-[var(--av-text)]">Asset rights register</h2>
            <div className="space-y-3">{assets.filter(asset => asset.asset_type !== 'color').map(asset => <div key={asset.id} className="flex flex-col gap-2 border-b border-[var(--av-border)] pb-3 last:border-0 sm:flex-row sm:items-center sm:justify-between"><div><p className="text-sm font-medium text-[var(--av-text)]">{asset.name}</p><p className="text-xs text-[var(--av-text-muted)]">{asset.asset_type} · {APPROVAL_LABELS[asset.approval_status]}</p></div><select value={asset.license_status} disabled={!canManage} onChange={event => void updateLicense(asset,event.target.value as LicenseStatus)} className="rounded-lg border border-[var(--av-border)] bg-[var(--av-surface)] px-2 py-1.5 text-xs"><option value="unknown">Rights unknown</option><option value="owned">Owned by business</option><option value="licensed">Licensed</option><option value="public_domain">Public domain</option><option value="restricted">Restricted — do not use</option></select></div>)}</div>
          </section>
        </div>
      )}

      {tab === 'appearance' && <div className="rounded-2xl border border-[var(--av-border)] bg-[var(--av-surface)] p-4 md:p-6"><BrandingSettings /></div>}
      {!canManage && <p className="flex items-center gap-2 text-xs text-[var(--av-text-muted)]"><Lock size={13}/> You have read access. Owners, managers and group administrators can change brand assets and guidelines.</p>}
    </div>
  )
}
