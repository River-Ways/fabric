import { useEffect, useRef, useState } from 'react'
import { useBusiness } from '../lib/BusinessContext'
import { useFeatureFlag, FEATURE_FLAG_KEYS } from '../lib/useFeatureFlag'
import { useAnalytics, ANALYTICS_EVENTS } from '../lib/analytics'
import { BetaBadge } from '../components/BetaTesterGate'
import { supabase } from '../lib/supabase'
import { useToast } from '../components/Toast'
import { Shield, Lock, Loader2, Plus, Trash2, Check } from 'lucide-react'

type ProviderType = 'saml' | 'oidc'

interface Provider {
  id: string
  name: string
  provider_type: ProviderType
  description: string | null
}

interface Connection {
  id?: string
  provider_id: string
  provider: Provider
  domain: string
  subdomain: string
  client_id: string
  sp_entity_id: string
  sp_acs_url: string
  sp_metadata_url: string
  status: string
}

const emptyConnection = (provider: Provider): Connection => ({
  provider_id: provider.id,
  provider,
  domain: '',
  subdomain: '',
  client_id: '',
  sp_entity_id: '',
  sp_acs_url: '',
  sp_metadata_url: '',
  status: 'pending',
})

export default function SSOSettings() {
  const { activeBusinessId, loading: businessLoading } = useBusiness()
  const businessId = activeBusinessId
  const requestId = useRef(0)
  const { track } = useAnalytics()
  const { showToast } = useToast()
  const ssoEnabled = useFeatureFlag(FEATURE_FLAG_KEYS.SSO)
  const [providers, setProviders] = useState<Provider[]>([])
  const [connections, setConnections] = useState<Connection[]>([])
  const [loading, setLoading] = useState(true)
  const [saving, setSaving] = useState(false)

  useEffect(() => {
    const request = ++requestId.current
    setProviders([])
    setConnections([])
    if (businessLoading) {
      setLoading(true)
      return () => { requestId.current++ }
    }
    if (!ssoEnabled || !businessId) {
      setLoading(false)
      return () => { requestId.current++ }
    }
    track(ANALYTICS_EVENTS.SETTINGS_SSO_VIEWED)
    void load()
    return () => { requestId.current++ }
  }, [ssoEnabled, track, businessId, businessLoading])

  const load = async () => {
    if (!businessId) return
    const request = requestId.current
    setLoading(true)
    const [{ data: providerRows, error: providerError }, { data: connectionRows, error: connectionError }] = await Promise.all([
      supabase.from('sso_providers').select('id,name,provider_type,description').eq('is_enabled', true).order('name'),
      supabase.from('sso_connections').select('id,provider_id,domain,subdomain,client_id,sp_entity_id,sp_acs_url,sp_metadata_url,status,provider:sso_providers(id,name,provider_type,description)').eq('business_id', businessId),
    ])
    if (request !== requestId.current) return
    if (providerError || connectionError) {
      console.error('Load SSO configuration failed:', providerError || connectionError)
      showToast('Could not load SSO configuration', 'error')
      setLoading(false)
      return
    }
    if (request === requestId.current) setProviders((providerRows || []) as Provider[])
    if (request === requestId.current) setConnections((connectionRows || []).map((row: any) => ({
      ...row,
      subdomain: row.subdomain || '',
      client_id: row.client_id || '',
      sp_entity_id: row.sp_entity_id || '',
      sp_acs_url: row.sp_acs_url || '',
      sp_metadata_url: row.sp_metadata_url || '',
    })))
    if (request === requestId.current) setLoading(false)
  }

  const add = (provider: Provider) => {
    if (connections.some(c => c.provider_id === provider.id)) return
    setConnections(prev => [...prev, emptyConnection(provider)])
  }

  const update = (id: string | undefined, providerId: string, patch: Partial<Connection>) => {
    setConnections(prev => prev.map(c => (c.id === id && c.provider_id === providerId) ? { ...c, ...patch } : c))
  }

  const remove = async (connection: Connection) => {
    if (!businessId) return
    if (!connection.id) {
      setConnections(prev => prev.filter(c => c !== connection))
      return
    }
    const { error } = await supabase.from('sso_connections').delete().eq('id', connection.id).eq('business_id', businessId)
    if (error) {
      showToast('Could not remove SSO connection', 'error')
      return
    }
    setConnections(prev => prev.filter(c => c.id !== connection.id))
    showToast('SSO connection removed', 'success')
  }

  const save = async () => {
    if (!businessId) return
    setSaving(true)
    try {
      for (const c of connections) {
        if (!c.domain.trim()) throw new Error('Each SSO connection needs an email domain')
        const payload = {
          business_id: businessId,
          provider_id: c.provider_id,
          domain: c.domain.trim().toLowerCase(),
          subdomain: c.subdomain.trim() || null,
          client_id: c.client_id.trim() || null,
          sp_entity_id: c.sp_entity_id.trim() || null,
          sp_acs_url: c.sp_acs_url.trim() || null,
          sp_metadata_url: c.sp_metadata_url.trim() || null,
          status: c.status || 'pending',
        }
        const { error } = await supabase.from('sso_connections').upsert(payload, { onConflict: 'business_id,provider_id' })
        if (error) throw error
      }
      await load()
      showToast('SSO configuration saved', 'success')
    } catch (err) {
      console.error('Save SSO configuration failed:', err)
      showToast(err instanceof Error ? err.message : 'Could not save SSO configuration', 'error')
    } finally {
      setSaving(false)
    }
  }

  if (!ssoEnabled) {
    return (
      <div className="pb-20">
        <div className="flex items-center justify-between mb-6">
          <div>
            <h1 className="text-xl font-medium text-black">Single Sign-On</h1>
            <p className="text-sm text-black/60 mt-0.5">Enterprise identity provider integration</p>
          </div>
          <BetaBadge />
        </div>
        <div className="bg-white rounded-2xl border border-black/[0.06] p-8">
          <div className="flex items-start gap-4">
            <Lock className="w-6 h-6 mt-1 text-[var(--av-primary)]" />
            <div>
              <h2 className="font-semibold mb-2">Enterprise SSO is not enabled</h2>
              <p className="text-sm text-black/60 leading-relaxed">
                The configuration surface is retained for enterprise rollout, but authentication is not advertised as active until the SSO provider flow and provisioning path are fully verified.
              </p>
            </div>
          </div>
        </div>
      </div>
    )
  }

  return (
    <div className="pb-20">
      <div className="flex items-center justify-between mb-6">
        <div>
          <h1 className="text-xl font-medium text-black">Single Sign-On</h1>
          <p className="text-sm text-black/60 mt-0.5">Configure an enterprise SSO connection</p>
        </div>
        <BetaBadge />
      </div>

      <div className="bg-[var(--av-primary-soft)] border border-[var(--av-primary)]/30 rounded-xl p-4 mb-6">
        <div className="flex items-start gap-3">
          <Shield size={20} className="text-[var(--av-primary)] shrink-0 mt-0.5" />
          <p className="text-sm text-[var(--av-primary)]">
            Configuration is stored against the business connection model. Enabling a connection does not by itself activate authentication; the Supabase Auth provider and provisioning flow must also be configured and verified.
          </p>
        </div>
      </div>

      <div className="bg-white rounded-2xl border border-black/[0.06] p-6 mb-6">
        <h2 className="font-medium mb-3">Add a provider</h2>
        <div className="flex flex-wrap gap-2">
          {providers.map(provider => {
            const added = connections.some(c => c.provider_id === provider.id)
            return (
              <button key={provider.id} onClick={() => add(provider)} disabled={added} className="flex items-center gap-2 px-4 py-2 rounded-lg border border-black/[0.08] text-sm font-medium hover:bg-black/[0.03] disabled:opacity-40">
                <Plus size={15} /> {provider.name} {added && <Check size={14} className="text-[var(--av-success)]" />}
              </button>
            )
          })}
        </div>
      </div>

      {loading ? (
        <div className="flex items-center justify-center py-12 text-black/50"><Loader2 size={20} className="animate-spin mr-2" />Loading configuration…</div>
      ) : connections.length === 0 ? (
        <div className="bg-white rounded-2xl border border-black/[0.06] p-12 text-center text-black/50">No SSO connections configured.</div>
      ) : (
        <div className="space-y-4">
          {connections.map(c => (
            <div key={c.id || c.provider_id} className="bg-white rounded-2xl border border-black/[0.06] p-6">
              <div className="flex items-center justify-between mb-4">
                <div>
                  <h3 className="font-medium">{c.provider.name}</h3>
                  <p className="text-xs text-black/50">{c.provider.provider_type.toUpperCase()} • {c.status}</p>
                </div>
                <button onClick={() => void remove(c)} className="p-2 hover:bg-[var(--av-danger-soft)] rounded-lg text-[var(--av-danger)]" title="Remove"><Trash2 size={16} /></button>
              </div>
              <div className="grid md:grid-cols-2 gap-4">
                <label className="text-sm font-medium">Email domain<input value={c.domain} onChange={e => update(c.id, c.provider_id, { domain: e.target.value })} placeholder="acme.com" className="mt-1 w-full px-3 py-2 border border-black/[0.1] rounded-lg" /></label>
                <label className="text-sm font-medium">Subdomain (optional)<input value={c.subdomain} onChange={e => update(c.id, c.provider_id, { subdomain: e.target.value })} placeholder="login" className="mt-1 w-full px-3 py-2 border border-black/[0.1] rounded-lg" /></label>
                {c.provider.provider_type === 'oidc' && <label className="text-sm font-medium">Client ID<input value={c.client_id} onChange={e => update(c.id, c.provider_id, { client_id: e.target.value })} className="mt-1 w-full px-3 py-2 border border-black/[0.1] rounded-lg" /></label>}
                <label className="text-sm font-medium">SP Entity ID<input value={c.sp_entity_id} onChange={e => update(c.id, c.provider_id, { sp_entity_id: e.target.value })} className="mt-1 w-full px-3 py-2 border border-black/[0.1] rounded-lg" /></label>
                <label className="text-sm font-medium">SP ACS URL<input value={c.sp_acs_url} onChange={e => update(c.id, c.provider_id, { sp_acs_url: e.target.value })} className="mt-1 w-full px-3 py-2 border border-black/[0.1] rounded-lg" /></label>
                <label className="text-sm font-medium">SP metadata URL<input value={c.sp_metadata_url} onChange={e => update(c.id, c.provider_id, { sp_metadata_url: e.target.value })} className="mt-1 w-full px-3 py-2 border border-black/[0.1] rounded-lg" /></label>
              </div>
            </div>
          ))}
          <div className="flex justify-end">
            <button onClick={() => void save()} disabled={saving} className="flex items-center gap-2 px-5 py-2.5 bg-[var(--av-primary)] text-white rounded-lg font-medium disabled:opacity-50">
              {saving ? <Loader2 size={18} className="animate-spin" /> : <Check size={18} />} {saving ? 'Saving…' : 'Save SSO configuration'}
            </button>
          </div>
        </div>
      )}
    </div>
  )
}
