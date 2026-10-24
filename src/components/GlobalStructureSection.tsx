import { useEffect, useMemo, useRef, useState, type ReactNode } from 'react'
import { formatCurrency, formatNumber } from '../lib/format'
import { Building2, Globe2, Landmark, MapPin, RefreshCw } from 'lucide-react'
import { supabase } from '../lib/supabase'
import { useBusiness } from '../lib/BusinessContext'
import { useAuth } from '../lib/AuthContext'
import { AvenizeState } from './AvenizeState'

type ConsolidatedMetric = {
  business_id: string
  business_name: string
  entity_type: string
  parent_business_id: string | null
  currency_code: string
  paid_revenue: number
  cash_income: number
  cash_expense: number
  net_cash: number
  open_pipeline: number
  won_pipeline: number
  overdue_invoice_balance: number
}

type Row = {
  organization_id: string
  business_id: string
  business_name: string
  entity_type: string
  parent_business_id: string | null
  legal_entity_id: string | null
  legal_name: string | null
  operating_unit_id: string | null
  operating_unit_code: string | null
  operating_unit_name: string | null
  unit_type: string | null
  parent_operating_unit_id: string | null
  location_id: string | null
  location_name: string | null
  country_code: string | null
  timezone: string | null
}

export default function GlobalStructureSection() {
  const { activeBusinessId } = useBusiness()
  const { session } = useAuth()
  const [membershipRole, setMembershipRole] = useState<string | null>(null)
  const canManage = membershipRole === 'group_owner' || membershipRole === 'group_admin'
  const [organizationId, setOrganizationId] = useState<string | null>(null)
  const [orgConfig, setOrgConfig] = useState<{ country_code: string | null; default_currency_code: string | null; default_timezone: string | null }>({ country_code: null, default_currency_code: null, default_timezone: null })
  const [rows, setRows] = useState<Row[]>([])
  const [legalEntityOptions, setLegalEntityOptions] = useState<Array<{ id: string; legal_name: string }>>([])
  const [unitOptions, setUnitOptions] = useState<Array<{ id: string; name: string; code: string }>>([])
  const [consolidationCount, setConsolidationCount] = useState(0)
  const [metrics, setMetrics] = useState<ConsolidatedMetric[]>([])
  const [metricsDays, setMetricsDays] = useState(90)
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState<string | null>(null)
  const [showEntityForm, setShowEntityForm] = useState(false)
  const [showUnitForm, setShowUnitForm] = useState(false)
  const [saving, setSaving] = useState(false)

  const loadSequence = useRef(0)

  async function load() {
    const sequence = ++loadSequence.current
    if (!activeBusinessId) {
      setMembershipRole(null)
      setOrganizationId(null)
      setRows([])
      setLegalEntityOptions([])
      setUnitOptions([])
      setMetrics([])
      setConsolidationCount(0)
      setLoading(false)
      return
    }
    setLoading(true)
    setError(null)
    // Clear the previous business's role before resolving the next membership.
    // Authorization presentation must never carry over across workspace switches.
    setMembershipRole(null)
    const { data: business, error: businessError } = await supabase
      .from('businesses')
      .select('organization_id')
      .eq('id', activeBusinessId)
      .maybeSingle()
    if (sequence !== loadSequence.current) return
    if (businessError || !business?.organization_id) {
      setError(businessError?.message ?? 'Could not resolve the organization.')
      setLoading(false)
      return
    }
    setOrganizationId(business.organization_id)
    const { data: organization } = await supabase
      .from('organizations')
      .select('country_code, default_currency_code, default_timezone')
      .eq('id', business.organization_id)
      .maybeSingle()
    if (sequence !== loadSequence.current) return
    setOrgConfig(organization ?? { country_code: null, default_currency_code: null, default_timezone: null })
    // This read controls which management actions are presented. A failed
    // membership lookup must not be silently treated as an ordinary member:
    // surface the failure and keep the management controls unavailable.
    if (session?.user?.id) {
      const { data: membership, error: membershipError } = await supabase
        .from('organization_memberships')
        .select('role')
        .eq('organization_id', business.organization_id)
        .eq('user_id', session.user.id)
        .eq('is_active', true)
        .maybeSingle()
      if (sequence !== loadSequence.current) return
      // Fail closed on a MISSING row as well as an errored query: an absent
      // membership must not be silently downgraded to "member with no role".
      if (membershipError || !membership) {
        setMembershipRole(null)
        setError(membershipError?.message ?? 'Your organization membership could not be verified. Please retry.')
        setLoading(false)
        return
      }
      setMembershipRole(membership.role)
    } else {
      setMembershipRole(null)
      setError('Please sign in to verify your organization access.')
      setLoading(false)
      return
    }
    const [legalEntitiesResult, unitsResult, consolidationResult, metricsResult] = await Promise.all([
      supabase.from('legal_entities').select('id, legal_name').eq('organization_id', business.organization_id).eq('status', 'active').order('legal_name'),
      supabase.from('operating_units').select('id, name, code').eq('organization_id', business.organization_id).eq('status', 'active').order('name'),
      supabase.rpc('get_organization_consolidation_scope', { p_organization_id: business.organization_id }),
      supabase.rpc('get_organization_consolidated_metrics', { p_organization_id: business.organization_id, p_days: metricsDays }),
    ])
    if (sequence !== loadSequence.current) return
    // Do not render incomplete organization data as if it were a complete,
    // verified structure. Keep management unavailable until all required reads
    // succeed; the database policies/RPCs remain the authorization boundary.
    if (legalEntitiesResult.error || unitsResult.error || consolidationResult.error || metricsResult.error) {
      setMembershipRole(null)
      setError('We could not load the complete organization structure. No management actions are available until you retry.')
      setLoading(false)
      return
    }
    const legalEntitiesData = legalEntitiesResult.data
    const unitData = unitsResult.data
    const consolidationData = consolidationResult.data
    const metricsData = metricsResult.data
    setConsolidationCount(consolidationData?.length ?? 0)
    setMetrics((metricsData ?? []) as ConsolidatedMetric[])
    setLegalEntityOptions(legalEntitiesData ?? [])
    setUnitOptions(unitData ?? [])
    const { data, error: structureError } = await supabase.rpc('get_organization_operating_structure', {
      p_organization_id: business.organization_id,
    })
    if (sequence !== loadSequence.current) return
    if (structureError) setError(structureError.message)
    else setRows((data ?? []) as Row[])
    setLoading(false)
  }

  useEffect(() => { load() }, [activeBusinessId, session?.user?.id, metricsDays])

  const legalEntities = useMemo(() => new Map(rows.filter(r => r.legal_entity_id).map(r => [r.legal_entity_id, r.legal_name])), [rows])
  const operatingUnits = useMemo(() => new Map(rows.filter(r => r.operating_unit_id).map(r => [r.operating_unit_id, r.operating_unit_name])), [rows])
  const locations = useMemo(() => new Map(rows.filter(r => r.location_id).map(r => [r.location_id, r.location_name])), [rows])

  async function saveLegalEntity(e: React.FormEvent<HTMLFormElement>) {
    e.preventDefault()
    if (!organizationId || !canManage) return
    const form = new FormData(e.currentTarget)
    setSaving(true); setError(null)
    const { error: saveError } = await supabase.from('legal_entities').insert({
      organization_id: organizationId,
      business_id: null,
      legal_name: String(form.get('legal_name') || '').trim(),
      registration_number: String(form.get('registration_number') || '').trim() || null,
      tax_identifier: String(form.get('tax_identifier') || '').trim() || null,
      country_code: String(form.get('country_code') || orgConfig.country_code || 'NG').trim().toUpperCase(),
      currency_code: String(form.get('currency_code') || orgConfig.default_currency_code || 'NGN').trim().toUpperCase(),
      timezone: String(form.get('timezone') || orgConfig.default_timezone || 'Africa/Lagos').trim(),
    })
    setSaving(false)
    if (saveError) setError(saveError.message)
    else { setShowEntityForm(false); await load() }
  }

  async function saveOperatingUnit(e: React.FormEvent<HTMLFormElement>) {
    e.preventDefault()
    if (!organizationId || !canManage) return
    const form = new FormData(e.currentTarget)
    setSaving(true); setError(null)
    const { error: saveError } = await supabase.from('operating_units').insert({
      organization_id: organizationId,
      business_id: activeBusinessId,
      legal_entity_id: String(form.get('legal_entity_id') || '').trim() || null,
      parent_operating_unit_id: String(form.get('parent_operating_unit_id') || '').trim() || null,
      code: String(form.get('code') || '').trim().toUpperCase(),
      name: String(form.get('name') || '').trim(),
      unit_type: String(form.get('unit_type') || 'branch'),
    })
    setSaving(false)
    if (saveError) setError(saveError.message)
    else { setShowUnitForm(false); await load() }
  }

  if (loading) return <AvenizeState kind="loading" title="Loading global structure" description="Resolving your organization, legal entities and operating units." />
  if (error) return <AvenizeState kind="error" title="Global structure unavailable" description={error} action={{ label: 'Retry', onClick: load }} />

  return (
    <div className="space-y-5">
      <div className="flex items-start justify-between gap-4">
        <div>
          <p className="text-xs uppercase tracking-wider font-semibold text-[var(--av-primary)] mb-1">Global operating model</p>
          <h2 className="text-xl font-bold">Organization → legal entity → operating unit → location</h2>
          <p className="text-sm text-[var(--av-text-muted)] mt-1">
            The global structure is separate from the runtime business tenant, so subsidiaries and branches can report without collapsing legal identity.
          </p>
        </div>
        <button onClick={load} className="p-2 rounded-lg border border-black/10" aria-label="Refresh global structure" title="Refresh">
          <RefreshCw size={16} />
        </button>
      </div>

      {(showEntityForm || showUnitForm) && canManage && (
        <div className="grid md:grid-cols-2 gap-4">
          {showEntityForm && (
            <form onSubmit={saveLegalEntity} className="rounded-2xl border border-black/[0.07] bg-white p-4 space-y-3">
              <h3 className="font-semibold text-sm">New legal entity</h3>
              <p className="text-xs text-black/50">Create the legal identity first; map it to a business through its operating unit.</p>
              <input name="legal_name" required placeholder="Legal name" className="w-full px-3 py-2 rounded-lg border border-black/10 text-sm" />
              <div className="grid grid-cols-2 gap-2">
                <input name="registration_number" placeholder="Registration number" className="px-3 py-2 rounded-lg border border-black/10 text-sm" />
                <input name="tax_identifier" placeholder="Tax identifier" className="px-3 py-2 rounded-lg border border-black/10 text-sm" />
              </div>
              <div className="grid grid-cols-3 gap-2">
                <input name="country_code" placeholder="Country (ISO 3166-1)" className="px-3 py-2 rounded-lg border border-black/10 text-sm" />
                <input name="currency_code" placeholder="Currency (ISO 4217)" className="px-3 py-2 rounded-lg border border-black/10 text-sm" />
                <input name="timezone" placeholder="IANA timezone" className="px-3 py-2 rounded-lg border border-black/10 text-sm" />
              </div>
              <button disabled={saving} className="px-3 py-2 rounded-lg bg-[var(--av-primary)] text-white text-sm">{saving ? 'Saving…' : 'Create legal entity'}</button>
            </form>
          )}
          {showUnitForm && (
            <form onSubmit={saveOperatingUnit} className="rounded-2xl border border-black/[0.07] bg-white p-4 space-y-3">
              <h3 className="font-semibold text-sm">New operating unit</h3>
              <input name="name" required placeholder="Unit name" className="w-full px-3 py-2 rounded-lg border border-black/10 text-sm" />
              <input name="code" required placeholder="Code, e.g. LAGOS-HQ" className="w-full px-3 py-2 rounded-lg border border-black/10 text-sm" />
              <select name="legal_entity_id" className="w-full px-3 py-2 rounded-lg border border-black/10 text-sm" defaultValue="">
                <option value="">No legal entity mapping</option>
                {legalEntityOptions.map((entity) => <option key={entity.id} value={entity.id}>{entity.legal_name}</option>)}
              </select>
              <select name="parent_operating_unit_id" className="w-full px-3 py-2 rounded-lg border border-black/10 text-sm" defaultValue="">
                <option value="">Top-level unit</option>
                {unitOptions.map((unit) => <option key={unit.id} value={unit.id}>{unit.name} ({unit.code})</option>)}
              </select>
              <select name="unit_type" defaultValue="branch" className="w-full px-3 py-2 rounded-lg border border-black/10 text-sm">
                <option value="business">Business</option><option value="division">Division</option><option value="department">Department</option><option value="branch">Branch</option><option value="cost_center">Cost center</option><option value="profit_center">Profit center</option>
              </select>
              <button disabled={saving} className="px-3 py-2 rounded-lg bg-[var(--av-primary)] text-white text-sm">{saving ? 'Saving…' : 'Create operating unit'}</button>
            </form>
          )}
        </div>
      )}

      <div className="grid sm:grid-cols-2 lg:grid-cols-4 gap-3">
        <Summary icon={<Landmark size={17} />} label="Legal entities" value={legalEntities.size} />
        <Summary icon={<Building2 size={17} />} label="Operating units" value={operatingUnits.size} />
        <Summary icon={<MapPin size={17} />} label="Mapped locations" value={locations.size} />
        <Summary icon={<Globe2 size={17} />} label="Reporting scope" value={consolidationCount} />
      </div>

      {canManage && (
        <div className="rounded-2xl border border-black/[0.07] bg-white p-4 space-y-4">
          <div className="flex items-start justify-between gap-3">
            <div>
              <h3 className="font-semibold text-sm">Consolidated business view</h3>
              <p className="text-xs text-black/45 mt-1">Owner/admin reporting across the organization. Figures stay separated by currency; Avenize never adds unlike currencies.</p>
            </div>
            <select value={metricsDays} onChange={(e) => setMetricsDays(Number(e.target.value))} className="px-2 py-1.5 rounded-lg border border-black/10 text-xs">
              <option value={30}>30 days</option><option value={90}>90 days</option><option value={365}>365 days</option>
            </select>
          </div>
          {metrics.length === 0 ? (
            <div className="text-sm text-black/45 py-4">No consolidated business metrics are available for this organization yet.</div>
          ) : (
            <div className="overflow-x-auto">
              <table className="w-full text-sm">
                <thead><tr className="text-left text-xs text-black/45 border-b border-black/[0.06]">
                  <th className="py-2 pr-3">Business</th><th className="py-2 pr-3">Currency</th><th className="py-2 pr-3">Paid revenue</th><th className="py-2 pr-3">Net cash</th><th className="py-2 pr-3">Open pipeline</th><th className="py-2">Overdue</th>
                </tr></thead>
                <tbody>{metrics.map((m) => (
                  <tr key={m.business_id} className="border-b border-black/[0.04] last:border-0">
                    <td className="py-3 pr-3 font-medium">{m.business_name}</td>
                    <td className="py-3 pr-3">{m.currency_code}</td>
                    <td className="py-3 pr-3">{formatMetric(m.paid_revenue, m.currency_code)}</td>
                    <td className="py-3 pr-3">{formatMetric(m.net_cash, m.currency_code)}</td>
                    <td className="py-3 pr-3">{formatMetric(m.open_pipeline, m.currency_code)}</td>
                    <td className="py-3">{formatMetric(m.overdue_invoice_balance, m.currency_code)}</td>
                  </tr>
                ))}</tbody>
              </table>
            </div>
          )}
        </div>
      )}

      <div className="rounded-2xl border border-black/[0.07] overflow-hidden bg-white">
        <div className="px-4 py-3 border-b border-black/[0.06] flex items-center gap-2">
          <Globe2 size={16} className="text-[var(--av-primary)]" />
          <span className="font-semibold text-sm">Global structure</span>
          {organizationId && <span className="ml-auto text-[10px] text-black/35 font-mono">{organizationId.slice(0, 8)}…</span>}
        </div>
        {rows.length === 0 ? (
          <div className="p-8 text-center text-sm text-black/50">No operating structure is available for this organization.</div>
        ) : (
          <div className="divide-y divide-black/[0.06]">
            {rows.map((row) => (
              <div key={row.operating_unit_id ?? `${row.business_id}-business`} className="p-4 grid md:grid-cols-[1.4fr_1fr_1fr_1fr] gap-4 items-center">
                <div>
                  <div className="font-medium">{row.business_name}</div>
                  <div className="text-xs text-black/45 mt-0.5 capitalize">{row.entity_type.replace('_', ' ')}</div>
                </div>
                <div>
                  <div className="text-[10px] uppercase tracking-wider text-black/40">Legal entity</div>
                  <div className="text-sm mt-0.5">{row.legal_name ?? 'Not mapped'}</div>
                </div>
                <div>
                  <div className="text-[10px] uppercase tracking-wider text-black/40">Operating unit</div>
                  <div className="text-sm mt-0.5">{row.operating_unit_name ?? 'Not mapped'}</div>
                  {row.operating_unit_code && <div className="text-[10px] text-black/40 font-mono">{row.operating_unit_code}</div>}
                  {row.parent_operating_unit_id && <div className="text-[10px] text-black/40">Parent unit linked</div>}
                </div>
                <div>
                  <div className="text-[10px] uppercase tracking-wider text-black/40">Location</div>
                  <div className="text-sm mt-0.5">{row.location_name ?? 'Not mapped'}</div>
                  <div className="text-[10px] text-black/40">{row.country_code ?? '—'}{row.timezone ? ` · ${row.timezone}` : ''}</div>
                </div>
              </div>
            ))}
          </div>
        )}
      </div>
    </div>
  )
}

function Summary({ icon, label, value }: { icon: ReactNode; label: string; value: number }) {
  return (
    <div className="rounded-xl border border-black/[0.07] bg-white p-4">
      <div className="w-8 h-8 rounded-lg bg-[var(--av-primary-subtle)] flex items-center justify-center text-[var(--av-primary)] mb-3">{icon}</div>
      <div className="text-2xl font-bold">{value}</div>
      <div className="text-xs text-black/50">{label}</div>
    </div>
  )
}

function formatMetric(value: number, currency: string) {
  try { return formatCurrency(value ?? 0, currency, { maximumFractionDigits: 0 }) } catch { return `${currency} ${formatNumber(Number(value ?? 0))}` }
}
