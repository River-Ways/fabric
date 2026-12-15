import { supabase } from './supabase'

export interface BusinessMemoryItem {
  chunk_id: string
  source_type: string
  source_id: string
  chunk_index: number
  title: string
  content: string
  metadata: Record<string, unknown>
  similarity: number
  match_mode?: 'semantic' | 'text'
}

export interface BusinessMemorySearchResult {
  success: true
  search_mode?: 'semantic' | 'text' | 'mixed'
  results: BusinessMemoryItem[]
}

export interface BusinessMemoryIndexResult {
  success: true
  item: {
    id: string
    source_type: 'manual_note'
    source_id: string
    title: string
    updated_at: string
  }
}

/**
 * Index a user-submitted business note for semantic retrieval.
 * The Edge Function validates this selected business against the caller's
 * server-resolved accessible-business list and direct staff membership.
 */
export async function indexBusinessMemoryNote(input: {
  businessId: string
  sourceId: string
  title: string
  content: string
}): Promise<BusinessMemoryIndexResult> {
  const sourceId = input.sourceId.trim()
  const title = input.title.trim()
  const content = input.content.trim()
  if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(sourceId)) {
    throw new Error('A valid note identifier is required.')
  }
  if (!title || title.length > 180 || content.length < 20 || content.length > 12000) {
    throw new Error('A title and 20–12,000 characters of note content are required.')
  }
  const { data, error } = await supabase.functions.invoke<BusinessMemoryIndexResult>('business-memory', {
    body: { operation: 'index_manual_note', business_id: input.businessId, source_id: sourceId, title, content },
  })
  if (error) throw new Error(error.message || 'Unable to index business note.')
  if (!data?.success || !data.item?.id) throw new Error('Business memory returned an invalid indexing response.')
  return data
}

/** Search business memory using the current user's tenant-scoped session. */
export async function searchBusinessMemory(
  query: string,
  businessId: string,
  limit = 8,
): Promise<BusinessMemorySearchResult> {
  const normalizedQuery = query.trim()
  if (normalizedQuery.length < 3 || normalizedQuery.length > 2000) {
    throw new Error('Search query must contain 3–2,000 characters.')
  }
  const boundedLimit = Math.min(Math.max(Math.trunc(limit) || 8, 1), 20)
  const { data, error } = await supabase.functions.invoke<BusinessMemorySearchResult>('business-memory', {
    body: { operation: 'search', business_id: businessId, query: normalizedQuery, limit: boundedLimit },
  })
  if (error) throw new Error(error.message || 'Unable to search business memory.')
  if (!data?.success || !Array.isArray(data.results)) throw new Error('Business memory returned an invalid search response.')
  return data
}

/** Delete a manual business-memory note created by the current user. */
export async function deleteBusinessMemoryNote(sourceId: string, businessId: string): Promise<{ success: true; deleted: boolean }> {
  const normalizedId = sourceId.trim()
  if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(normalizedId)) {
    throw new Error('A valid note identifier is required.')
  }
  const { data, error } = await supabase.functions.invoke<{ success: true; deleted: boolean }>('business-memory', {
    body: { operation: 'delete_manual_note', business_id: businessId, source_id: normalizedId },
  })
  if (error) throw new Error(error.message || 'Unable to delete business-memory note.')
  if (!data?.success || typeof data.deleted !== 'boolean') throw new Error('Business memory returned an invalid deletion response.')
  return data
}
