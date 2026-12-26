import { useCallback, useEffect, useMemo, useState, type FormEvent, type ReactNode } from 'react'
import { AlertCircle, CheckCircle2, FileText, Globe2, LockKeyhole, Megaphone, Plus, RefreshCw, ShieldCheck } from 'lucide-react'
import { supabase } from '../lib/supabase'
import { formatDate, formatDateTime, formatNumber } from '../lib/format'
import { useAuth } from '../lib/AuthContext'

type CampaignStatus = 'draft' | 'planned' | 'active' | 'paused' | 'completed' | 'archived'
type AssetStatus = 'draft' | 'in_review' | 'approved' | 'archived'
type Channel = 'seo' | 'website' | 'linkedin' | 'instagram' | 'youtube' | 'facebook' | 'community' | 'email' | 'partner' | 'press' | 'other'

type Campaign = {
  id: string
  name: string
  objective: string
  audience: string | null
  geography: string
  status: CampaignStatus
  budget_amount: number | null
  budget_currency: string
  starts_on: string | null
  ends_on: string | null
  created_at: string
  updated_at: string
}

type Asset = {
  id: string
  campaign_id: string
  channel: Channel
  asset_type: string
  title: string
  body: string
  destination_url: string | null
  status: AssetStatus
  scheduled_for: string | null
  created_at: string
  updated_at: string
}

const CHANNELS: { value: Channel; label: string }[] = [
  { value: 'seo', label: 'SEO / search' },
  { value: 'website', label: 'Website' },
  { value: 'linkedin', label: 'LinkedIn' },
  { value: 'instagram', label: 'Instagram' },
  { value: 'youtube', label: 'YouTube' },
  { value: 'facebook', label: 'Facebook / communities' },
  { value: 'community', label: 'Other communities' },
  { value: 'email', label: 'Email' },
  { value: 'partner', label: 'Partnerships' },
  { value: 'press', label: 'Press / editorial' },
  { value: 'other', label: 'Other' },
]

const ASSET_TYPES = [
  ['article', 'Article / guide'],
  ['landing_page', 'Landing page'],
  ['social_post', 'Social post'],
  ['carousel', 'Carousel'],
  ['video_script', 'Video script'],
  ['email', 'Email draft'],
  ['partner_brief', 'Partner brief'],
  ['community_reply', 'Community contribution'],
  ['research', 'Research'],
  ['other', 'Other'],
] as const

const CAMPAIGN_STATUSES: CampaignStatus[] = ['draft', 'planned', 'active', 'paused', 'completed', 'archived']
const ASSET_STATUSES: AssetStatus[] = ['draft', 'in_review', 'approved', 'archived']

const emptyCampaign = {
  name: '',
  objective: '',
  audience: '',
  geography: 'Global',
  budget_amount: '',
  budget_currency: 'USD',
  starts_on: '',
  ends_on: '',
}

const emptyAsset = {
  channel: 'linkedin' as Channel,
  asset_type: 'social_post',
  title: '',
  body: '',
  destination_url: '',
}

export default function PlatformGrowthOS() {
  const { session } = useAuth()
  const userId = session?.user?.id
  const [authorized, setAuthorized] = useState<boolean | null>(null)
  const [loading, setLoading] = useState(true)
  const [campaigns, setCampaigns] = useState<Campaign[]>([])
  const [selectedId, setSelectedId] = useState<string | null>(null)
  const [assets, setAssets] = useState<Asset[]>([])
  const [showCampaignForm, setShowCampaignForm] = useState(false)
  const [showAssetForm, setShowAssetForm] = useState(false)
  const [campaignForm, setCampaignForm] = useState(emptyCampaign)
  const [assetForm, setAssetForm] = useState(emptyAsset)
  const [saving, setSaving] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const [notice, setNotice] = useState<string | null>(null)

  const selectedCampaign = useMemo(
    () => campaigns.find(campaign => campaign.id === selectedId) ?? null,
    [campaigns, selectedId],
  )

  const loadCampaigns = useCallback(async () => {
    const { data, error: queryError } = await supabase
      .from('platform_growth_campaigns')
      .select('id,name,objective,audience,geography,status,budget_amount,budget_currency,starts_on,ends_on,created_at,updated_at')
      .order('updated_at', { ascending: false })
      .limit(100)
    if (queryError) throw queryError
    const rows = (data ?? []) as Campaign[]
    setCampaigns(rows)
    setSelectedId(current => current && rows.some(row => row.id === current) ? current : rows[0]?.id ?? null)
  }, [])

  const loadAssets = useCallback(async (campaignId: string) => {
    const { data, error: queryError } = await supabase
      .from('platform_growth_assets')
      .select('id,campaign_id,channel,asset_type,title,body,destination_url,status,scheduled_for,created_at,updated_at')
      .eq('campaign_id', campaignId)
      .order('updated_at', { ascending: false })
      .limit(200)
    if (queryError) throw queryError
    setAssets((data ?? []) as Asset[])
  }, [])

  const initialize = useCallback(async () => {
    setLoading(true)
    setError(null)
    try {
      const { data: access, error: accessError } = await supabase.rpc('platform_growth_workspace_access')
      if (accessError) throw accessError
      setAuthorized(access === true)
      if (access !== true) {
        setCampaigns([])
        setAssets([])
        return
      }
      await loadCampaigns()
    } catch (e) {
      setError(e instanceof Error ? e.message : String(e))
    } finally {
      setLoading(false)
    }
  }, [loadCampaigns])

  useEffect(() => { void initialize() }, [initialize])

  useEffect(() => {
    if (!authorized || !selectedId) {
      setAssets([])
      return
    }
    let alive = true
    void loadAssets(selectedId).catch(e => {
      if (alive) setError(e instanceof Error ? e.message : String(e))
    })
    return () => { alive = false }
  }, [authorized, selectedId, loadAssets])

  const createCampaign = async (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault()
    if (!userId) return
    setSaving(true)
    setError(null)
    setNotice(null)
    try {
      const payload = {
        name: campaignForm.name.trim(),
        objective: campaignForm.objective.trim(),
        audience: campaignForm.audience.trim() || null,
        geography: campaignForm.geography.trim() || 'Global',
        budget_amount: campaignForm.budget_amount === '' ? null : Number(campaignForm.budget_amount),
        budget_currency: campaignForm.budget_currency.toUpperCase(),
        starts_on: campaignForm.starts_on || null,
        ends_on: campaignForm.ends_on || null,
        created_by: userId,
      }
      if (payload.budget_amount !== null && (!Number.isFinite(payload.budget_amount) || payload.budget_amount < 0)) {
        throw new Error('Budget must be a non-negative number.')
      }
      const { data, error: insertError } = await supabase
        .from('platform_growth_campaigns')
        .insert(payload)
        .select('id')
        .single()
      if (insertError) throw insertError
      setCampaignForm(emptyCampaign)
      setShowCampaignForm(false)
      await loadCampaigns()
      setSelectedId(data.id)
      setNotice('Campaign created. It remains a draft until its owner changes the status.')
    } catch (e) {
      setError(e instanceof Error ? e.message : String(e))
    } finally {
      setSaving(false)
    }
  }

  const createAsset = async (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault()
    if (!userId || !selectedId) return
    setSaving(true)
    setError(null)
    setNotice(null)
    try {
      const destination = assetForm.destination_url.trim()
      if (destination) {
        const parsed = new URL(destination)
        if (parsed.protocol !== 'https:' || !['avenize.com', 'www.avenize.com', 'app.avenize.com'].includes(parsed.hostname) || (parsed.port && parsed.port !== '443') || parsed.username || parsed.password) {
          throw new Error('Use a standard-port HTTPS destination on avenize.com or app.avenize.com without embedded credentials.')
        }
      }
      const { error: insertError } = await supabase.from('platform_growth_assets').insert({
        campaign_id: selectedId,
        channel: assetForm.channel,
        asset_type: assetForm.asset_type,
        title: assetForm.title.trim(),
        body: assetForm.body.trim(),
        destination_url: destination || null,
        status: 'draft',
        created_by: userId,
      })
      if (insertError) throw insertError
      setAssetForm(emptyAsset)
      setShowAssetForm(false)
      await loadAssets(selectedId)
      setNotice('Draft asset saved. No content has been published or sent.')
    } catch (e) {
      setError(e instanceof Error ? e.message : String(e))
    } finally {
      setSaving(false)
    }
  }

  const updateCampaignStatus = async (status: CampaignStatus) => {
    if (!selectedCampaign) return
    setSaving(true)
    setError(null)
    try {
      const { error: updateError } = await supabase
        .from('platform_growth_campaigns')
        .update({ status })
        .eq('id', selectedCampaign.id)
      if (updateError) throw updateError
      await loadCampaigns()
      setNotice(`Campaign status changed to ${status.replace('_', ' ')}.`)
    } catch (e) {
      setError(e instanceof Error ? e.message : String(e))
    } finally {
      setSaving(false)
    }
  }

  const updateAssetStatus = async (assetId: string, status: AssetStatus) => {
    if (!selectedId) return
    setSaving(true)
    setError(null)
    try {
      const { error: updateError } = await supabase
        .from('platform_growth_assets')
        .update({ status })
        .eq('id', assetId)
        .eq('campaign_id', selectedId)
      if (updateError) throw updateError
      await loadAssets(selectedId)
      setNotice(`Asset status changed to ${status.replace('_', ' ')}. Approval does not publish content.`)
    } catch (e) {
      setError(e instanceof Error ? e.message : String(e))
    } finally {
      setSaving(false)
    }
  }

  if (loading) return <div className="min-h-screen grid place-items-center text-sm text-[var(--av-text-muted)]">Loading Avenize Growth OS…</div>

  if (authorized === null) {
    return (
      <div className="min-h-screen grid place-items-center px-6 py-16">
        <div className="av-card max-w-lg p-8 text-center">
          <AlertCircle size={30} className="mx-auto text-[var(--av-danger)]" />
          <h1 className="mt-4 text-xl font-semibold text-[var(--av-text)]">Growth OS unavailable</h1>
          <p className="mt-2 text-sm leading-6 text-[var(--av-text-muted)]">The platform Growth OS access check could not be completed. The required database migration may not be deployed, or the session may need to be refreshed.</p>
          {error && <p className="mt-3 break-words text-xs text-[var(--av-text-faint)]">{error}</p>}
          <button type="button" onClick={() => void initialize()} className="mt-5 rounded-lg bg-[var(--av-primary)] px-4 py-2 text-sm font-semibold text-white">Retry access check</button>
        </div>
      </div>
    )
  }

  if (authorized === false) {
    return (
      <div className="min-h-screen grid place-items-center px-6 py-16">
        <div className="av-card max-w-lg p-8 text-center">
          <LockKeyhole size={34} className="mx-auto text-[var(--av-text-muted)]" />
          <h1 className="mt-4 text-xl font-semibold text-[var(--av-text)]">Platform operators only</h1>
          <p className="mt-2 text-sm leading-6 text-[var(--av-text-muted)]">Avenize's corporate Growth OS is separate from customer workspaces. Access is checked server-side against the platform-admin allowlist.</p>
        </div>
      </div>
    )
  }

  return (
    <main className="min-h-screen bg-[var(--av-bg)] px-4 py-8 md:px-8">
      <div className="mx-auto max-w-7xl space-y-6">
        <header className="flex flex-wrap items-start justify-between gap-4">
          <div>
            <div className="flex items-center gap-2 text-xs font-semibold uppercase tracking-wider text-[var(--av-primary)]"><ShieldCheck size={15} /> Avenize internal · platform restricted</div>
            <h1 className="mt-2 text-3xl font-semibold tracking-tight text-[var(--av-text)]">Growth OS</h1>
            <p className="mt-2 max-w-2xl text-sm leading-6 text-[var(--av-text-muted)]">Plan campaigns and maintain distribution assets. Campaign counts reflect saved campaigns; draft asset counts reflect the selected campaign. Acquisition attribution, leads, conversions and retention are not yet connected. This workspace does not publish or send content.</p>
          </div>
          <button type="button" onClick={() => void initialize()} className="inline-flex items-center gap-2 rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm text-[var(--av-text)] hover:bg-[var(--av-surface)]"><RefreshCw size={15} /> Refresh</button>
        </header>

        {error && <div role="alert" className="flex items-start gap-2 rounded-xl border border-[var(--av-danger)]/30 bg-[var(--av-danger)]/5 p-3 text-sm text-[var(--av-danger)]"><AlertCircle size={17} className="mt-0.5 shrink-0" /><span>{error}</span></div>}
        {notice && <div role="status" className="flex items-start gap-2 rounded-xl border border-[var(--av-success)]/30 bg-[var(--av-success)]/5 p-3 text-sm text-[var(--av-text)]"><CheckCircle2 size={17} className="mt-0.5 shrink-0 text-[var(--av-success)]" /><span>{notice}</span></div>}

        <section className="grid gap-3 sm:grid-cols-3">
          <Metric icon={Megaphone} label="Campaigns" value={campaigns.length} />
          <Metric icon={Globe2} label="Active campaigns" value={campaigns.filter(c => c.status === 'active').length} />
          <Metric icon={FileText} label="Draft assets" value={assets.filter(a => a.status === 'draft').length} />
        </section>

        <div className="grid gap-6 lg:grid-cols-[minmax(280px,0.8fr)_minmax(0,1.6fr)]">
          <section className="av-card p-5">
            <div className="flex items-center justify-between gap-3">
              <div><h2 className="font-semibold text-[var(--av-text)]">Campaign portfolio</h2><p className="mt-1 text-xs text-[var(--av-text-muted)]">Corporate acquisition campaigns only.</p></div>
              <button type="button" onClick={() => setShowCampaignForm(value => !value)} className="inline-flex items-center gap-1 rounded-lg bg-[var(--av-primary)] px-3 py-2 text-xs font-semibold text-white"><Plus size={14} /> New</button>
            </div>

            {showCampaignForm && (
              <form onSubmit={createCampaign} className="mt-4 space-y-3 border-t border-[var(--av-border)] pt-4">
                <Field label="Campaign name"><input required minLength={3} maxLength={160} value={campaignForm.name} onChange={e => setCampaignForm(v => ({ ...v, name: e.target.value }))} className={inputClass} placeholder="e.g. Your business, in clear view" /></Field>
                <Field label="Objective"><textarea required minLength={3} maxLength={2000} value={campaignForm.objective} onChange={e => setCampaignForm(v => ({ ...v, objective: e.target.value }))} className={inputClass} rows={3} placeholder="What measurable outcome should this campaign support?" /></Field>
                <Field label="Audience"><input value={campaignForm.audience} onChange={e => setCampaignForm(v => ({ ...v, audience: e.target.value }))} className={inputClass} placeholder="Founders and business owners" /></Field>
                <Field label="Geography"><input value={campaignForm.geography} onChange={e => setCampaignForm(v => ({ ...v, geography: e.target.value }))} className={inputClass} /></Field>
                <div className="grid grid-cols-2 gap-2">
                  <Field label="Budget (optional)"><input type="number" min="0" step="0.01" value={campaignForm.budget_amount} onChange={e => setCampaignForm(v => ({ ...v, budget_amount: e.target.value }))} className={inputClass} placeholder="0" /></Field>
                  <Field label="Currency"><input required minLength={3} maxLength={3} value={campaignForm.budget_currency} onChange={e => setCampaignForm(v => ({ ...v, budget_currency: e.target.value }))} className={inputClass} /></Field>
                  <Field label="Start date"><input type="date" value={campaignForm.starts_on} onChange={e => setCampaignForm(v => ({ ...v, starts_on: e.target.value }))} className={inputClass} /></Field>
                  <Field label="End date"><input type="date" value={campaignForm.ends_on} onChange={e => setCampaignForm(v => ({ ...v, ends_on: e.target.value }))} className={inputClass} /></Field>
                </div>
                <button disabled={saving} className="w-full rounded-lg bg-[var(--av-primary)] px-3 py-2.5 text-sm font-semibold text-white disabled:opacity-50">{saving ? 'Saving…' : 'Create draft campaign'}</button>
              </form>
            )}

            <div className="mt-4 space-y-2">
              {campaigns.length === 0 ? <p className="rounded-xl border border-dashed border-[var(--av-border)] p-5 text-center text-sm text-[var(--av-text-muted)]">No campaigns yet. Create the first real campaign record.</p> : campaigns.map(campaign => (
                <button type="button" key={campaign.id} onClick={() => setSelectedId(campaign.id)} className={`w-full rounded-xl border p-3 text-left transition ${selectedId === campaign.id ? 'border-[var(--av-primary)] bg-[var(--av-primary-soft)]' : 'border-[var(--av-border)] hover:bg-[var(--av-surface)]'}`}>
                  <div className="flex items-start justify-between gap-2"><span className="font-medium text-sm text-[var(--av-text)]">{campaign.name}</span><StatusPill status={campaign.status} /></div>
                  <p className="mt-1 line-clamp-2 text-xs text-[var(--av-text-muted)]">{campaign.objective}</p>
                  <span className="mt-2 block text-[11px] text-[var(--av-text-faint)]">{campaign.geography} · Updated {formatDate(campaign.updated_at)}</span>
                </button>
              ))}
            </div>
          </section>

          <section className="av-card min-w-0 p-5">
            {!selectedCampaign ? (
              <div className="grid min-h-64 place-items-center text-center"><div><Megaphone size={28} className="mx-auto text-[var(--av-text-faint)]" /><h2 className="mt-3 font-semibold text-[var(--av-text)]">Select a campaign</h2><p className="mt-1 text-sm text-[var(--av-text-muted)]">Choose an existing campaign or create a new one.</p></div></div>
            ) : (
              <>
                <div className="flex flex-wrap items-start justify-between gap-3 border-b border-[var(--av-border)] pb-4">
                  <div className="min-w-0"><div className="text-xs uppercase tracking-wide text-[var(--av-text-faint)]">Campaign workspace</div><h2 className="mt-1 text-xl font-semibold text-[var(--av-text)]">{selectedCampaign.name}</h2><p className="mt-1 text-sm text-[var(--av-text-muted)]">{selectedCampaign.objective}</p></div>
                  <label className="flex items-center gap-2 text-xs text-[var(--av-text-muted)]">Status <select disabled={saving} value={selectedCampaign.status} onChange={e => void updateCampaignStatus(e.target.value as CampaignStatus)} className={inputClass}>{CAMPAIGN_STATUSES.map(status => <option key={status} value={status}>{status.replace('_', ' ')}</option>)}</select></label>
                </div>
                <div className="mt-4 grid gap-3 sm:grid-cols-3">
                  <Detail label="Audience" value={selectedCampaign.audience || 'Not specified'} />
                  <Detail label="Market" value={selectedCampaign.geography} />
                  <Detail label="Budget" value={selectedCampaign.budget_amount == null ? 'Not set' : `${selectedCampaign.budget_currency} ${formatNumber(Number(selectedCampaign.budget_amount))}`} />
                </div>
                <div className="mt-6 flex flex-wrap items-center justify-between gap-3">
                  <div><h3 className="font-semibold text-[var(--av-text)]">Distribution assets</h3><p className="mt-1 text-xs text-[var(--av-text-muted)]">Drafts and approval state. No automated publishing.</p></div>
                  <button type="button" onClick={() => setShowAssetForm(value => !value)} className="inline-flex items-center gap-1 rounded-lg border border-[var(--av-border)] px-3 py-2 text-xs font-semibold text-[var(--av-text)]"><Plus size={14} /> Add asset</button>
                </div>
                {showAssetForm && (
                  <form onSubmit={createAsset} className="mt-4 grid gap-3 rounded-xl border border-[var(--av-border)] p-4">
                    <div className="grid gap-3 sm:grid-cols-2">
                      <Field label="Channel"><select value={assetForm.channel} onChange={e => setAssetForm(v => ({ ...v, channel: e.target.value as Channel }))} className={inputClass}>{CHANNELS.map(channel => <option key={channel.value} value={channel.value}>{channel.label}</option>)}</select></Field>
                      <Field label="Asset type"><select value={assetForm.asset_type} onChange={e => setAssetForm(v => ({ ...v, asset_type: e.target.value }))} className={inputClass}>{ASSET_TYPES.map(([value, label]) => <option key={value} value={value}>{label}</option>)}</select></Field>
                    </div>
                    <Field label="Title"><input required minLength={3} maxLength={200} value={assetForm.title} onChange={e => setAssetForm(v => ({ ...v, title: e.target.value }))} className={inputClass} /></Field>
                    <Field label="Content / brief"><textarea value={assetForm.body} onChange={e => setAssetForm(v => ({ ...v, body: e.target.value }))} className={inputClass} rows={5} /></Field>
                    <Field label="Avenize destination URL (optional)"><input type="url" value={assetForm.destination_url} onChange={e => setAssetForm(v => ({ ...v, destination_url: e.target.value }))} className={inputClass} placeholder="https://avenize.com/answers/…" /></Field>
                    <div className="flex justify-end gap-2"><button type="button" onClick={() => setShowAssetForm(false)} className="rounded-lg border border-[var(--av-border)] px-3 py-2 text-sm text-[var(--av-text)]">Cancel</button><button disabled={saving} className="rounded-lg bg-[var(--av-primary)] px-4 py-2 text-sm font-semibold text-white disabled:opacity-50">{saving ? 'Saving…' : 'Save draft asset'}</button></div>
                  </form>
                )}
                <div className="mt-4 space-y-2">
                  {assets.length === 0 ? <div className="rounded-xl border border-dashed border-[var(--av-border)] p-6 text-center text-sm text-[var(--av-text-muted)]">No assets recorded for this campaign yet.</div> : assets.map(asset => (
                    <article key={asset.id} className="rounded-xl border border-[var(--av-border)] p-4">
                      <div className="flex flex-wrap items-start justify-between gap-3">
                        <div className="min-w-0"><div className="flex flex-wrap items-center gap-2"><span className="font-medium text-sm text-[var(--av-text)]">{asset.title}</span><StatusPill status={asset.status} /></div><p className="mt-1 text-xs text-[var(--av-text-muted)]">{CHANNELS.find(c => c.value === asset.channel)?.label ?? asset.channel} · {asset.asset_type.replace('_', ' ')}</p></div>
                        <select disabled={saving} aria-label={`Status for ${asset.title}`} value={asset.status} onChange={e => void updateAssetStatus(asset.id, e.target.value as AssetStatus)} className={inputClass}>{ASSET_STATUSES.map(status => <option key={status} value={status}>{status.replace('_', ' ')}</option>)}</select>
                      </div>
                      {asset.body && <p className="mt-3 whitespace-pre-wrap text-sm leading-6 text-[var(--av-text-muted)]">{asset.body}</p>}
                      {asset.destination_url && <a href={asset.destination_url} target="_blank" rel="noreferrer" className="mt-3 inline-block text-xs font-medium text-[var(--av-primary)]">{asset.destination_url}</a>}
                      <p className="mt-3 text-[11px] text-[var(--av-text-faint)]">Updated {formatDateTime(asset.updated_at)}</p>
                    </article>
                  ))}
                </div>
              </>
            )}
          </section>
        </div>

        <footer className="flex flex-wrap items-center gap-2 rounded-xl border border-[var(--av-border)] p-4 text-xs leading-5 text-[var(--av-text-muted)]"><ShieldCheck size={16} className="text-[var(--av-success)]" /> Platform-admin-only corporate records. Customer tenant data is not queried. Approval is not publication; no social, email or partner integrations are connected by this workspace.</footer>
      </div>
    </main>
  )
}

const inputClass = 'w-full rounded-lg border border-[var(--av-border)] bg-[var(--av-bg)] px-3 py-2 text-sm text-[var(--av-text)] outline-none focus:border-[var(--av-primary)]'
function Field({ label, children }: { label: string; children: ReactNode }) {
  return <label className="block space-y-1.5 text-xs font-medium text-[var(--av-text-muted)]"><span>{label}</span>{children}</label>
}
function Metric({ icon: Icon, label, value }: { icon: typeof Megaphone; label: string; value: number }) {
  return <div className="av-card flex items-center gap-3 p-4"><span className="grid h-10 w-10 place-items-center rounded-xl bg-[var(--av-primary-soft)] text-[var(--av-primary)]"><Icon size={18} /></span><div><div className="text-2xl font-semibold text-[var(--av-text)]">{value}</div><div className="text-xs text-[var(--av-text-muted)]">{label}</div></div></div>
}
function Detail({ label, value }: { label: string; value: string }) {
  return <div className="rounded-xl bg-[var(--av-surface)] p-3"><div className="text-[11px] uppercase tracking-wide text-[var(--av-text-faint)]">{label}</div><div className="mt-1 text-sm font-medium text-[var(--av-text)]">{value}</div></div>
}
function StatusPill({ status }: { status: string }) {
  return <span className="rounded-full bg-[var(--av-surface)] px-2 py-1 text-[10px] font-semibold uppercase tracking-wide text-[var(--av-text-muted)]">{status.replace('_', ' ')}</span>
}
