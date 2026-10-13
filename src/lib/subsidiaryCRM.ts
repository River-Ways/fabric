import { supabase } from './supabase'
import { DEFAULT_CRM_STAGES } from './crmStageDefaults'

export interface CRMStage {
  id: string
  business_id: string
  name: string
  stage_key: string
  position: number
  probability: number
  color: string | null
  is_closed: boolean
  is_won: boolean
}

export interface CRMConfiguration {
  business_id: string
  lead_sources: string[]
  customer_types: string[]
  custom_fields: Record<string, unknown>
  automation_rules: Record<string, unknown>[]
}

export async function getSubsidiaryCRMConfiguration(businessId: string) {
  if (!businessId) throw new Error('A subsidiary/business id is required')

  const [configResult, stagesResult] = await Promise.all([
    supabase
      .from('crm_configurations')
      .select('business_id, lead_sources, customer_types, custom_fields, automation_rules')
      .eq('business_id', businessId)
      .maybeSingle(),
    supabase
      // The table stores `key` and `stage_type`; there is no stage_key/is_closed/
      // is_won column. Selecting them failed the whole query, so the subsidiary
      // pipeline never loaded. Map the real columns to the CRMStage shape here.
      .from('crm_pipeline_stages')
      .select('id, business_id, name, key, position, probability, color, stage_type')
      .eq('business_id', businessId)
      .order('position', { ascending: true }),
  ])

  if (configResult.error) throw configResult.error
  if (stagesResult.error) throw stagesResult.error

  const stages: CRMStage[] = ((stagesResult.data ?? []) as any[]).map((s) => ({
    id: s.id,
    business_id: s.business_id,
    name: s.name,
    stage_key: s.key,
    position: s.position,
    probability: s.probability,
    color: s.color,
    is_closed: s.stage_type === 'won' || s.stage_type === 'lost',
    is_won: s.stage_type === 'won',
  }))

  return {
    config: (configResult.data ?? {
      business_id: businessId,
      lead_sources: [],
      customer_types: [],
      custom_fields: {},
      automation_rules: [],
    }) as CRMConfiguration,
    stages,
  }
}

/** Create the default pipeline only when this subsidiary has none. */
export async function ensureSubsidiaryPipeline(businessId: string) {
  if (!businessId) throw new Error('A subsidiary/business id is required')

  const { data: existing, error: readError } = await supabase
    .from('crm_pipeline_stages')
    .select('id')
    .eq('business_id', businessId)
    .limit(1)

  if (readError) throw readError
  if (existing?.length) return

  const { error } = await supabase.from('crm_pipeline_stages').insert(
    DEFAULT_CRM_STAGES.map((stage) => ({
      business_id: businessId,
      key: stage.key,
      name: stage.name,
      position: stage.sort_order,
      probability: stage.probability,
      color: stage.color,
      stage_type: stage.key === 'won' ? 'won' : stage.key === 'lost' ? 'lost' : 'open',
    })),
  )

  if (error) throw error
}
