import { supabase } from './supabase'

export interface AiMemoryEntry {
  id: string
  business_id: string
  subject_type: string
  subject_id: string | null
  predicate: string
  object_text: string | null
  object_id: string | null
  source_type: string
  source_id: string | null
  confidence: number
  valid_from: string | null
  valid_to: string | null
  metadata: Record<string, unknown>
  deleted_at: string | null
  created_at: string
  updated_at: string
}

export async function rememberBusinessFact(input: {
  businessId: string
  subjectType: string
  subjectId?: string | null
  predicate: string
  objectText?: string | null
  objectId?: string | null
  sourceType: string
  sourceId?: string | null
  confidence?: number
  validFrom?: string | null
  validTo?: string | null
  metadata?: Record<string, unknown>
}): Promise<string> {
  const { data, error } = await supabase.rpc('record_ai_memory', {
    p_business_id: input.businessId,
    p_subject_type: input.subjectType,
    p_subject_id: input.subjectId ?? null,
    p_predicate: input.predicate,
    p_object_text: input.objectText ?? null,
    p_object_id: input.objectId ?? null,
    p_source_type: input.sourceType,
    p_source_id: input.sourceId ?? null,
    p_confidence: input.confidence ?? 1,
    p_valid_from: input.validFrom ?? null,
    p_valid_to: input.validTo ?? null,
    p_metadata: input.metadata ?? {},
  })
  if (error) throw error
  return data as string
}

export async function recallBusinessMemory(
  businessId: string,
  filters: { subjectType?: string; subjectId?: string; predicate?: string } = {},
  limit = 50,
): Promise<AiMemoryEntry[]> {
  let query = supabase
    .from('ai_memory_entries')
    .select('*')
    .eq('business_id', businessId)
    .is('deleted_at', null)
    .order('created_at', { ascending: false })
    .limit(limit)

  if (filters.subjectType) query = query.eq('subject_type', filters.subjectType)
  if (filters.subjectId) query = query.eq('subject_id', filters.subjectId)
  if (filters.predicate) query = query.eq('predicate', filters.predicate)

  const { data, error } = await query
  if (error) throw error
  return (data ?? []) as AiMemoryEntry[]
}
