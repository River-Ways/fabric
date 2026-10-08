import { supabase } from './supabase'

export type BusinessObjectViewType = 'table' | 'kanban' | 'calendar' | 'list'
export type BusinessObjectFieldType =
  | 'text' | 'long_text' | 'number' | 'currency' | 'date' | 'datetime'
  | 'boolean' | 'select' | 'multi_select' | 'email' | 'phone' | 'url' | 'relation'

export interface BusinessObjectDefinition {
  id: string
  business_id: string
  key: string
  label: string
  plural_label: string
  description: string | null
  icon: string | null
  source_table: string
  open_record_in: 'side_panel' | 'record_page'
  is_system: boolean
  is_enabled: boolean
  metadata: Record<string, unknown>
}

export interface BusinessObjectField {
  id: string
  business_object_id: string
  key: string
  label: string
  field_type: BusinessObjectFieldType
  required: boolean
  is_system: boolean
  is_visible: boolean
  is_filterable: boolean
  is_sortable: boolean
  options: unknown[]
  validation: Record<string, unknown>
  position: number
  metadata: Record<string, unknown>
}

export interface BusinessObjectRelation {
  id: string
  business_id: string
  source_object_id: string
  target_object_id: string
  source_field_id: string | null
  target_field_id: string | null
  relation_type: 'many_to_one' | 'one_to_many' | 'many_to_many'
  label: string | null
  inverse_label: string | null
  metadata: Record<string, unknown>
}

export interface BusinessObjectView {
  id: string
  business_id: string
  business_object_id: string
  owner_user_id: string | null
  name: string
  view_type: BusinessObjectViewType
  columns: unknown[]
  filters: unknown[]
  sorts: unknown[]
  group_by: unknown
  is_shared: boolean
  is_default: boolean
  position: number
  metadata: Record<string, unknown>
}

function scope<T extends { business_id: string }>(rows: T[] | null | undefined, businessId: string): T[] {
  return (rows ?? []).filter(row => row.business_id === businessId)
}

/**
 * Runtime access layer for the structural object model. It deliberately does
 * not query source records: domain tables remain the system of record.
 */
export async function fetchBusinessObjects(businessId: string): Promise<BusinessObjectDefinition[]> {
  const { data, error } = await supabase
    .from('business_objects')
    .select('*')
    .eq('business_id', businessId)
    .eq('is_enabled', true)
    .order('label')
  if (error) throw error
  return scope(data as BusinessObjectDefinition[] | null, businessId)
}

export async function fetchBusinessObjectFields(
  businessId: string,
  objectId: string,
): Promise<BusinessObjectField[]> {
  const { data, error } = await supabase
    .from('business_object_fields')
    .select('*, business_objects!inner(business_id)')
    .eq('business_object_id', objectId)
    .eq('business_objects.business_id', businessId)
    .order('position')
  if (error) throw error
  return (data ?? []).map((row: any) => {
    const { business_objects: _business, ...field } = row
    return field as BusinessObjectField
  })
}

export async function fetchBusinessObjectRelations(
  businessId: string,
  objectId?: string,
): Promise<BusinessObjectRelation[]> {
  let query = supabase
    .from('business_object_relations')
    .select('*')
    .eq('business_id', businessId)
  if (objectId) {
    query = query.or('source_object_id.eq.' + objectId + ',target_object_id.eq.' + objectId)
  }
  const { data, error } = await query.order('created_at')
  if (error) throw error
  return scope(data as BusinessObjectRelation[] | null, businessId)
}

export async function fetchBusinessObjectViews(
  businessId: string,
  objectId: string,
): Promise<BusinessObjectView[]> {
  const { data, error } = await supabase
    .from('business_object_views')
    .select('*')
    .eq('business_id', businessId)
    .eq('business_object_id', objectId)
    .order('position')
  if (error) throw error
  return scope(data as BusinessObjectView[] | null, businessId)
}
