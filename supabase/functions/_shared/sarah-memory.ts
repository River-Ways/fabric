import type { SupabaseClient } from 'https://esm.sh/@supabase/supabase-js@2'

export type SarahMemory = {
  id: string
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
  created_at: string
}

export async function recallSarahMemory(client: SupabaseClient, businessId: string, question: string, limit = 20): Promise<SarahMemory[]> {
  const terms = question.toLowerCase().split(/[^a-z0-9]+/).filter(Boolean).slice(0, 8)
  let query = client.from('ai_memory_entries').select('id,subject_type,subject_id,predicate,object_text,object_id,source_type,source_id,confidence,valid_from,valid_to,metadata,created_at').eq('business_id', businessId).is('deleted_at', null).order('created_at', { ascending: false }).limit(limit)
  if (terms.length) query = query.or(terms.map(term => `predicate.ilike.%${term}%,object_text.ilike.%${term}%`).join(','))
  const { data, error } = await query
  if (error) return []
  return (data ?? []) as SarahMemory[]
}

export function memoryContext(memories: SarahMemory[]): string[] {
  return memories.map(memory => {
    const value = memory.object_text ?? memory.object_id ?? 'unknown'
    return `[${memory.source_type}] ${memory.subject_type}${memory.subject_id ? ':' + memory.subject_id : ''} — ${memory.predicate}: ${value} (confidence ${memory.confidence})`
  })
}
