import { useEffect, useMemo, useState, type ReactNode } from 'react'
import { Building2, Globe2, Landmark, MapPin, RefreshCw } from 'lucide-react'
import { supabase } from '../lib/supabase'
import { useBusiness } from '../lib/BusinessContext'
import { AvenizeState } from './AvenizeState'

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
  location_id: string | null
  location_name: string | null
  country_code: string | null
  timezone: string | null
}

export default function GlobalStructureSection() {
  const { activeBusinessId } = useBusiness()
  const [organizationId, setOrganizationId] = useState<string | null>(null)
  const [rows, setRows] = useState<Row[]>([])
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState<string | null>(null)

  async function load() {
    if (!activeBusinessId) return
    setLoading(true)
    setError(null)
    const { data: business, error: businessError } = await supabase
      .from('businesses')
      .select('organization_id')
      .eq('id', activeBusinessId)
      .maybeSingle()
    if (businessError || !business?.organization_id) {
      setError(businessError?.message ?? 'Could not resolve the organization.')
      setLoading(false)
      return
    }
    setOrganizationId(business.organization_id)
    const { data, error: structureError } = await supabase.rpc('get_organization_operating_structure', {
      p_organization_id: business.organization_id,
    })
    if (structureError) setError(structureError.message)
    else setRows((data ?? []) as Row[])
    setLoading(false)
  }

  useEffect(() => { load() }, [activeBusinessId])

  const legalEntities = useMemo(() => new Map(rows.filter(r => r.legal_entity_id).map(r => [r.legal_entity_id, r.legal_name])), [rows])
  const operatingUnits = useMemo(() => new Map(rows.filter(r => r.operating_unit_id).map(r => [r.operating_unit_id, r.operating_unit_name])), [rows])
  const locations = useMemo(() => new Map(rows.filter(r => r.location_id).map(r => [r.location_id, r.location_name])), [rows])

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

      <div className="grid sm:grid-cols-3 gap-3">
        <Summary icon={<Landmark size={17} />} label="Legal entities" value={legalEntities.size} />
        <Summary icon={<Building2 size={17} />} label="Operating units" value={operatingUnits.size} />
        <Summary icon={<MapPin size={17} />} label="Mapped locations" value={locations.size} />
      </div>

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
              <div key={row.business_id} className="p-4 grid md:grid-cols-[1.4fr_1fr_1fr_1fr] gap-4 items-center">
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
